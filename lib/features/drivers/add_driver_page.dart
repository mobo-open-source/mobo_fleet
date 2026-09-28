import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';
import 'package:mobo_projects/features/drivers/add_driver_provider.dart';
import 'package:mobo_projects/features/drivers/drivers_page_provider.dart';
import 'package:mobo_projects/shared/widgets/buttons/mobo_submit_button.dart';
import 'package:mobo_projects/shared/widgets/forms/custom_text_field.dart';
import 'package:mobo_projects/shared/widgets/snackbars/custom_snackbar.dart';

class AddDriverPage extends StatefulWidget {
  const AddDriverPage({super.key});

  @override
  State<AddDriverPage> createState() => _AddDriverPageState();
}

class _AddDriverPageState extends State<AddDriverPage> {
  /// Spans the whole tap-to-navigate flow (create + list refresh + pop),
  /// not just the provider's RPC-scoped `isSaveLoading`, so the button
  /// can't be double-tapped while any of that is in flight.
  bool _isSubmitting = false;

  @override
  Widget build(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;

    return Consumer<AddDriverProvider>(
      builder: (context, provider, _) {
        return Scaffold(
          appBar: AppBar(
            surfaceTintColor: Colors.transparent,
            backgroundColor: Colors.transparent,
            elevation: 0,
            leading: SizedBox(
              width: 36,
              height: 36,
              child: IconButton(
                icon: HugeIcon(
                  icon: HugeIcons.strokeRoundedArrowLeft01,
                  color: isDarkTheme
                      ? AllDesigns.whiteColor
                      : AllDesigns.blackColor,
                  size: 25,
                ),
                onPressed: () {
                  provider.resetForm();
                  Navigator.pop(context);
                },
              ),
            ),
            title: Text(
              "Create Driver",
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: isDarkTheme
                    ? AllDesigns.whiteColor
                    : AllDesigns.blackColor,
              ),
            ),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: AppTheme.surface(isDarkTheme),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(
                      color: AppTheme.cardBorder(isDarkTheme),
                      width: 0.5,
                    ),
                    boxShadow: AppShadows.card,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          "Driver Information",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: isDarkTheme
                                ? AllDesigns.whiteColor
                                : AllDesigns.blackColor,
                          ),
                        ),
                      ),
                      Divider(
                        color: isDarkTheme
                            ? Colors.grey[700]
                            : Colors.grey.shade200,
                        indent: 10,
                        endIndent: 10,
                      ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            CustomTextField(
                              controller: provider.nameController,
                              labelText: "Name",
                              hintText: "Enter the driver's name",
                              isRequired: true,
                              isDark: isDarkTheme,
                              textCapitalization: TextCapitalization.words,
                              errorText: provider.nameError
                                  ? "Name is required"
                                  : null,
                              onChanged: (_) {
                                if (provider.nameError) {
                                  provider.validateRequiredFields();
                                }
                              },
                            ),
                            const SizedBox(height: 14),
                            CustomTextField(
                              controller: provider.phoneController,
                              labelText: "Phone",
                              hintText: "Enter phone number",
                              isDark: isDarkTheme,
                              keyboardType: TextInputType.phone,
                            ),
                            const SizedBox(height: 14),
                            CustomTextField(
                              controller: provider.emailController,
                              labelText: "Email",
                              hintText: "Enter email address",
                              isDark: isDarkTheme,
                              keyboardType: TextInputType.emailAddress,
                            ),
                            const SizedBox(height: 14),
                            CustomTextField(
                              controller: provider.cityController,
                              labelText: "City",
                              hintText: "Enter city",
                              isDark: isDarkTheme,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                MoboSubmitButton(
                  label: "Add Driver",
                  loadingLabel: "Adding...",
                  isLoading: provider.isSaveLoading || _isSubmitting,
                  isReady: provider.canSave,
                  onPressed: () async {
                    /// Tapping while incomplete runs validation so the missing
                    /// field is named, instead of nothing happening.
                    if (!provider.validateRequiredFields()) return;

                    setState(() => _isSubmitting = true);
                    try {
                      final success = await provider.createDriver();
                      if (!success) {
                        if (!mounted) return;
                        CustomSnackbar.showError(
                          context,
                          "Failed to create driver",
                        );
                        return;
                      }
                      if (!mounted) return;
                      final driversProvider = context
                          .read<DriversPageProvider>();
                      await driversProvider.fetchDrivers(resetPage: true);

                      if (!mounted) return;
                      Navigator.pop(context);
                      CustomSnackbar.showSuccess(
                        context,
                        "Driver created successfully",
                      );
                    } finally {
                      if (mounted) {
                        setState(() => _isSubmitting = false);
                      }
                    }
                  },
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        );
      },
    );
  }
}
