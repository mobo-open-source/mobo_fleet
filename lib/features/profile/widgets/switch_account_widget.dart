import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/features/bottom_navigation_bar/bottom_navigation_bar_page.dart';
import 'package:mobo_projects/features/company/providers/company_provider.dart';
import 'package:mobo_projects/features/profile/providers/profile_provider.dart';
import 'package:mobo_projects/features/login/pages/otp_page.dart';
import 'package:mobo_projects/core/providers/clear_provider.dart';
import 'package:mobo_projects/app_entry.dart';
import 'package:mobo_projects/features/login/pages/server_setup_screen.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../core/models/appsession.dart';
import '../../../core/services/session_service.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/services/biometric_context_service.dart';
import '../../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../login/pages/credentials_screen.dart';
import '../../../core/routing/page_transition.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';

class SwitchAccountWidget extends StatelessWidget {
  const SwitchAccountWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color subtitleColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;
    final Color iconColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;

    return Consumer<SessionService>(
      builder: (context, sessionService, child) {
        /// Filter out current user - show only other accounts

        final otherAccounts = sessionService.storedAccounts.where((account) {
          final currentSession = sessionService.currentSession;
          if (currentSession == null) return false;
          if (account['userId'] == currentSession.userId) return false;

          return !_isCurrentAccount(account, sessionService);

          /// ✅ Show all accounts except current one (ANY URL / DB)
          //  return !isSameUser;
        }).toList();

        final accountCount = otherAccounts.length;

        /// Its own Material: this tile sits inside the profile card's
        /// decorated Container, which would otherwise swallow the ink.
        return Material(
          type: MaterialType.transparency,
          child: ExpansionTile(
            leading: HugeIcon(
              icon: HugeIcons.strokeRoundedUserSwitch,
              color: iconColor,
            ),
            title: const Text(
              'Switch Accounts',
              style: TextStyle(fontWeight: FontWeight.w500),
            ),
            subtitle: Text(
              accountCount > 0
                  ? '$accountCount other account${accountCount != 1 ? 's' : ''} available'
                  : 'Add multiple accounts to switch quickly',
              style: TextStyle(color: subtitleColor),
            ),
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

    return account['userId']?.toString() == currentSession.userId.toString() &&
        account['serverUrl'] == currentSession.serverUrl &&
        account['database'] == currentSession.database;
  }

  Widget _buildEmptyState(BuildContext context, SessionService sessionService) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        children: [
          Text(
            'No Other Accounts',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Add multiple accounts to switch between them quickly',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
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
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
          trailing: isCurrent
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GestureDetector(
                      onTap: () async {
                        await ClearProviders.clearAllProviders(context);
                        await _switchAccount(context, account, sessionService);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        child: Text(
                          "Switch",
                          style: TextStyle(
                            color: AllDesigns.appColor,
                            fontWeight: FontWeight.w500,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),

                    /// Removal lives behind the row menu, with a confirmation
                    /// dialog, rather than a swipe gesture. The account in use
                    /// has no entry to offer: signing out is what removes that
                    /// one.
                    PopupMenuButton<String>(
                      position: PopupMenuPosition.under,
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.more_vert,
                        size: 20,
                        color: isDark ? Colors.white : Colors.black,
                      ),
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
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildAddAccountButton(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(16),
      width: double.infinity,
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
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        style: ElevatedButton.styleFrom(
          elevation: 0,
          shadowColor: Colors.transparent,
          backgroundColor: Theme.of(context).primaryColor,
          foregroundColor: Colors.white,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(vertical: 16),
        ),
      ),
    );
  }

  /// Before 2FK function code

  Future<void> _switchAccount(
    BuildContext context,
    Map<String, dynamic> account,
    SessionService sessionService,
  ) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final needsReauth = account['needsReauth']?.toString() == 'true';
    final hasEmptyPassword = account['password']?.toString().isEmpty == true;

    if (needsReauth || hasEmptyPassword) {
      Navigator.push(
        context,
        dynamicRoute(
          context,
          CredentialsScreen(
            url: account['serverUrl'] ?? '',
            database: account['database'] ?? '',
            prefilledUsername: account['username'] ?? account['userName'],
          ),
        ),
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: isDark ? Colors.grey[900] : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: Theme.of(context).primaryColor),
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
    );

    try {
      await _performDirectAccountSwitch(context, account, sessionService);
    } catch (e) {
      if (context.mounted) {
        Navigator.pop(context);
        final errorMsg = e.toString().toLowerCase();
        if (errorMsg.contains('two-factor') ||
            errorMsg.contains('totp') ||
            errorMsg.contains('token_expired') ||
            (errorMsg.contains('null') && errorMsg.contains('subtype'))) {
          /// Handle 2FA redirect logic
          final username =
              account['username']?.toString() ??
              account['userName']?.toString();
          final result = await Navigator.push<bool>(
            context,
            MaterialPageRoute(
              builder: (context) => TotpPage(
                serverUrl: account['serverUrl'],
                database: account['database'],
                addaccount: true,
                username: username ?? '',
                password: account['password'] ?? '',
                protocol: 'https://',

                /// Assuming https or extract from url
              ),
            ),
          );
          if (result == true) {
            if (context.mounted) {
              ClearProviders.clearAllProviders(context);
            }
          }
          return;
        }

        if (errorMsg.contains('authentication') ||
            errorMsg.contains('password') ||
            errorMsg.contains('credentials')) {
          Navigator.push(
            context,
            dynamicRoute(context, BottomNavigationBarPage()),
          );
        } else {
          _showErrorDialog(
            context,
            'Switch Failed',
            _parseAccountSwitchError(e.toString()),
          );
        }
      }
    }
  }

  Future<void> _removeAccount(
    BuildContext context,
    Map<String, dynamic> account,
    SessionService sessionService,
  ) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? Colors.grey[900] : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        title: Text(
          'Remove Account',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        content: Text(
          'Are you sure you want to remove ${account['userName']} from your saved accounts?',
          style: TextStyle(color: isDark ? Colors.grey[300] : Colors.grey[700]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              elevation: 0,
              shadowColor: Colors.transparent,
              backgroundColor: StatusColors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
            ),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      /// Matched on all three keys: the same user id can exist on another
      /// server or database, and removing the wrong row would be silent.
      final accountIndex = sessionService.storedAccounts.indexWhere(
        (stored) =>
            stored['userId']?.toString() == account['userId']?.toString() &&
            stored['serverUrl'] == account['serverUrl'] &&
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
    final serverUrl = account['serverUrl'] as String?;
    final userId = account['userId'];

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
      child: ClipOval(
        child: _buildAvatarImage(serverUrl, userId, isCurrent, isDark, account),
      ),
    );
  }

  Widget _buildAvatarImage(
    String? serverUrl,
    dynamic userId,
    bool isCurrent,
    bool isDark, [
    Map<String, dynamic>? account,
  ]) {
    /// Prefer stored base64 image if available
    final imageBase64 = account != null
        ? account['imageBase64'] as String?
        : null;
    if (imageBase64 != null && imageBase64.isNotEmpty) {
      try {
        return Image.memory(
          const Base64Decoder().convert(imageBase64),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) {
            return _buildDefaultAvatarIcon(isDark);
          },
        );
      } catch (e) {}
    }

    if (serverUrl == null || userId == null) {
      return _buildDefaultAvatar(isCurrent, isDark, account);
    }

    /// Try avatar URL
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final avatarUrl =
        '$serverUrl/web/image?model=res.users&id=$userId&field=image_128&unique=$timestamp';

    return CachedNetworkImage(
      imageUrl: avatarUrl,
      fit: BoxFit.cover,
      fadeInDuration: const Duration(milliseconds: 200),
      placeholder: (context, url) {
        return Container(
          color: isDark ? Colors.grey[700] : Colors.grey[100],
          child: HugeIcon(
            icon: HugeIcons.strokeRoundedUser,
            size: 20,
            color: isDark ? Colors.grey[400] : Colors.grey[600],
          ),
        );
      },
      errorWidget: (context, url, error) {
        return _buildDefaultAvatar(isCurrent, isDark, account);
      },
    );
  }

  Widget _buildDefaultAvatar(
    bool isCurrent,
    bool isDark, [
    Map<String, dynamic>? account,
  ]) {
    final userName = account?['userName'] as String?;
    if (userName != null && userName.isNotEmpty) {
      final initials = _getUserInitials(userName);
      return Container(
        color: isDark ? Colors.grey[700] : Colors.grey[100],
        child: Center(
          child: Text(
            initials,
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

  Widget _buildDefaultAvatarIcon(bool isDark) {
    return HugeIcon(
      icon: HugeIcons.strokeRoundedUserCircle02,
      size: 35,
      color: isDark ? Colors.grey[400] : Colors.grey[600],
    );
  }

  String _getUserInitials(String userName) {
    final parts = userName.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    } else if (parts.isNotEmpty && parts[0].isNotEmpty) {
      return parts[0].substring(0, 1).toUpperCase();
    }
    return 'U';
  }

  Future<void> _performDirectAccountSwitch(
    BuildContext context,
    Map<String, dynamic> account,
    SessionService sessionService,
  ) async {
    final biometricContext = BiometricContextService();
    biometricContext.startAccountOperation('account_switch');

    try {
      final password = await sessionService
          .retrievePasswordWithMultiplePatterns(account);

      final username =
          account['username']?.toString() ?? account['userName']?.toString();

      /// Try to retrieve password

      if (password == null || password.isEmpty) {
        throw Exception('No password found for account');
      }

      ///.................. new added to clear the company selection

      /// Prefer the session this account already holds over a fresh login.
      ///
      /// A 2FA account that has cleared its TOTP challenge once must not be
      /// sent back through it just because the app switched away and back:
      /// Odoo trusts the session, not the credentials, so an RPC
      /// `authenticate` would raise the challenge again every single time.
      /// Falls through to the password login below when that session is gone
      /// — at which point the challenge really is required again.
      AppSessionData? newSession = await OdooSessionManager.resumeStoredSession(
        serverUrl: account['serverUrl'],
        database: account['database'],
        sessionId: account['sessionId']?.toString(),
        password: password,
        expectedUserId: int.tryParse(
          account['userId']?.toString() ?? account['id']?.toString() ?? '',
        ),
      );

      newSession ??= await OdooSessionManager.authenticate(
        serverUrl: account['serverUrl'],
        database: account['database'],
        username: username ?? '',
        password: password,
      );
      if (newSession == null) throw Exception('Authentication failed');

      final client = await OdooSessionManager.getClientEnsured();

      WidgetsBinding.instance.addPostFrameCallback((_) {
        context.read<CompanyProvider>().initialize();
        context.read<ProfileProvider>().fetchUserProfile();
      });

      final userCompanies = await OdooSessionManager.getAllowedCompaniesList();
      final selectedCompany = newSession.companyId;

      final fixedSession = newSession.copyWith(
        selectedCompanyId: selectedCompany,
        allowedCompanyIds: newSession.allowedCompanyIds,
      );

      await fixedSession.saveToPrefs();
      await OdooSessionManager.updateSession(fixedSession);
      sessionService.updateSession(fixedSession);

      ClearProviders.clearAllProviders(context);

      if (!context.mounted) return;

      Navigator.pop(context);

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const AppEntry()),
        (_) => false,
      );

      biometricContext.endAccountOperation('account_switch');
    } catch (e) {
      biometricContext.endAccountOperation('account_switch');
      final baseurl = account['serverUrl'];
      final protocol = baseurl.startsWith("https://") ? "https://" : "https://";

      final password = await sessionService
          .retrievePasswordWithMultiplePatterns(account);

      if (password == null || password.isEmpty) {
        throw Exception('No password found for account');
      }
      if (isTwoFactorChallenge(e)) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => TotpPage(
              protocol: protocol,
              serverUrl: baseurl,
              database: account['database'],
              username: account['username'],
              password: password,
              addaccount: true,
            ),
          ),
        );
      }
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
