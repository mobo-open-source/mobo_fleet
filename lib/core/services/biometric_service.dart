import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:local_auth/error_codes.dart' as auth_error;
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Service for handling biometric authentication
/// Provides methods for checking availability, enabling/disabling, and authenticating
class BiometricService {
  static LocalAuthentication? _localAuth;
  static bool _isInitialized = false;
  static int _prompts = 0;
  static Future<bool>? _unlocking;

  /// Replaces the platform's authentication in tests.
  @visibleForTesting
  static set debugLocalAuth(LocalAuthentication auth) {
    _localAuth = auth;
    _isInitialized = true;
  }

  /// Whether a prompt is on screen. The device's PIN screen can send the app
  /// to the background, which is not the user leaving it.
  static bool get isPrompting => _prompts > 0;

  static Future<void> _ensureInitialized() async {
    if (!_isInitialized) {
      _localAuth = LocalAuthentication();
      _isInitialized = true;
    }
  }

  /// Check if biometric authentication is available on the device
  static Future<bool> isBiometricAvailable() async {
    try {
      await _ensureInitialized();

      if (_localAuth == null) {
        return false;
      }

      final bool isDeviceSupported = await _localAuth!.isDeviceSupported();

      if (!isDeviceSupported) {
        return false;
      }

      final bool canCheckBiometrics = await _localAuth!.canCheckBiometrics;

      return canCheckBiometrics;
    } on PlatformException {
      return false;
    } catch (e) {
      return false;
    }
  }

  /// Get list of available biometric types on the device
  static Future<List<BiometricType>> getAvailableBiometrics() async {
    try {
      await _ensureInitialized();
      if (_localAuth == null) return [];

      return await _localAuth!.getAvailableBiometrics();
    } catch (e) {
      return [];
    }
  }

  /// Check if biometric authentication is enabled in app settings
  static Future<bool> isBiometricEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('biometric_enabled') ?? false;
  }

  /// Enable or disable biometric authentication in app settings
  static Future<void> setBiometricEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('biometric_enabled', enabled);
  }

  /// Perform biometric authentication
  /// Returns true if authentication succeeds, false otherwise
  static Future<bool> authenticateWithBiometrics({
    String reason = 'Please authenticate to access the app',
  }) async {
    try {
      await _ensureInitialized();
      if (_localAuth == null) {
        return false;
      }

      final bool isAvailable = await isBiometricAvailable();
      if (!isAvailable) {
        return false;
      }

      return await _prompt(reason);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _prompt(String reason) async {
    _prompts++;
    try {
      return await _localAuth!.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
          useErrorDialogs: true,
        ),
      );
    } finally {
      _prompts--;
    }
  }

  /// Asks for the biometrics or the device's own PIN, pattern or password, and
  /// returns whether the app may open.
  ///
  /// A phone whose screen lock was removed has nothing left to ask for, and
  /// the user could never get in again: the app lock is switched off instead,
  /// and the app opens.
  ///
  /// Asking again while the prompt is open waits for that prompt: the platform
  /// refuses a second one.
  static Future<bool> unlock() =>
      _unlocking ??= _unlock().whenComplete(() => _unlocking = null);

  static Future<bool> _unlock() async {
    try {
      await _ensureInitialized();
      if (await _localAuth!.isDeviceSupported()) {
        return await _prompt('Authenticate to unlock mobo Fleet');
      }
    } on PlatformException catch (e) {
      // Some phones only say there is no screen lock once they are asked.
      if (e.code != auth_error.passcodeNotSet &&
          e.code != auth_error.notAvailable) {
        return false;
      }
    } catch (_) {
      return false;
    }
    await setBiometricEnabled(false);
    return true;
  }
}
