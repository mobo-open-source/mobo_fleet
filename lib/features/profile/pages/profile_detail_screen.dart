import 'package:mobo_projects/shared/widgets/forms/submit_lock.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import '../providers/profile_provider.dart';
import '../widgets/edit_address_dialog.dart';
import '../widgets/related_company_dialog.dart';
import '../../../shared/widgets/avatars/initials_avatar.dart';
import '../../../shared/widgets/connection_status_widget.dart';
import '../../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../../shared/widgets/dialogs/confirm_discard_dialog.dart';
import '../../../shared/widgets/sheets/image_source_action_sheet.dart';
import '../../../shared/widgets/images/full_image_screen.dart';
import '../../../shared/widgets/loaders/list_shimmer.dart';
import '../../../core/exceptions/app_exceptions.dart';
import '../../../core/security/app_lock.dart';
import '../../../core/services/haptics_service.dart';
import '../../../core/utils/odoo_error_text.dart';
import '../../../core/utils/responsive_utils.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';

/// The user's own details, which can be edited here.
class ProfileDetailScreen extends StatefulWidget {
  const ProfileDetailScreen({super.key});

  @override
  State<ProfileDetailScreen> createState() => _ProfileDetailScreenState();
}

class _ProfileDetailScreenState extends State<ProfileDetailScreen> {
  bool _isEditMode = false;
  bool _isSaving = false;
  bool _saveSuccess = false;
  File? _pickedImageFile;
  final ImagePicker _picker = ImagePicker();

  /// Form key for validation
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  /// Text controllers for editable fields
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _mobileController = TextEditingController();
  final TextEditingController _websiteController = TextEditingController();
  final TextEditingController _functionController = TextEditingController();

  /// The editable fields, by their name in the profile.
  late final Map<String, TextEditingController> _fields = {
    'name': _nameController,
    'email': _emailController,
    'phone': _phoneController,
    'mobile': _mobileController,
    'website': _websiteController,
    'function': _functionController,
  };

  /// What the fields were filled with when editing began. Compared with this,
  /// and not with the profile, which may be loaded again while the user types.
  final Map<String, String> _filledWith = {};

  /// Related company state
  int? _relatedCompanyId;
  String? _relatedCompanyName;

