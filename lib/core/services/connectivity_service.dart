import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';

/// Centralized connectivity service to check device network status and real internet access.
///
/// The service is *self-healing*: reachability is re-probed on a heartbeat, on
/// app resume and on every `connectivity_plus` event, so a transient DNS failure
/// can never latch the app into a permanent "offline" state. Earlier versions
/// only probed on network-type changes, which meant the only way out of a false
/// offline reading was for the user to toggle Wi-Fi in the device settings.
class ConnectivityService {
  ConnectivityService._();
  static final ConnectivityService instance = ConnectivityService._();

  /// How often reachability is re-checked while everything looks healthy.
  static const Duration _healthyInterval = Duration(seconds: 30);

  /// How often reachability is re-checked while offline/unreachable, so the app
  /// comes back on its own within a few seconds of the network returning.
  static const Duration _degradedInterval = Duration(seconds: 5);

  /// Probe timeout. Deliberately generous — mobile/enterprise DNS on a cold
  /// radio regularly needs more than the 3s this used to allow.
  static const Duration _probeTimeout = Duration(seconds: 5);

  /// Consecutive failures required before reporting offline. One blip is not an
  /// outage; recovery is reported on the first success.
  static const int _failuresBeforeOffline = 2;

  /// How long a positive probe result is trusted without re-probing. Keeps the
  /// per-RPC `ensure*` guards off the network entirely in the common case.
  static const Duration _positiveCacheTtl = Duration(seconds: 10);

  /// Fallback DNS targets, raced against the Odoo host. Multiple well-known
  /// names so one blocked/blackholed domain can't read as an outage.
  static const List<String> _fallbackHosts = <String>[
    'one.one.one.one',
    'google.com',
    'example.com',
  ];

  final Connectivity _connectivity = Connectivity();
  final StreamController<bool> _internetController =
      StreamController<bool>.broadcast();
  final StreamController<bool> _serverController =
      StreamController<bool>.broadcast();

  bool _lastInternetReachable = true;

  /// optimistic until the first probe lands
  bool _lastServerReachable = true;

  /// default optimistic until checked
  String? _currentServerUrl;

  int _internetFailStreak = 0;
  int _serverFailStreak = 0;
  DateTime? _internetOkAt;
  DateTime? _serverOkAt;

  /// Single-flight guards so overlapping callers share one probe instead of
  /// each opening their own socket.
  Future<bool>? _internetProbeInFlight;
  Future<bool>? _serverProbeInFlight;

  bool _monitoring = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  Timer? _heartbeat;
  AppLifecycleListener? _lifecycleListener;
  Duration? _heartbeatInterval;

  /// Listen to real internet reachability changes (not just network type)
  Stream<bool> get onInternetChanged => _internetController.stream;

  /// Listen to current server reachability changes. Emits true when reachable, false otherwise.
  Stream<bool> get onServerChanged => _serverController.stream;

  /// Last known internet reachability, without touching the network.
  bool get lastKnownInternetReachable => _lastInternetReachable;

  /// Returns last known server reachability state. If no server set, returns true.
  bool get lastKnownServerReachable =>
      _currentServerUrl == null ? true : _lastServerReachable;

