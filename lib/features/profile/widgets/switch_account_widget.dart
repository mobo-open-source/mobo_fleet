import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/features/login/pages/otp_page.dart';
import 'package:mobo_projects/core/globalkey/global_keys.dart';
import 'package:mobo_projects/core/providers/clear_provider.dart';
import 'package:mobo_projects/app_entry.dart';
import 'package:mobo_projects/features/login/pages/server_setup_screen.dart';
import 'package:provider/provider.dart';
import '../../../core/models/appsession.dart';
import '../../../core/exceptions/app_exceptions.dart';
import '../../../core/services/session_service.dart';
import '../../../core/utils/database_expiry.dart';
import '../../../core/utils/server_url_utils.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/services/biometric_context_service.dart';
import '../../../shared/widgets/dialogs/common_dialog.dart';
import '../../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../login/pages/credentials_screen.dart';
import '../providers/profile_provider.dart';
import '../../../core/routing/page_transition.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';

/// Lists the saved accounts and switches between them.
class SwitchAccountWidget extends StatefulWidget {
  const SwitchAccountWidget({super.key});

  @override
  State<SwitchAccountWidget> createState() => _SwitchAccountWidgetState();
}

class _SwitchAccountWidgetState extends State<SwitchAccountWidget> {
  /// Drives the trailing chevron so it flips between the collapsed and
  /// expanded arrow instead of staying a static down-arrow --
  /// `ExpansionTile.trailing` overriding the default icon means the tile
  /// won't auto-rotate it the way it would with no override.
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color subtitleColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;
    final Color iconColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;

