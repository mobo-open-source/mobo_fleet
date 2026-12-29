import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/features/dashboard/dashboard_provider.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../core/services/biometric_service.dart';
import '../../../shared/widgets/section_card.dart';
import '../widgets/switch_tile.dart';
import '../widgets/fuel_service_types_sheet.dart';
import '../widgets/value_tile.dart';
import '../../../shared/widgets/action_tile.dart';
import '../../../shared/widgets/snackbars/custom_snackbar.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:mobo_projects/shared/services/review_service.dart';

/// The app's settings: appearance, app lock, currency and fuel service types.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  /// Biometric authentication state
  bool _isBiometricEnabled = false;
  bool _isBiometricAvailable = false;
  String _authStatusDescription = 'Checking authentication status...';

  @override
  void initState() {
    super.initState();
    _loadBiometricSettings();

    /// After the first frame: it notifies, and this screen is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<SettingsProvider>().refreshCurrency();
    });
  }

  Future<void> _refreshCurrency(SettingsProvider settings) async {
    final refreshed = await settings.refreshCurrency();
    if (!mounted) return;
    if (refreshed) {
      CustomSnackbar.showInfo(context, 'Currency refreshed');
    } else {
      CustomSnackbar.showError(
        context,
        'Could not read the currency from Odoo. Please try again.',
      );
    }
  }

  Future<void> _loadBiometricSettings() async {
    try {
      final isEnabled = await BiometricService.isBiometricEnabled();
      final isAvailable = await BiometricService.isBiometricAvailable();
      final description = isAvailable
          ? (isEnabled
                ? 'Biometric authentication is enabled'
                : 'Biometric authentication is available but disabled')
          : 'Biometric authentication is not available on this device';

      if (mounted) {
        setState(() {
          _isBiometricEnabled = isEnabled;
          _isBiometricAvailable = isAvailable;
          _authStatusDescription = description;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _authStatusDescription =
            'Could not check whether this device can lock the app',
      );
    }
  }

  Future<void> _toggleBiometric(bool enabled) async {
    try {
      if (enabled) {
        /// Test authentication before enabling
        final canAuthenticate =
            await BiometricService.authenticateWithBiometrics(
              reason: 'Authenticate to enable biometric login',
            );
        if (!canAuthenticate) {
          if (mounted) {
            CustomSnackbar.showError(
              context,
              'Authentication failed. Biometric authentication not enabled.',
            );
          }
          return;
        }
      }

      await BiometricService.setBiometricEnabled(enabled);
      await _loadBiometricSettings();

      /// Refresh status

      if (mounted) {
        if (enabled) {
          CustomSnackbar.showSuccess(
            context,
            'Biometric authentication enabled successfully',
          );
        } else {
          CustomSnackbar.showInfo(context, 'Biometric authentication disabled');
        }
      }
    } catch (e) {
      if (mounted) {
        CustomSnackbar.showError(
          context,
          'Failed to ${enabled ? 'enable' : 'disable'} biometric authentication. Please try again.',
        );
      }
    }
  }

  Widget _buildAboutContent(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : Colors.black87;
    final textSecondary = isDark ? Colors.grey[400] : Colors.grey[600];

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          /// Action items
          ActionTile(
            title: 'Visit Website',
            subtitle: 'www.cybrosys.com',
            icon: HugeIcons.strokeRoundedGlobe02,
            onTap: () => _launchUrlSmart(
              'https://www.cybrosys.com/',
              title: 'Our Website',
            ),
          ),
          ActionTile(
            title: 'Contact Us',
            subtitle: 'info@cybrosys.com',
            icon: HugeIcons.strokeRoundedMail01,
            onTap: () => _launchUrlSmart('mailto:info@cybrosys.com'),
          ),

          if (Theme.of(context).platform == TargetPlatform.android)
            ActionTile(
              title: 'More Apps',
              subtitle: 'View our other apps on Play Store',
              icon: HugeIcons.strokeRoundedPlayStore,
              onTap: () => _launchUrlSmart(
                'https://play.google.com/store/apps/dev?id=7163004064816759344&pli=1',
                title: 'Play Store',
              ),
            ),
          if (Theme.of(context).platform == TargetPlatform.iOS)
            ActionTile(
              title: 'More Apps',
              subtitle: 'View our other apps on App Store',
              icon: HugeIcons.strokeRoundedAppStore,
              onTap: () => _launchUrlSmart(
                'https://apps.apple.com/in/developer/cybrosys-technologies/id1805306445',
                title: 'App Store',
              ),
            ),

          const SizedBox(height: 16),
          Divider(color: isDark ? Colors.grey[800] : Colors.grey[200]),
          const SizedBox(height: 16),

          /// Social links
          Center(
            child: Text(
              'Follow Us',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildSocialButton(
                context,
                'assets/images/social/facebook.png',
                const Color(0xFF1877F2),
                'Facebook',
                () => _launchUrlSmart(
                  'https://www.facebook.com/cybrosystechnologies',
                  title: 'Facebook',
                ),
              ),
              _buildSocialButton(
                context,
                'assets/images/social/linkedin.png',
                const Color(0xFF0077B5),
                'LinkedIn',
                () => _launchUrlSmart(
                  'https://www.linkedin.com/company/cybrosys/',
                  title: 'LinkedIn',
                ),
              ),
              _buildSocialButton(
                context,
                'assets/images/social/instagram.png',
                const Color(0xFFE4405F),
                'Instagram',
                () => _launchUrlSmart(
                  'https://www.instagram.com/cybrosystech/',
                  title: 'Instagram',
                ),
              ),
              _buildSocialButton(
                context,
                'assets/images/social/youtube.png',
                const Color(0xFFFF0000),
                'YouTube',
                () => _launchUrlSmart(
                  'https://www.youtube.com/channel/UCKjWLm7iCyOYINVspCSanjg',
                  title: 'YouTube',
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),
          Center(
            child: Text(
              '© ${DateTime.now().year} Cybrosys Technologies',
              style: TextStyle(fontSize: 12, color: textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _launchUrlSmart(String url, {String? title}) async {
    final uri = Uri.parse(url);
    try {
      /// On emulators there may be no external browser/email apps.
      /// Use in-app browser for http/https; external for others (mailto:, tel:, etc.).
      final isWeb = uri.scheme == 'http' || uri.scheme == 'https';
      final mode = isWeb
          ? LaunchMode.inAppBrowserView
          : LaunchMode.externalApplication;

      final ok = await launchUrl(uri, mode: mode);
      if (!ok) {
        if (!mounted) return;
        CustomSnackbar.showError(
          context,
          'No app available to open this link.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      CustomSnackbar.showError(context, 'Could not open this link.');
    }
  }

  Widget _buildSocialButton(
    BuildContext context,
    String imagePath,
    Color underlineColor,
    String label,
    VoidCallback onPressed,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: onPressed,
          child: Container(
            width: 46,
            height: 46,
            padding: const EdgeInsets.all(12),
            child: Image.asset(
              imagePath,
              width: 24,
              height: 24,
              fit: BoxFit.contain,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          width: 48,
          height: 3,
          decoration: BoxDecoration(
            color: underlineColor,
            borderRadius: BorderRadius.circular(1.5),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor = isDark ? Colors.grey[900]! : Colors.grey[50]!;

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        forceMaterialTransparency: true,
        title: Text(
          'Settings',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black,
          ),
        ),
        backgroundColor: isDark ? Colors.grey[900] : Colors.grey[50],
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: HugeIcon(
            icon: HugeIcons.strokeRoundedArrowLeft01,
            color: isDark ? Colors.white : Colors.black,
          ),
        ),
      ),
      body: Consumer<SettingsProvider>(
        builder: (context, settingsProvider, child) {
          return ResponsiveUtils.constrainedContent(
            context,
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SectionCard(
                  title: 'Appearance',
                  icon: HugeIcons.strokeRoundedPaintBoard,
                  children: [
                    Consumer<ThemeProvider>(
                      builder: (context, themeProvider, child) {
                        return SwitchTile(
                          title: 'Dark Mode',
                          subtitle: 'Switch between light and dark themes',
                          icon: HugeIcons.strokeRoundedMoon02,
                          value: themeProvider.isDarkMode,
                          onChanged: (value) async {
                            await themeProvider.toggleTheme();
                            if (context.mounted) {
                              CustomSnackbar.showSuccess(
                                context,
                                'Theme changed to ${value ? 'dark' : 'light'} mode',
                              );
                            }
                          },
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SectionCard(
                  title: 'Security',
                  icon: HugeIcons.strokeRoundedSecurity,
                  children: [
                    SwitchTile(
                      title: 'App Lock',
                      subtitle: _authStatusDescription,
                      icon: HugeIcons.strokeRoundedFingerprintScan,
                      value: _isBiometricEnabled,
                      onChanged: (value) {
                        if (_isBiometricAvailable) {
                          _toggleBiometric(value);
                        } else {
                          CustomSnackbar.showError(
                            context,
                            'Biometric authentication not available on this device',
                          );
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                SectionCard(
                  title: 'Region',
                  icon: HugeIcons.strokeRoundedSettings02,
                  headerTrailing: IconButton(
                    tooltip: 'Refresh',
                    onPressed: settingsProvider.isLoadingCurrency
                        ? null
                        : () => _refreshCurrency(settingsProvider),
                    icon: const Icon(Icons.refresh, size: 18),
                  ),
                  children: [
                    ValueTile(
                      title: 'Currency',
                      subtitle: 'The currency of your company in Odoo',
                      icon: HugeIcons.strokeRoundedDollar01,
                      value: settingsProvider.companyCurrency?.fullName,
                      isLoading: settingsProvider.isLoadingCurrency,
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                /// Fleet Section
                SectionCard(
                  title: 'Fleet',
                  icon: HugeIcons.strokeRoundedCar01,
                  children: [
                    ActionTile(
                      title: 'Fuel Service Types',
                      subtitle:
                          'Choose which service types count as fuel. Odoo has '
                          'no fuel category, so the app cannot infer this.',
                      icon: HugeIcons.strokeRoundedGasStove,
                      onTap: () async {
                        final dashboardProvider = context
                            .read<DashboardProvider>();
                        final saved = await showFuelServiceTypesSheet(context);
                        if (!saved || !context.mounted) return;

                        /// Fuel Cost and the Service/Fuel split are both derived
                        /// from this, so nothing on screen is right until the
                        /// dashboard is rebuilt.
                        await dashboardProvider.refreshDashboard(context);
                        if (!context.mounted) return;
                        CustomSnackbar.showSuccess(
                          context,
                          'Fuel service types updated',
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SectionCard(
                  title: 'Help & Support',
                  icon: HugeIcons.strokeRoundedCustomerSupport,
                  children: [
                    ActionTile(
                      title: 'Rate Us',
                      subtitle: 'Enjoying the app? Leave us a review',
                      icon: HugeIcons.strokeRoundedStarCircle,

                      /// The Play in-app review dialog can silently no-op even
                      /// when the API reports success (Google enforces an
                      /// undisclosed daily quota per install, and the dialog
                      /// never shows at all in a sideloaded/debug build) — this
                      /// opens the store listing directly as a fallback that
                      /// always works.
                      onTap: () => ReviewService().openStoreListing(),
                    ),
                    ActionTile(
                      title: 'Odoo Help Center',
                      subtitle: 'Documentation, guides and resources',
                      icon: HugeIcons.strokeRoundedHelpCircle,
                      onTap: () => _launchUrlSmart(
                        'https://www.odoo.com/documentation',
                        title: 'Odoo Help Center',
                      ),
                    ),
                    ActionTile(
                      title: 'Odoo Support',
                      subtitle: 'Create a ticket with Odoo Support',
                      icon: HugeIcons.strokeRoundedCustomerSupport,
                      onTap: () => _launchUrlSmart(
                        'https://www.odoo.com/help',
                        title: 'Odoo Support',
                      ),
                    ),
                    ActionTile(
                      title: 'Odoo Community Forum',
                      subtitle: 'Ask the community for help',
                      icon: HugeIcons.strokeRoundedUserGroup,
                      onTap: () => _launchUrlSmart(
                        'https://www.odoo.com/forum/help-1',
                        title: 'Odoo Forum',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SectionCard(
                  title: 'About',
                  icon: HugeIcons.strokeRoundedBuilding06,
                  children: [_buildAboutContent(context)],
                ),
                const SizedBox(height: 16),
              ],
            ),
          );
        },
      ),
    );
  }
}
