import 'package:flutter/material.dart';
import '../../core/services/connectivity_service.dart';

/// Thin status strip shown when the device is offline or the Odoo server can't
/// be reached. Tapping it forces an immediate re-check, so the user always has
/// an in-app way out instead of having to toggle Wi-Fi in the device settings.
class ConnectionStatusBanner extends StatefulWidget
    implements PreferredSizeWidget {
  const ConnectionStatusBanner({super.key});

  @override
  State<ConnectionStatusBanner> createState() => _ConnectionStatusBannerState();

  @override
  Size get preferredSize => const Size.fromHeight(26);
}

class _ConnectionStatusBannerState extends State<ConnectionStatusBanner> {
  late final Stream<bool> _internetStream;
  late final Stream<bool> _serverStream;
  late bool _online;
  late bool _serverReachable;
  bool _retrying = false;

  @override
  void initState() {
    super.initState();
    _internetStream = ConnectivityService.instance.onInternetChanged;
    _serverStream = ConnectivityService.instance.onServerChanged;

    /// Seed from the service's cached state — the heartbeat keeps it current,
    /// so there is no need to open a socket just to paint a frame.
    _online = ConnectivityService.instance.lastKnownInternetReachable;
    _serverReachable = ConnectivityService.instance.lastKnownServerReachable;
  }

  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      await ConnectivityService.instance.refreshNow();
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background = isDark
        ? const Color(0xFF3B2C2C)
        : const Color(0xFFFFEAEA);
    final foreground = isDark
        ? const Color(0xFFFFB3B3)
        : const Color(0xFFB00020);

    return StreamBuilder<bool>(
      stream: _internetStream,
      initialData: _online,
      builder: (context, internetSnap) {
        final online = internetSnap.data ?? true;
        return StreamBuilder<bool>(
          stream: _serverStream,
          initialData: _serverReachable,
          builder: (context, serverSnap) {
            final serverOk = serverSnap.data ?? true;

            /// If fully OK, hide
            if (online && serverOk) return const SizedBox();

            final String message = !online
                ? "You're offline. Check your internet connection."
                : "Can't reach your Odoo server. Verify the server URL or try again later.";

            return Material(
              color: background,
              child: InkWell(
                onTap: _retry,
                child: SizedBox(
                  height: 26,
                  width: double.infinity,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          message,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: foreground,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      _retrying
                          ? SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.5,
                                color: foreground,
                              ),
                            )
                          : Icon(
                              Icons.refresh_rounded,
                              size: 14,
                              color: foreground,
                            ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