    return Consumer<SessionService>(
      builder: (context, sessionService, child) {
        final currentSession = sessionService.currentSession;

        /// Filter out current user - show only other accounts
        final otherAccounts = sessionService.storedAccounts.where((account) {
          if (currentSession == null) return false;
          return !_isCurrentAccount(account, sessionService);
        }).toList();

        final accountCount = otherAccounts.length;

        /// Base this on the ambient theme instead of a bare ThemeData() -- a
        /// from-scratch ThemeData carries Flutter's default font (Roboto)
        /// and default colour scheme, not the app's Manrope text theme. A
        /// mismatched line-height would make this row a different height
        /// than the Settings/Logout tiles around it, so its chevron would
        /// sit on a different horizontal band than theirs.
        return Theme(
          data: Theme.of(context).copyWith(
            dividerColor: Colors.transparent,
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
          ),
          child: ExpansionTile(
            shape: const Border(),
            collapsedShape: const Border(),
            tilePadding: const EdgeInsets.only(left: 16, right: 22),
            onExpansionChanged: (expanded) =>
                setState(() => _isExpanded = expanded),
            leading: HugeIcon(
              icon: HugeIcons.strokeRoundedUserSwitch,
              size: 22,
              color: iconColor,
            ),

            /// A bare Icon, styled like the Settings tile's chevron but
            /// swapped by hand between the collapsed/expanded arrow --
            /// overriding `trailing` opts out of ExpansionTile's own
            /// auto-rotating icon (which measures/positions differently to a
            /// plain Icon and would put the two chevrons on different
            /// horizontal bands, which is why this stays a bare Icon rather
            /// than reverting to the default).
            trailing: HugeIcon(
              icon: _isExpanded
                  ? HugeIcons.strokeRoundedArrowUp01
                  : HugeIcons.strokeRoundedArrowDown01,
              size: 20,
              color: isDark ? Colors.grey[400] : Colors.black54,
            ),
            title: Text(
              'Switch Accounts',
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black87,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            subtitle: Text(
              accountCount > 0
                  ? '$accountCount other account${accountCount != 1 ? 's' : ''} available'
                  : 'Add multiple accounts to switch quickly',
              style: TextStyle(color: subtitleColor),
            ),
            childrenPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              if (accountCount == 0)
                _buildEmptyState(context, sessionService)
              else
                ...otherAccounts.map(
                  (account) => _buildAccountTile(
                    context,
                    account,
                    sessionService,
                    isCurrent: false,

                    /// Always false since we filtered out current
                  ),
                ),
              const SizedBox(height: 4),
              _buildAddAccountButton(context),
            ],
          ),
        );
      },
    );
  }

  bool _isCurrentAccount(
    Map<String, dynamic> account,
    SessionService sessionService,
  ) {
    final currentSession = sessionService.currentSession;
    if (currentSession == null) return false;

    /// `serverUrl` is normalized on both sides before comparing -- a raw
    /// `==` here previously meant the SAME server, saved via two different
    /// screens (e.g. one with a trailing slash, one without), compared as
    /// unequal. That let a stale duplicate row for the account you're
    /// already on fail to match, so it stayed visible as an "other" account
    /// in its own switch list.
    return account['userId']?.toString() == currentSession.userId.toString() &&
        normalizeServerUrl(account['serverUrl']?.toString() ?? '') ==
            normalizeServerUrl(currentSession.serverUrl) &&
        account['database'] == currentSession.database;
  }

  Widget _buildEmptyState(BuildContext context, SessionService sessionService) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppTheme.primaryColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const HugeIcon(
              icon: HugeIcons.strokeRoundedUserAdd01,
              size: 22,
              color: AppTheme.primaryColor,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'No Other Accounts',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Add multiple accounts to switch between them quickly',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: isDark ? Colors.white60 : Colors.black54,
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildAccountTile(
    BuildContext context,
    Map<String, dynamic> account,
    SessionService sessionService, {
    required bool isCurrent,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: isCurrent
            ? (isDark
                  ? AppTheme.primaryColor.withValues(alpha: 0.3)
                  : AppTheme.primaryTint)
            : (isDark ? Colors.grey[800] : Colors.grey[50]),
        border: Border.all(
          color: isCurrent
              ? AppTheme.primaryColor.withValues(alpha: isDark ? 1 : 0.35)
              : (isDark ? Colors.grey[700]! : Colors.grey[200]!),
          width: isCurrent ? 2 : 1,
        ),
      ),

      /// The tile needs a Material of its own: this Container's decorated
      /// background sits above the card Material, so the tile's ink would
      /// otherwise be painted underneath it and never show.
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 8,
          ),
          leading: _buildUserAvatar(account, isCurrent, isDark),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  account['userName'] ?? 'Unknown User',
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                    fontSize: 14,
                    fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (isCurrent)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle, size: 14, color: Colors.white),
                      const SizedBox(width: 4),
                      Text(
                        'Current',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 4),
              Text(
                account['database'] ?? 'Unknown Database',
                style: TextStyle(
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                  fontSize: 12,
                ),
              ),
              if (!isCurrent &&
                  (account['needsReauth']?.toString() == 'true' ||
                      account['password']?.toString().isEmpty == true))
                Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 12,
                      color: StatusColors.orange,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Needs re-authentication',
                      style: TextStyle(
                        color: StatusColors.orange,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
            ],
          ),

          /// Removal lives behind this menu, with a confirmation dialog,
          /// rather than a swipe gesture. The account in use has no entry to
          /// offer: signing out is what removes that one.
          trailing: isCurrent
              ? null
              : PopupMenuButton<String>(
                  position: PopupMenuPosition.under,
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.more_vert,
                    size: 20,
                    color: isDark ? Colors.white : Colors.black,
                  ),
                  color: isDark ? Colors.grey[850] : Colors.white,
                  surfaceTintColor: Colors.transparent,
                  onSelected: (value) {
                    if (value == 'remove') {
                      _removeAccount(context, account, sessionService);
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem<String>(
                      value: 'remove',
                      child: Text(
                        'Remove',
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ),
                  ],
                ),

          /// The whole row switches accounts now that "Switch" is no longer
          /// a separate button — tapping anywhere on a non-current account's
          /// tile does it, matching the reference app.
          onTap: isCurrent
              ? null
              : () => _switchAccount(context, account, sessionService),
        ),
      ),
    );
  }

  Widget _buildAddAccountButton(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton.icon(
        onPressed: () {
          /// Use current session's server URL and database like sales_app1
          final sessionService = Provider.of<SessionService>(
            context,
            listen: false,
          );
          final current = sessionService.currentSession;

          Navigator.push(
            context,
            dynamicRoute(
              context,
              ServerSetupScreen(
                url: current?.serverUrl ?? '',
                database: current?.database ?? '',
                isAddingAccount: true,
              ),
            ),
          );
        },
        icon: const HugeIcon(
          icon: HugeIcons.strokeRoundedUserAdd01,
          size: 18,
          color: Colors.white,
        ),
        label: const Text(
          'Add Account',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        style: ElevatedButton.styleFrom(
          elevation: 0,
          shadowColor: Colors.transparent,
          backgroundColor: AppTheme.primaryColor,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  /// Switches to [account], or to the screen it still needs: the sign-in form
  /// or the two-factor code.
  ///
  /// Works on the app's navigator instead of [context]: this row may be gone
  /// before the server answers, and the switch must still finish or say why
  /// it did not.
  Future<void> _switchAccount(
    BuildContext context,
    Map<String, dynamic> account,
    SessionService sessionService,
  ) async {
    final navigator = navigatorKey.currentState;
    if (navigator == null) return;

    final needsReauth = account['needsReauth']?.toString() == 'true';
    final hasEmptyPassword = account['password']?.toString().isEmpty == true;

    if (needsReauth || hasEmptyPassword) {
      _openSignIn(navigator, account);
      return;
    }

    final clearProviders = ClearProviders.capture(context);
    if (context.read<ProfileProvider>().hasPendingUpdates) {
      final goOn = await CommonDialog.confirm(
        context,
        title: 'Switch Account',
        message:
            'Profile changes that are not sent to Odoo yet will be lost. '
            'Do you want to switch anyway?',
        confirmText: 'Switch',
        cancelText: 'Cancel',
      );
      if (goOn != true || !navigator.mounted) return;
    }

    final progress = _progressRoute(navigator.context);
    navigator.push(progress);

    try {
      await _performDirectAccountSwitch(
        navigator,
        account,
        sessionService,
        clearProviders,
      );
    } catch (e) {
      if (!navigator.mounted) return;
      if (progress.isActive) navigator.removeRoute(progress);

      final errorMsg = e.toString().toLowerCase();

      /// The account's database has expired. The user is still signed in as
      /// the account they switched from (nothing was adopted), so there is
      /// no screen to navigate back to — just explain it, and check this
      /// before the text-matching below, since the message contains words
      /// those parsers key on.
      if (e is DatabaseExpiredException) {
        CustomSnackbar.showError(
          navigator.context,
          DatabaseExpiredException.message,
        );
        return;
      }

      /// A portal user can't use this app — say so rather than bouncing the
      /// user to a sign-in screen that would refuse them again.
      if (e is PortalUserException) {
        _showErrorDialog(navigator.context, 'Access Denied', e.message);
        return;
      }

      /// The account has 2FA and its stored session is no longer usable, so a
      /// password alone can't finish the switch — go to the TOTP screen to
      /// enter a code.
      if (isTwoFactorChallenge(e) ||
          errorMsg.contains('two-factor') ||
          errorMsg.contains('totp') ||
          errorMsg.contains('token_expired')) {
        await _promptForTotp(navigator, account, sessionService);
        return;
      }

      /// Bad / missing credentials: the sign-in screen, pre-filled for this
      /// account.
      if (errorMsg.contains('authentication') ||
          errorMsg.contains('password') ||
          errorMsg.contains('credentials') ||
          errorMsg.contains('access denied')) {
        _openSignIn(navigator, account);
        return;
      }

      _showErrorDialog(
        navigator.context,
        'Switch Failed',
        _parseAccountSwitchError(e.toString()),
      );
    }
  }

  void _openSignIn(NavigatorState navigator, Map<String, dynamic> account) {
    navigator.push(
      dynamicRoute(
        navigator.context,
        CredentialsScreen(
          url: account['serverUrl'] ?? '',
          database: account['database'] ?? '',
          prefilledUsername: account['username'] ?? account['userName'],
        ),
      ),
    );
  }

  /// The "Switching Account..." dialog. Back does not close it: the switch
  /// would go on behind it.
  DialogRoute<void> _progressRoute(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: Dialog(
          backgroundColor: isDark ? Colors.grey[900] : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: Theme.of(ctx).primaryColor),
                const SizedBox(height: 16),
                Text(
                  'Switching Account...',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Sends the user to the TOTP screen for [account], pre-filled with its
  /// stored credentials, so a 2FA switch can be completed with a code instead
  /// of a full sign-in.
  Future<void> _promptForTotp(
    NavigatorState navigator,
    Map<String, dynamic> account,
    SessionService sessionService,
  ) async {
    final password = await sessionService.retrievePassword(account) ?? '';
    if (!navigator.mounted) return;

    final serverUrl = account['serverUrl']?.toString() ?? '';
    final username =
        account['username']?.toString() ?? account['userName']?.toString();

    /// A verified code signs in and opens the app from there; what comes back
    /// here is only ever a reason it did not.
    final result = await navigator.push<Object?>(
      MaterialPageRoute(
        builder: (_) => TotpPage(
          serverUrl: serverUrl,
          database: account['database']?.toString() ?? '',
          addaccount: true,
          username: username ?? '',
          password: password,
          protocol: serverUrl.startsWith('http://') ? 'http://' : 'https://',
        ),
      ),
    );
    if (!navigator.mounted) return;
    if (result == TotpRejection.databaseExpired) {
      /// Verified, but the database has expired: nothing was saved, and the
      /// user is still signed in as before — so a snackbar, not a screen.
      CustomSnackbar.showError(
        navigator.context,
        DatabaseExpiredException.message,
      );
    } else if (result is String && result.isNotEmpty) {
      CustomSnackbar.showError(navigator.context, result);
    }
  }

  Future<void> _removeAccount(
    BuildContext context,
    Map<String, dynamic> account,
    SessionService sessionService,
  ) async {
    /// The app's standard confirmation dialog (two-button footer: outlined
    /// Cancel, filled action, both 48 high) rather than a hand-built
    /// AlertDialog with its own button styling.
    final confirmed = await CommonDialog.confirm(
      context,
      title: 'Remove Account',
      message:
          'Are you sure you want to remove ${account['userName']} from your saved accounts?',
      confirmText: 'Remove',
      cancelText: 'Cancel',
      destructive: true,
      icon: HugeIcons.strokeRoundedUserRemove01,
    );

    if (confirmed == true) {
      /// Matched on all three keys: the same user id can exist on another
      /// server or database, and removing the wrong row would be silent.
      /// `serverUrl` is normalized on both sides for the same reason as
      /// `_isCurrentAccount` above -- a raw `==` can fail to match a legacy,
      /// differently-formatted duplicate row for what is otherwise the
      /// identical account.
      final accountIndex = sessionService.storedAccounts.indexWhere(
        (stored) =>
            stored['userId']?.toString() == account['userId']?.toString() &&
            normalizeServerUrl(stored['serverUrl']?.toString() ?? '') ==
                normalizeServerUrl(account['serverUrl']?.toString() ?? '') &&
            stored['database'] == account['database'],
      );

      if (accountIndex != -1) {
        await sessionService.removeStoredAccount(accountIndex);
        if (context.mounted) {
          CustomSnackbar.show(
            context: context,
            title: 'Success',
            message: 'Account ${account['userName']} removed',
            type: SnackbarType.success,
          );
        }
      }
    }
  }

  Widget _buildUserAvatar(
    Map<String, dynamic> account,
    bool isCurrent,
    bool isDark,
  ) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: isDark ? Colors.grey[600]! : Colors.grey[300]!,
          width: 2,
        ),
      ),
      child: ClipOval(child: _buildAvatarImage(isDark, account)),
    );
  }

  /// The photo saved with the account, otherwise its initials. Nothing is
  /// asked from the server: the account is not signed in, and its session id
  /// must not leave the phone for a picture.
  Widget _buildAvatarImage(bool isDark, Map<String, dynamic> account) {
    final photo = _storedPhoto(account);
    if (photo == null) return _buildDefaultAvatar(isDark, account);

    return Image.memory(
      photo,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => _buildDefaultAvatar(isDark, account),
    );
  }

  Uint8List? _storedPhoto(Map<String, dynamic> account) {
    final photo = account['imageBase64'];
    if (photo is! String || photo.isEmpty) return null;
    try {
      return base64Decode(photo);
    } on FormatException {
      return null;
    }
  }

  Widget _buildDefaultAvatar(bool isDark, Map<String, dynamic> account) {
    final userName = account['userName']?.toString() ?? '';
    if (userName.trim().isNotEmpty) {
      return Container(
        color: isDark ? Colors.grey[700] : Colors.grey[100],
        child: Center(
          child: Text(
            _getUserInitials(userName),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.grey[300] : Colors.grey[700],
            ),
          ),
        ),
      );
    }

    return Container(
      color: isDark ? Colors.grey[700] : Colors.grey[100],
      child: HugeIcon(
        icon: HugeIcons.strokeRoundedUser,
        size: 20,
        color: isDark ? Colors.grey[400] : Colors.grey[600],
      ),
    );
  }

  String _getUserInitials(String userName) {
    final parts = userName.trim().split(RegExp(r'\s+'));
    return parts
        .take(2)
        .map((part) => part.characters.first)
        .join()
        .toUpperCase();
  }

  /// Signs in to [account] and only then lets go of the current one: until the
  /// new session is in hand, a failure leaves the user where they were.
  Future<void> _performDirectAccountSwitch(
    NavigatorState navigator,
    Map<String, dynamic> account,
    SessionService sessionService,
    VoidCallback clearProviders,
  ) async {
    final biometricContext = BiometricContextService();
    biometricContext.startAccountOperation('account_switch');

    try {
      final username =
          account['username']?.toString() ?? account['userName']?.toString();
      final serverUrl = account['serverUrl']?.toString() ?? '';
      final database = account['database']?.toString() ?? '';

      /// A saved password is optional here: the stored session below needs
      /// none, which is what makes switching into a 2FA account possible.
      final password = await sessionService.retrievePassword(account) ?? '';

      /// Prefer the session this account already holds over a fresh login.
      ///
      /// A 2FA account that has cleared its TOTP challenge once must not be
      /// sent back through it just because the app switched away and back:
      /// Odoo trusts the session, not the credentials, so an RPC `authenticate`
      /// would raise the challenge again every time. Falls through to the
      /// password login when that session is gone — at which point the
      /// challenge really is required again.
      AppSessionData? newSession = await OdooSessionManager.resumeStoredSession(
        serverUrl: serverUrl,
        database: database,
        sessionId: account['sessionId']?.toString(),
        password: password,
        expectedUserId: int.tryParse(
          account['userId']?.toString() ?? account['id']?.toString() ?? '',
        ),
      );

      if (newSession == null) {
        if (password.isEmpty) {
          throw Exception('No password found for account');
        }
        newSession = await OdooSessionManager.authenticate(
          serverUrl: serverUrl,
          database: database,
          username: username ?? '',
          password: password,
        );
      }
      if (newSession == null) throw Exception('Authentication failed');

      /// The outgoing account's cached profile, queued offline changes and
      /// company selection go before the new session is live, so none of it can
      /// be shown or sent to the incoming database.
      await OdooSessionManager.clearAccountScopedState();
      await OdooSessionManager.updateSession(newSession);
      clearProviders();

      if (!navigator.mounted) return;

      /// `AppEntry` loads the companies and the profile itself once it is up.
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const AppEntry(skipBiometric: true)),
        (_) => false,
      );
    } finally {
      biometricContext.endAccountOperation('account_switch');
    }
  }

  String _parseAccountSwitchError(String error) {
    final errorLower = error.toLowerCase();

    if (errorLower.contains('access denied') ||
        errorLower.contains('invalid login') ||
        errorLower.contains('authentication failed') ||
        errorLower.contains('wrong login/password') ||
        errorLower.contains('invalid username or password') ||
        errorLower.contains('login failed')) {
      return 'Authentication failed. This account may need re-authentication.';
    }

    if (errorLower.contains('database') && errorLower.contains('not found')) {
      return 'Database not found. Please check your server configuration.';
    }

    if (errorLower.contains('connection') ||
        errorLower.contains('network') ||
        errorLower.contains('timeout') ||
        errorLower.contains('unreachable')) {
      return 'Unable to connect to server. Please check your internet connection.';
    }

    if (errorLower.contains('500') ||
        errorLower.contains('internal server error')) {
      return 'Server error occurred. Please try again later.';
    }

    if (errorLower.contains('permission') || errorLower.contains('access')) {
      return 'Access denied. Please check your user permissions.';
    }

    return 'Failed to switch account. Please try again or re-add this account.';
  }

  void _showErrorDialog(BuildContext context, String title, String message) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: isDark ? Colors.grey[900] : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: StatusColors.red.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.error_outline_rounded,
                size: 24,
                color: StatusColors.red,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 18,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: const TextStyle(fontSize: 15, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