  /// Start monitoring connectivity. Safe to call repeatedly — only the first
  /// call wires anything up.
  void startMonitoring() {
    if (_monitoring) return;
    _monitoring = true;

    _connectivitySubscription = _connectivity.onConnectivityChanged.listen(
      (_) => refreshNow(),
      onError: (_) {},
    );

    /// Returning from background is the single most likely moment for the
    /// network to have changed underneath us, and it emits no connectivity
    /// event — so probe explicitly, and don't burn battery while backgrounded.
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        _scheduleHeartbeat();
        refreshNow();
      },
      onPause: _stopHeartbeat,
    );

    refreshNow();
    _scheduleHeartbeat();
  }

  /// Tear down monitoring (tests, or a full app reset).
  void stopMonitoring() {
    _monitoring = false;
    _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    _lifecycleListener?.dispose();
    _lifecycleListener = null;
    _stopHeartbeat();
  }

  /// Force an immediate re-check of both internet and server reachability.
  /// Backs the manual "Retry" affordance on the connection banner.
  Future<void> refreshNow() async {
    await _probeInternet();
    await _probeServer();
  }

  void _scheduleHeartbeat() {
    final interval = (_lastInternetReachable && lastKnownServerReachable)
        ? _healthyInterval
        : _degradedInterval;

    /// Already ticking at the right cadence — leave the timer alone.
    if (_heartbeat != null && _heartbeatInterval == interval) return;

    _heartbeat?.cancel();
    _heartbeatInterval = interval;
    _heartbeat = Timer.periodic(interval, (_) => refreshNow());
  }

  void _stopHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat = null;
    _heartbeatInterval = null;
  }

  Future<void> _probeInternet() async {
    final reachable = await _checkInternet();

    if (reachable) {
      _internetFailStreak = 0;
      _internetOkAt = DateTime.now();
    } else {
      _internetFailStreak++;
      _internetOkAt = null;

      /// Debounce: a single miss is a blip, not an outage.
      if (_lastInternetReachable &&
          _internetFailStreak < _failuresBeforeOffline) {
        _scheduleHeartbeat();
        return;
      }
    }

    if (reachable != _lastInternetReachable) {
      _lastInternetReachable = reachable;
      _internetController.add(reachable);
    }
    _scheduleHeartbeat();
  }

  Future<void> _probeServer() async {
    final url = _currentServerUrl;
    if (url == null) return;

    /// When internet is down the server is unreachable by definition; don't
    /// spam the stream unless the state actually changes.
    if (!_lastInternetReachable) {
      _serverFailStreak = _failuresBeforeOffline;
      _serverOkAt = null;
      if (_lastServerReachable) {
        _lastServerReachable = false;
        _serverController.add(false);
      }
      _scheduleHeartbeat();
      return;
    }

    final reachable = await _checkServer(url);

    if (reachable) {
      _serverFailStreak = 0;
      _serverOkAt = DateTime.now();
    } else {
      _serverFailStreak++;
      _serverOkAt = null;
      if (_lastServerReachable && _serverFailStreak < _failuresBeforeOffline) {
        _scheduleHeartbeat();
        return;
      }
    }

    if (reachable != _lastServerReachable) {
      _lastServerReachable = reachable;
      _serverController.add(reachable);
    }
    _scheduleHeartbeat();
  }

  /// Returns true if device has any network (wifi/mobile/ethernet)
  Future<bool> isNetworkAvailable() async {
    try {
      final List<ConnectivityResult> results = await _connectivity
          .checkConnectivity()
          .timeout(_probeTimeout);
      return results.any((r) => r != ConnectivityResult.none);
    } catch (_) {
      /// Never report "no network" just because the platform channel was slow —
      /// let the DNS probe be the judge.
      return true;
    }
  }

  /// DNS probe to confirm real internet access. Optionally specify host for enterprise networks.
  ///
  /// When [host] is omitted the probe races the configured Odoo host against
  /// several well-known names and succeeds if any one of them resolves.
  Future<bool> hasInternetAccess({String? host}) {
    if (host != null) return _lookupSucceeds(host);
    return _internetProbeInFlight ??= _checkInternet().whenComplete(() {
      _internetProbeInFlight = null;
    });
  }

  Future<bool> _checkInternet() async {
    if (!await isNetworkAvailable()) return false;

    final serverHost = _hostOf(_currentServerUrl);
    final hosts = <String>{
      if (serverHost != null) serverHost,
      ..._fallbackHosts,
    };

    /// First success wins; each lookup is bounded by [_probeTimeout].
    final completer = Completer<bool>();
    var pending = hosts.length;

    for (final host in hosts) {
      unawaited(
        _lookupSucceeds(host).then((ok) {
          if (completer.isCompleted) return;
          if (ok) {
            completer.complete(true);
          } else if (--pending == 0) {
            completer.complete(false);
          }
        }),
      );
    }

    return completer.future;
  }

  Future<bool> _lookupSucceeds(String host) async {
    try {
      final result = await InternetAddress.lookup(host).timeout(_probeTimeout);
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Resolve *and* open a TCP connection to the Odoo host. DNS alone reports a
  /// server that resolves but is down as "reachable".
  Future<bool> _checkServer(String serverUrl) async {
    final uri = _uriOf(serverUrl);
    if (uri == null) return false;

    final port = uri.hasPort ? uri.port : (uri.scheme == 'http' ? 80 : 443);

    try {
      final socket = await Socket.connect(
        uri.host,
        port,
        timeout: _probeTimeout,
      );
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Ensures internet is reachable, else throws [NoInternetException].
  ///
  /// A recent successful probe is trusted, so this stays off the network on the
  /// RPC hot path instead of adding a DNS round-trip to every call.
  Future<void> ensureInternetOrThrow() async {
    if (_isFresh(_internetOkAt)) return;

    if (await hasInternetAccess()) {
      _markInternetUp();
      return;
    }

    /// Confirm before failing a user action — one miss is a blip.
    if (await _checkInternet()) {
      _markInternetUp();
      return;
    }

    _internetOkAt = null;
    _internetFailStreak = _failuresBeforeOffline;
    if (_lastInternetReachable) {
      _lastInternetReachable = false;
      _internetController.add(false);
      _scheduleHeartbeat();
    }

    if (!await isNetworkAvailable()) {
      throw NoInternetException(
        'No network connection. Please check Wi‑Fi or mobile data.',
      );
    }
    throw NoInternetException('Connected to a network but no internet access.');
  }

  /// Ensures the specified server host is reachable.
  Future<void> ensureServerReachable(String serverUrl) async {
    final isCurrent = _sameHost(serverUrl, _currentServerUrl);
    if (isCurrent && _isFresh(_serverOkAt)) return;

    var reachable = await (_serverProbeInFlight ??= _checkServer(serverUrl)
        .whenComplete(() {
          _serverProbeInFlight = null;
        }));

    /// Retry once — a refused socket on a cold radio is not an outage.
    if (!reachable) reachable = await _checkServer(serverUrl);

    if (!isCurrent) {
      if (!reachable) {
        throw ServerUnreachableException(
          'Unable to reach server. Please verify the URL and network.',
        );
      }
      return;
    }

    if (reachable) {
      _serverFailStreak = 0;
      _serverOkAt = DateTime.now();
      if (!_lastServerReachable) {
        _lastServerReachable = true;
        _serverController.add(true);
        _scheduleHeartbeat();
      }
      return;
    }

    _serverOkAt = null;
    _serverFailStreak = _failuresBeforeOffline;
    if (_lastServerReachable) {
      _lastServerReachable = false;
      _serverController.add(false);
      _scheduleHeartbeat();
    }
    throw ServerUnreachableException(
      'Unable to reach server. Please verify the URL and network.',
    );
  }

  /// Set current server URL to be monitored for reachability. Pass null to clear.
  void setCurrentServerUrl(String? serverUrl) {
    if (_sameHost(serverUrl, _currentServerUrl)) return;

    _currentServerUrl = serverUrl;
    _serverFailStreak = 0;
    _serverOkAt = null;

    /// Note: internet monitoring keeps running after logout — the login screen
    /// shows the same offline banner, so the heartbeat must survive.
    if (serverUrl == null) {
      if (!_lastServerReachable) {
        _lastServerReachable = true;
        _serverController.add(true);
      }
      _scheduleHeartbeat();
      return;
    }

    /// Re-probe when server changes
    unawaited(_probeServer());
  }

  void _markInternetUp() {
    _internetFailStreak = 0;
    _internetOkAt = DateTime.now();
    if (!_lastInternetReachable) {
      _lastInternetReachable = true;
      _internetController.add(true);
      _scheduleHeartbeat();
    }
  }

  bool _isFresh(DateTime? at) =>
      at != null && DateTime.now().difference(at) < _positiveCacheTtl;

  Uri? _uriOf(String? serverUrl) {
    if (serverUrl == null || serverUrl.trim().isEmpty) return null;
    var raw = serverUrl.trim();
    if (!raw.startsWith('http://') && !raw.startsWith('https://')) {
      raw = 'https://$raw';
    }
    final uri = Uri.tryParse(raw);
    return (uri == null || uri.host.isEmpty) ? null : uri;
  }

  String? _hostOf(String? serverUrl) => _uriOf(serverUrl)?.host;

  bool _sameHost(String? a, String? b) {
    if (a == null || b == null) return a == b;
    return _uriOf(a)?.host == _uriOf(b)?.host;
  }
}

/// The device has no internet connection.
class NoInternetException implements Exception {
  final String message;
  NoInternetException(this.message);
  @override
  String toString() => 'NoInternetException: $message';
}

/// The device is online, but the Odoo server does not answer.
class ServerUnreachableException implements Exception {
  final String message;
  ServerUnreachableException(this.message);
  @override
  String toString() => 'ServerUnreachableException: $message';
}