  /// Shown instead of the name while that is not known.
  String? _relatedCompanyNote = 'Loading...';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadRelatedCompany());
  }

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String _normalizeForEdit(dynamic value) {
    if (value == null) return '';
    if (value is bool) return value ? 'true' : '';
    final s = value.toString().trim();
    if (s.isEmpty) return '';
    if (s.toLowerCase() == 'false') return '';
    return s;
  }

  /// Fills the fields with the profile as it is now, and lets the user edit.
  void _startEdit() {
    final userData = context.read<ProfileProvider>().userData;
    if (userData == null) return;
    for (final field in _fields.entries) {
      final value = _normalizeForEdit(userData[field.key]);
      field.value.text = value;
      _filledWith[field.key] = value;
    }
    setState(() => _isEditMode = true);
  }

  /// What the user has changed, by the names of [_fields].
  Map<String, String> _changedFields() {
    /// Odoo 19 has no mobile number, and the field is not shown then.
    final noMobile = context.read<ProfileProvider>().serverHasNoMobileField;
    return {
      for (final field in _fields.entries)
        if (!(noMobile && field.key == 'mobile') &&
            field.value.text.trim() != _filledWith[field.key])
          field.key: field.value.text.trim(),
    };
  }

  Future<void> _loadRelatedCompany() async {
    final provider = context.read<ProfileProvider>();
    Map<String, dynamic>? company;
    String? note;
    try {
      company = await provider.loadRelatedCompany();
    } on AccountChangedException {
      return;
    } catch (_) {
      note = 'Could not be loaded';
    }
    if (!mounted) return;
    setState(() {
      _relatedCompanyNote = note;
      if (note != null) return;
      _relatedCompanyId = company?['id'] as int?;
      _relatedCompanyName = company?['name'] as String?;
    });
  }

  /// Loads the page again. What was shown stays when that fails.
  Future<void> _refresh() async {
    final provider = context.read<ProfileProvider>();
    await provider.fetchUserProfile(forceRefresh: true);
    if (!mounted) return;
    if (provider.error != null && provider.userData != null) {
      CustomSnackbar.showError(context, provider.error!);
    }
    await _loadRelatedCompany();
  }

  void _cancelEdit() => setState(() => _isEditMode = false);

  Future<void> _pickImageFromSource(ImageSource source) async {
    final provider = context.read<ProfileProvider>();
    try {
      final picked = await AppLock.errand(
        () =>
            _picker.pickImage(source: source, imageQuality: 80, maxWidth: 600),
      );
      if (picked == null || !mounted) return;

      final bytes = await picked.readAsBytes();
      if (!mounted) return;

      setState(() => _pickedImageFile = File(picked.path));
      final result = await _whileLoading(
        'Saving Image',
        () => provider.save({'image_1920': base64Encode(bytes)}),
      );
      _tellResult(result, 'Image updated successfully');
    } on AccountChangedException {
      return;
    } catch (e) {
      _tellFailure('Failed to update image', OdooErrorText.message(e));
    } finally {
      /// The profile has the photo now, or the old one is still there.
      if (mounted) setState(() => _pickedImageFile = null);
    }
  }

  void _showImageSourceActionSheet() {
    showImageSourceActionSheet(context, onSourceSelected: _pickImageFromSource);
  }

  Future<void> _saveAllChanges() async {
    if (!_formKey.currentState!.validate()) {
      CustomSnackbar.showError(
        context,
        'Please fix the validation errors before saving',
      );
      return;
    }

    final provider = context.read<ProfileProvider>();
    final changes = _changedFields();
    setState(() => _isSaving = true);
    try {
      final result = await _whileLoading(
        'Saving Changes',
        () => provider.save(changes),
      );
      if (!mounted) return;

      /// What was refused stays in its field, to correct it.
      for (final field in [...result.saved.keys, ...result.waiting.keys]) {
        _filledWith[field] = changes[field]!;
      }
      if (result.saved.isNotEmpty) _saveSuccess = true;
      if (result.refused.isEmpty) setState(() => _isEditMode = false);
      _tellResult(result, 'Profile updated successfully');
    } on AccountChangedException {
      return;
    } catch (e) {
      _tellFailure('Failed to save changes', OdooErrorText.message(e));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  /// Says what became of a save: accepted by Odoo, kept for later, or refused.
  void _tellResult(ProfileSaveResult result, String success) {
    if (result.refused.isNotEmpty) {
      final nothingSaved = result.saved.isEmpty && result.waiting.isEmpty;
      _tellFailure(
        nothingSaved ? 'Not saved' : 'Not everything was saved',
        describeRefusals(result.refused),
      );
      return;
    }
    if (!mounted) return;
    if (result.waiting.isNotEmpty) {
      CustomSnackbar.showInfo(
        context,
        'Saved on this device. It is sent to Odoo as soon as there is a connection.',
      );
      return;
    }
    if (HapticsService.isSupported) HapticsService.success();
    CustomSnackbar.showSuccess(context, success);
  }

  void _tellFailure(String title, String reason) {
    if (!mounted) return;
    if (HapticsService.isSupported) HapticsService.error();
    CustomSnackbar.showFailure(context, title: title, message: reason);
  }

  Future<void> _handleBack() async {
    if (_isSaving) return;
    if (_isEditMode && _hasUnsavedChanges()) {
      final shouldPop = await _showUnsavedChangesDialog();
      if (shouldPop && mounted) {
        Navigator.of(context).pop(_saveSuccess);
      }
      return;
    }
    if (mounted) {
      Navigator.of(context).pop(_saveSuccess);
    }
  }

  bool _hasUnsavedChanges() => _changedFields().isNotEmpty;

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

  /// Shows a dialog with [message] while [action] runs. Back does not close it:
  /// the action would go on behind it.
  Future<T> _whileLoading<T>(
    String message,
    Future<T> Function() action,
  ) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final dialog = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          PopScope(canPop: false, child: _buildLoadingDialog(message)),
    );
    navigator.push(dialog);
    try {
      return await action();
    } finally {
      if (dialog.isActive) navigator.removeRoute(dialog);
    }
  }

  Widget _buildLoadingDialog(String message) {
    return Builder(
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          backgroundColor: isDark ? const Color(0xFF212121) : Colors.white,
          elevation: 8,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.12)
                        : const Color(0xFF1E88E5).withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: LoadingAnimationWidget.fourRotatingDots(
                    color: isDark ? Colors.white : const Color(0xFF1E88E5),
                    size: 32,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  message,
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : Colors.grey[900],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Please wait while we process your request',
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showEditAddressDialog() async {
    final provider = context.read<ProfileProvider>();
    final userData = provider.userData;
    if (userData == null) return;
    if (!provider.canEditAddress) {
      CustomSnackbar.showError(
        context,
        'Your address could not be loaded, so it can\'t be changed. '
        'Refresh the page and try again.',
      );
      return;
    }

    final result = await showDialog<ProfileSaveResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => EditAddressDialog(address: userData),
    );
    if (result != null) _tellResult(result, 'Address updated successfully');
  }

  Future<void> _showRelatedCompanyPicker() async {
    final provider = context.read<ProfileProvider>();
    final partner = provider.userData?['partner_id'];
    if (partner is! List || partner.isEmpty) {
      CustomSnackbar.showError(
        context,
        'Partner record not found for this user',
      );
      return;
    }

    final selected = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => RelatedCompanyDialog(
        search: provider.searchCompanies,
        selectedId: _relatedCompanyId,
      ),
    );
    if (selected == null || !mounted) return;
    try {
      await _whileLoading(
        'Updating Related Company',
        () => provider.updateRelatedCompany(selected['id'] as int),
      );
      if (!mounted) return;
      setState(() {
        _relatedCompanyId = selected['id'] as int;
        _relatedCompanyName = '${selected['name']}';
        _relatedCompanyNote = null;
      });
      CustomSnackbar.showSuccess(context, 'Related Company updated');
    } on AccountChangedException {
      return;
    } catch (e) {
      _tellFailure(
        'Failed to update related company',
        OdooErrorText.message(e),
      );
    }
  }

  Widget _buildCustomTextField(
    BuildContext context,
    String labelText,
    String? value,
    List<List<dynamic>> icon, {
    VoidCallback? onEdit,
    bool disabled = false,
    TextEditingController? controller,
    TextInputType? keyboardType,
    bool showNonEditableMessage = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final displayValue =
        (value == null ||
            value.trim().isEmpty ||
            value.trim().toLowerCase() == 'false')
        ? 'Not set'
        : value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          labelText,
          style: TextStyle(
            fontFamily: GoogleFonts.manrope(
              fontWeight: FontWeight.w400,
            ).fontFamily,
            color: isDark ? Colors.white70 : const Color(0xff7F7F7F),
          ),
        ),
        const SizedBox(height: 8),
        _isEditMode && controller != null && !disabled
            ? _buildEditableField(
                context,
                controller,
                keyboardType,
                labelText,
                isDark,
              )
            : _buildDisplayField(
                context,
                displayValue,
                icon,
                isDark,
                onEdit: onEdit,
                labelText: labelText,
                showNonEditableMessage: showNonEditableMessage,
              ),
      ],
    );
  }

  Widget _buildDisplayField(
    BuildContext context,
    String displayValue,
    List<List<dynamic>> icon,
    bool isDark, {
    VoidCallback? onEdit,
    String? labelText,
    bool showNonEditableMessage = false,
  }) {
    return GestureDetector(
      onTap:
          onEdit ??
          (showNonEditableMessage && labelText != null
              ? () {
                  if (mounted) {
                    CustomSnackbar.showInfo(
                      context,
                      '$labelText cannot be modified from this screen',
                    );
                  }
                }
              : null),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: isDark ? const Color(0xFF2A2A2A) : const Color(0xffF8FAFB),
          border: Border.all(color: Colors.transparent, width: 1),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              HugeIcon(
                icon: icon,
                color: isDark ? Colors.white70 : Colors.black,
                size: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  displayValue,
                  style: TextStyle(
                    fontFamily: GoogleFonts.manrope(
                      fontWeight: FontWeight.w600,
                    ).fontFamily,
                    color: displayValue == 'Not set'
                        ? (isDark ? Colors.grey[500] : Colors.grey[500])
                        : (isDark ? Colors.white70 : const Color(0xff000000)),
                    fontStyle: displayValue == 'Not set'
                        ? FontStyle.italic
                        : FontStyle.normal,
                    fontSize: 14,
                    height: 1.2,
                    letterSpacing: 0.0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEditableField(
    BuildContext context,
    TextEditingController controller,
    TextInputType? keyboardType,
    String labelText,
    bool isDark,
  ) {
    return Focus(
      child: Builder(
        builder: (context) {
          final hasFocus = Focus.of(context).hasFocus;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: isDark
                      ? const Color(0xFF2A2A2A)
                      : const Color(0xffF8FAFB),
                  border: Border.all(
                    color: hasFocus
                        ? Theme.of(context).primaryColor
                        : Colors.transparent,
                    width: 1,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      HugeIcon(
                        icon: _getIconForField(labelText),
                        color: isDark ? Colors.white70 : Colors.black,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: controller,
                          keyboardType: keyboardType,
                          validator: _getValidatorForField(labelText),
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          style: TextStyle(
                            fontFamily: GoogleFonts.manrope(
                              fontWeight: FontWeight.w600,
                            ).fontFamily,
                            color: isDark
                                ? Colors.white70
                                : const Color(0xff000000),
                            fontSize: 14,
                            height: 1.2,
                            letterSpacing: 0.0,
                          ),
                          decoration: InputDecoration(
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            hintText: controller.text.isEmpty
                                ? 'Enter $labelText'
                                : null,
                            hintStyle: TextStyle(
                              fontFamily: GoogleFonts.manrope(
                                fontWeight: FontWeight.w600,
                              ).fontFamily,
                              color: isDark
                                  ? Colors.grey[500]
                                  : Colors.grey[500],
                              fontStyle: FontStyle.italic,
                              fontSize: 14,
                              height: 1.2,
                              letterSpacing: 0.0,
                            ),
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                            errorStyle: const TextStyle(height: 0, fontSize: 0),
                          ),
                          cursorColor: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_getValidatorForField(labelText) != null)
                _buildErrorMessage(controller, labelText, isDark),
            ],
          );
        },
      ),
    );
  }

  List<List<dynamic>> _getIconForField(String labelText) {
    switch (labelText.toLowerCase()) {
      case 'full name':
        return HugeIcons.strokeRoundedUserAccount;
      case 'email':
        return HugeIcons.strokeRoundedMail01;
      case 'phone':
        return HugeIcons.strokeRoundedCall02;
      case 'mobile':
        return HugeIcons.strokeRoundedSmartPhone01;
      case 'website':
        return HugeIcons.strokeRoundedWebDesign02;
      case 'job title':
        return HugeIcons.strokeRoundedWorkHistory;
      default:
        return HugeIcons.strokeRoundedUserAccount;
    }
  }

  String? Function(String?)? _getValidatorForField(String labelText) {
    switch (labelText.toLowerCase()) {
      case 'email':
        return (value) {
          if (value == null || value.trim().isEmpty) return null;
          final emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
          if (!emailRegex.hasMatch(value.trim())) {
            return 'Please enter a valid email address';
          }
          return null;
        };
      case 'website':
        return (value) {
          if (value == null || value.trim().isEmpty) return null;
          final urlRegex = RegExp(
            r'^(https?:\/\/)?(www\.)?[a-zA-Z0-9-]+(\.[a-zA-Z]{2,})+(\/.*)?$',
          );
          if (!urlRegex.hasMatch(value.trim())) {
            return 'Please enter a valid website URL';
          }
          return null;
        };
      default:
        return null;
    }
  }

  Widget _buildErrorMessage(
    TextEditingController controller,
    String labelText,
    bool isDark,
  ) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, child) {
        final validator = _getValidatorForField(labelText);
        final errorMessage = validator?.call(value.text);
        if (errorMessage == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 4, left: 4),
          child: Text(
            errorMessage,
            style: TextStyle(
              color: StatusColors.red,
              fontSize: 12,
              fontWeight: FontWeight.w400,
            ),
          ),
        );
      },
    );
  }

  Widget _buildProfileImageSection(
    BuildContext context,
    bool isDark,
    bool isEditingDisabled,
    Uint8List? userAvatar,
    String? userName,
  ) {
    Widget photoWidget;
    if (_pickedImageFile != null) {
      photoWidget = ClipOval(
        child: Image.file(
          _pickedImageFile!,
          width: 120,
          height: 120,
          fit: BoxFit.cover,
        ),
      );
    } else if (userAvatar != null) {
      photoWidget = ClipOval(
        child: Image.memory(
          userAvatar,
          width: 120,
          height: 120,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            /// If image decoding fails
            return InitialsAvatar(name: userName, diameter: 120);
          },
        ),
      );
    } else {
      photoWidget = InitialsAvatar(name: userName, diameter: 120);
    }

    return Center(
      child: Column(
        children: [
          GestureDetector(
            onTap: (!_isEditMode && userAvatar != null)
                ? () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => FullImageScreen(
                          title: 'Profile Photo',
                          imageBytes: userAvatar,
                        ),
                      ),
                    );
                  }
                : null,
            child: Stack(
              children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isDark ? Colors.grey[600]! : Colors.grey[300]!,
                      width: 3,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: photoWidget,
                ),
                if (_isEditMode && !isEditingDisabled)
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: InkWell(
                      onTap: _showImageSourceActionSheet,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Theme.of(context).primaryColor,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark ? Colors.grey[900]! : Colors.white,
                            width: 3,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.2),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const HugeIcon(
                          icon: HugeIcons.strokeRoundedCamera02,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Consumer<ProfileProvider>(
            builder: (context, provider, child) {
              final userData = provider.userData;
              if (userData != null &&
                  _normalizeForEdit(userData['name']).isNotEmpty) {
                return Text(
                  _normalizeForEdit(userData['name']),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                    color: isDark ? Colors.grey[400] : Colors.grey[800],
                    letterSpacing: 0.1,
                  ),
                  textAlign: TextAlign.center,
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    /// Allow editing while offline; provider will queue updates for sync
    final bool isEditingDisabled = false;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: SubmitLock(
        locked: _isSaving,
        child: Scaffold(
          appBar: AppBar(
            title: Text(
              'Profile Details',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black,
                fontSize: 18,
              ),
            ),
            leading: IconButton(
              onPressed: () async {
                await _handleBack();
              },
              icon: HugeIcon(
                icon: HugeIcons.strokeRoundedArrowLeft01,
                color: isDark ? Colors.white : Colors.black,
              ),
            ),
            actions: [
              /// Pending sync action (visible when there are queued updates)
              Consumer<ProfileProvider>(
                builder: (context, provider, _) {
                  if (!provider.hasPendingUpdates) {
                    return const SizedBox.shrink();
                  }
                  final enabled = provider.hasInternet;
                  return TextButton(
                    onPressed: enabled
                        ? () async {
                            final sent = await provider.processPendingUpdates();
                            if (!context.mounted) return;
                            if (sent) {
                              CustomSnackbar.showSuccess(
                                context,
                                'Synced pending changes',
                              );
                            } else if (provider.hasPendingUpdates) {
                              /// When Odoo refused a change, the provider
                              /// has already said why.
                              CustomSnackbar.showError(
                                context,
                                'Could not sync pending changes. Please try again.',
                              );
                            }
                          }
                        : null,
                    child: Text(
                      'Sync',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.2,
                        color: enabled
                            ? (isDark
                                  ? Colors.white
                                  : Theme.of(context).primaryColor)
                            : (isDark ? Colors.white24 : Colors.black26),
                      ),
                    ),
                  );
                },
              ),
              if (_isEditMode)
                Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: TextButton(
                    onPressed: _isSaving ? null : _cancelEdit,
                    child: Text(
                      'Cancel',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.2,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 0.0),
                child: ListenableBuilder(
                  listenable: Listenable.merge(_fields.values),
                  builder: (context, _) {
                    /// In edit mode, Save needs the required name filled and at
                    /// least one real change.
                    final bool canSave =
                        !_isEditMode ||
                        (_nameController.text.trim().isNotEmpty &&
                            _hasUnsavedChanges());
                    return TextButton(
                      onPressed: isEditingDisabled || _isSaving || !canSave
                          ? null
                          : _isEditMode
                          ? _saveAllChanges
                          : _startEdit,
                      child: Text(
                        _isEditMode ? 'Save' : 'Edit',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.2,
                          color: _isEditMode
                              ? (isDark ? Colors.white : Colors.black)
                              : isDark
                              ? Colors.white
                              : Theme.of(context).primaryColor,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
            backgroundColor: isDark ? Colors.grey[900]! : Colors.white,
          ),
          backgroundColor: isDark ? Colors.grey[900]! : Colors.white,
          body: Consumer<ProfileProvider>(
            builder: (context, provider, child) {
              /// Prefer cached data; avoid shimmer when offline
              if (provider.userData == null) {
                if (!provider.hasInternet) {
                  /// Offline: no shimmer, show friendly offline placeholder
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.wifi_off_rounded,
                            size: 40,
                            color: Colors.grey,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'You are offline. Profile will appear when data is available.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: _refresh,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                if (provider.isLoading) {
                  return ListShimmer.buildListShimmer(
                    context,
                    itemCount: 1,
                    type: ShimmerType.profile,
                  );
                }
                return ConnectionStatusWidget(
                  serverUnreachable: provider.isConnectivityFailure,
                  customMessage: provider.error,
                  onRetry: _refresh,
                );
              }

              final userData = provider.userData!;
              return RefreshIndicator(
                onRefresh: _refresh,
                child: SingleChildScrollView(
                  child: ResponsiveUtils.constrainedContent(
                    context,
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (!provider.hasInternet)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF2A2A2A)
                                    : const Color(0xFFFFF3CD),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isDark
                                      ? Colors.white12
                                      : const Color(0xFFFFEEBA),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.wifi_off_rounded,
                                    size: 18,
                                    color: isDark
                                        ? Colors.white70
                                        : const Color(0xFF856404),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'You are offline. Changes will be saved locally and auto-synced when you reconnect.',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: isDark
                                            ? Colors.white70
                                            : const Color(0xFF856404),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        Container(
                          padding: const EdgeInsets.all(20),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildProfileImageSection(
                                  context,
                                  isDark,
                                  isEditingDisabled,
                                  provider.userAvatar,
                                  provider.userData?['name']?.toString(),
                                ),
                                const SizedBox(height: 32),
                                const Text(
                                  'Personal Information',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                _buildCustomTextField(
                                  context,
                                  'Full Name',
                                  userData['name']?.toString(),
                                  HugeIcons.strokeRoundedUserAccount,
                                  disabled: isEditingDisabled,
                                  controller: _nameController,
                                ),
                                const SizedBox(height: 16),
                                _buildCustomTextField(
                                  context,
                                  'Email',
                                  (userData['email'] ?? userData['email'])
                                      ?.toString(),
                                  HugeIcons.strokeRoundedMail01,
                                  disabled: isEditingDisabled,
                                  controller: _emailController,
                                  keyboardType: TextInputType.emailAddress,
                                  showNonEditableMessage: false,
                                ),
                                const SizedBox(height: 16),
                                _buildCustomTextField(
                                  context,
                                  'Phone',
                                  userData['phone']?.toString(),
                                  HugeIcons.strokeRoundedCall02,
                                  disabled: isEditingDisabled,
                                  controller: _phoneController,
                                  keyboardType: TextInputType.phone,
                                ),

                                /// Odoo 19 dropped `mobile` from res.partner (17
                                /// and 18 still have it). Showing an editable
                                /// Mobile box on a server that has no such field
                                /// just loses whatever the user types — it can't
                                /// be written, so it reverts on the next
                                /// refresh. Hide it instead, which is what Odoo
                                /// 19's own form does.
                                if (!provider.serverHasNoMobileField) ...[
                                  const SizedBox(height: 16),
                                  _buildCustomTextField(
                                    context,
                                    'Mobile',
                                    userData['mobile']?.toString(),
                                    HugeIcons.strokeRoundedSmartPhone01,
                                    disabled: isEditingDisabled,
                                    controller: _mobileController,
                                    keyboardType: TextInputType.phone,
                                  ),
                                ],
                                const SizedBox(height: 16),
                                _buildCustomTextField(
                                  context,
                                  'Website',
                                  userData['website']?.toString(),
                                  HugeIcons.strokeRoundedWebDesign02,
                                  disabled: isEditingDisabled,
                                  controller: _websiteController,
                                  keyboardType: TextInputType.url,
                                ),
                                const SizedBox(height: 16),
                                _buildCustomTextField(
                                  context,
                                  'Job Title',
                                  userData['function']?.toString(),
                                  HugeIcons.strokeRoundedWorkHistory,
                                  disabled: isEditingDisabled,
                                  controller: _functionController,
                                ),

                                /// Odoo 17 hides this field entirely rather than
                                /// showing it read-only.
                                if (!provider.isOdoo17) ...[
                                  const SizedBox(height: 16),
                                  _buildCustomTextField(
                                    context,
                                    'Company',
                                    userData['company_id'] is List &&
                                            userData['company_id'].length > 1
                                        ? (userData['company_id'][1]
                                                  ?.toString() ??
                                              '')
                                        : '',
                                    HugeIcons.strokeRoundedBuilding05,
                                    disabled: isEditingDisabled,
                                    showNonEditableMessage: true,
                                  ),
                                ],
                                const SizedBox(height: 16),
                                _buildCustomTextField(
                                  context,
                                  'Related Company',
                                  _relatedCompanyNote ?? _relatedCompanyName,
                                  HugeIcons.strokeRoundedBuilding01,
                                  disabled: isEditingDisabled,
                                  onEdit: _isEditMode && !isEditingDisabled
                                      ? _showRelatedCompanyPicker
                                      : null,
                                  showNonEditableMessage: false,
                                ),
                                const SizedBox(height: 20),
                                _buildCustomTextField(
                                  context,
                                  'Address',
                                  provider.canEditAddress
                                      ? provider.formatAddress(userData)
                                      : 'Could not be loaded',
                                  HugeIcons.strokeRoundedLocation05,
                                  onEdit: _isEditMode && !isEditingDisabled
                                      ? _showEditAddressDialog
                                      : null,
                                  disabled: isEditingDisabled,
                                ),
                                const SizedBox(height: 32),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
