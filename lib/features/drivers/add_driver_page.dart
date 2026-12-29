import 'package:mobo_projects/shared/widgets/forms/submit_lock.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/core/utils/responsive_utils.dart';
import 'package:mobo_projects/features/drivers/add_driver_provider.dart';
import 'package:mobo_projects/features/drivers/drivers_page_provider.dart';
import 'package:mobo_projects/shared/widgets/buttons/mobo_submit_button.dart';
import 'package:mobo_projects/shared/widgets/cards/mobo_card.dart';
import 'package:mobo_projects/shared/widgets/dialogs/confirm_discard_dialog.dart';
import 'package:mobo_projects/shared/widgets/forms/custom_text_field.dart';
import 'package:mobo_projects/shared/widgets/snackbars/custom_snackbar.dart';

/// Form for creating a driver.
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
  void initState() {
    super.initState();

    /// Start every visit with a blank form (a successful save no longer
    /// clears it, so the data stays visible while the screen closes).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<AddDriverProvider>().resetForm();
    });
  }

  Future<bool> _showUnsavedChangesDialog() async {
    final result = await ConfirmDiscardDialog.show(
      context,
      title: 'Discard Changes?',
      message:
          'You have unsaved changes that will be lost if you leave this page. Are you sure you want to discard these changes?',
      discardLabel: 'Discard',
      cancelLabel: 'Stay',
    );
    return result ?? false;
  }

  bool _hasUnsavedChanges() {
    final provider = context.read<AddDriverProvider>();
    return provider.nameController.text.trim().isNotEmpty ||
        provider.phoneController.text.trim().isNotEmpty ||
        provider.emailController.text.trim().isNotEmpty ||
        provider.cityController.text.trim().isNotEmpty;
  }

  Future<void> _handleBack() async {
    if (_isSubmitting) return;
    final provider = context.read<AddDriverProvider>();
    if (!_hasUnsavedChanges()) {
      provider.resetForm();
      Navigator.pop(context);
      return;
    }
    final discard = await _showUnsavedChangesDialog();
    if (discard && mounted) {
      provider.resetForm();
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _handleBack();
      },
      child: Consumer<AddDriverProvider>(
        builder: (context, provider, _) {
          /// Tapping empty space doesn't unfocus a text field by default in
          /// Flutter — without this, a focused field stays that way until
          /// something else explicitly takes focus, since nothing about
          /// tapping a bare background is inherently "a focus change."
          return SubmitLock(
            locked: provider.isSaveLoading || _isSubmitting,
            child: GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              child: Scaffold(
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
                      onPressed: _handleBack,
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: ResponsiveUtils.constrainedContent(
                    context,
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MoboCard(
                          margin: EdgeInsets.zero,
                          padding: EdgeInsets.zero,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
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
                                height: 1,
                                color: isDarkTheme
                                    ? Colors.grey[700]
                                    : Colors.grey.shade200,
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  12,
                                  16,
                                  16,
                                ),
                                child: Column(
                                  children: [
                                    CustomTextField(
                                      controller: provider.nameController,
                                      labelText: "Name",
                                      hintText: "Enter the driver's name",
                                      isRequired: true,
                                      isDark: isDarkTheme,
                                      textCapitalization:
                                          TextCapitalization.words,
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
                      ],
                    ),
                  ),
                ),

                /// Pinned to the bottom of the viewport instead of scrolling
                /// with the form content, so it stays reachable without
                /// scrolling all the way down — same placement as the reference
                /// app's sticky save button (`bottomNavigationBar`, not inline
                /// form content).
                bottomNavigationBar: Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    10,
                    16,
                    MediaQuery.of(context).padding.bottom + 12,
                  ),
                  child: MoboSubmitButton(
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
                          if (!context.mounted) return;
                          CustomSnackbar.showFailure(
                            context,
                            title: "Failed to create driver",
                            message:
                                provider.saveErrorMessage ??
                                'Something went wrong. Please try again.',
                          );
                          return;
                        }
                        if (!context.mounted) return;

                        /// The driver exists in Odoo now. A list that can't
                        /// refresh shows its own error on the drivers page.
                        final driversProvider = context
                            .read<DriversPageProvider>();
                        driversProvider.forgetDriverScope();
                        await driversProvider.fetchDrivers(resetPage: true);

                        if (!context.mounted) return;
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
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
