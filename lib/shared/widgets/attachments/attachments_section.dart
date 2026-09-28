import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_theme.dart';
import '../../../models/model_attachment.dart';
import '../../services/attachment_service.dart';
import '../images/full_image_screen.dart';
import '../snackbars/custom_snackbar.dart';

/// Drop-in "Attachments" card for any Odoo record — snap a photo (or pick
/// one from the gallery) and attach it straight from the phone, which the
/// Odoo desktop chatter can't do nearly as directly. Self-contained: given
/// just [resModel]/[resId] it fetches, uploads, previews and deletes its
/// own `ir.attachment` records, so it drops onto any detail screen without
/// that screen's own provider needing to know attachments exist.
class AttachmentsSection extends StatefulWidget {
  final String resModel;
  final int resId;
  final bool isDarkTheme;

  const AttachmentsSection({
    super.key,
    required this.resModel,
    required this.resId,
    required this.isDarkTheme,
  });

  @override
  State<AttachmentsSection> createState() => _AttachmentsSectionState();
}

class _AttachmentsSectionState extends State<AttachmentsSection> {
  final ImagePicker _picker = ImagePicker();

  List<AttachmentItem>? _attachments;
  bool _isLoading = false;
  bool _isUploading = false;
  bool _loadError = false;

  /// Attachment ids currently being deleted, so only that row shows a
  /// spinner rather than blocking the whole section.
  final Set<int> _deletingIds = {};

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    setState(() {
      _isLoading = true;
      _loadError = false;
    });
    try {
      final result = await AttachmentService.fetchAttachments(
        resModel: widget.resModel,
        resId: widget.resId,
      );
      if (!mounted) return;
      setState(() => _attachments = result);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickAndUpload(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(source: source, imageQuality: 80);
      if (picked == null) return;

      setState(() => _isUploading = true);

      final bytes = await picked.readAsBytes();
      final base64Data = base64Encode(bytes);
      final extension = picked.name.contains('.')
          ? picked.name.split('.').last.toLowerCase()
          : 'jpg';
      final mimetype = extension == 'png' ? 'image/png' : 'image/jpeg';

      await AttachmentService.uploadAttachment(
        resModel: widget.resModel,
        resId: widget.resId,
        filename: picked.name,
        base64Data: base64Data,
        mimetype: mimetype,
      );

      await _fetch();
      if (!mounted) return;
      CustomSnackbar.showSuccess(context, "Attachment added");
    } catch (e) {
      if (!mounted) return;
      CustomSnackbar.showError(context, "Failed to add attachment");
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _delete(AttachmentItem item) async {
    setState(() => _deletingIds.add(item.id));
    try {
      final success = await AttachmentService.deleteAttachment(item.id);
      if (!mounted) return;
      if (success) {
        setState(() => _attachments?.removeWhere((a) => a.id == item.id));
      } else {
        CustomSnackbar.showError(context, "Failed to delete attachment");
      }
    } catch (e) {
      if (mounted)
        CustomSnackbar.showError(context, "Failed to delete attachment");
    } finally {
      if (mounted) setState(() => _deletingIds.remove(item.id));
    }
  }

  Future<void> _openAttachment(AttachmentItem item) async {
    if (!item.isImage) {
      CustomSnackbar.showError(
        context,
        "Preview isn't supported for this file type yet",
      );
      return;
    }
    try {
      final base64Data = await AttachmentService.fetchAttachmentData(item.id);
      if (base64Data == null || !mounted) return;
      final bytes = base64Decode(base64Data);
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              FullImageScreen(imageBytes: bytes, imageName: item.name),
        ),
      );
    } catch (e) {
      if (mounted) {
        CustomSnackbar.showError(context, "Couldn't load this attachment");
      }
    }
  }

  void _showAddSheet() {
    final isDark = widget.isDarkTheme;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Material(
          color: AppTheme.surface(isDark),
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.lg),
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 12, bottom: 8),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.grey[700] : Colors.grey[300],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                _addSheetOption(
                  icon: HugeIcons.strokeRoundedCamera02,
                  label: "Take Photo",
                  isDark: isDark,
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _pickAndUpload(ImageSource.camera);
                  },
                ),
                Divider(
                  height: 1,
                  color: isDark ? Colors.grey[700] : Colors.grey[200],
                ),
                _addSheetOption(
                  icon: HugeIcons.strokeRoundedImageCrop,
                  label: "Choose from Gallery",
                  isDark: isDark,
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _pickAndUpload(ImageSource.gallery);
                  },
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _addSheetOption({
    required List<List<dynamic>> icon,
    required String label,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            HugeIcon(icon: icon, color: AppTheme.valueColor(isDark)),
            const SizedBox(width: 16),
            Text(label, style: TextStyle(color: AppTheme.valueColor(isDark))),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDarkTheme;

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface(isDark),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppTheme.cardBorder(isDark), width: 0.5),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "Attachments",
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.valueColor(isDark),
                  ),
                ),
                InkWell(
                  onTap: _isUploading ? null : _showAddSheet,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: _isUploading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(
                            Icons.add_circle_outline,
                            color: AppTheme.primaryColor,
                          ),
                  ),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            color: isDark ? Colors.grey[700] : Colors.grey.shade200,
          ),
          Padding(padding: const EdgeInsets.all(16), child: _buildBody(isDark)),
        ],
      ),
    );
  }

  Widget _buildBody(bool isDark) {
    if (_isLoading && _attachments == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    if (_loadError) {
      return Row(
        children: [
          Expanded(
            child: Text(
              "Couldn't load attachments.",
              style: TextStyle(color: AppTheme.secondaryLabelColor(isDark)),
            ),
          ),
          TextButton(onPressed: _fetch, child: const Text("Retry")),
        ],
      );
    }

    final attachments = _attachments ?? [];
    if (attachments.isEmpty) {
      return Text(
        "No attachments yet",
        style: TextStyle(
          fontSize: 13,
          color: AppTheme.secondaryLabelColor(isDark),
        ),
      );
    }

    return Column(
      children: attachments
          .map((item) => _attachmentRow(item, isDark))
          .toList(),
    );
  }

  Widget _attachmentRow(AttachmentItem item, bool isDark) {
    final isDeleting = _deletingIds.contains(item.id);

    return InkWell(
      onTap: () => _openAttachment(item),
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: StatusColors.blue.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                item.isImage
                    ? Icons.image_outlined
                    : Icons.description_outlined,
                color: StatusColors.blue,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.valueColor(isDark),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    AttachmentService.formatFileSize(item.fileSize),
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.secondaryLabelColor(isDark),
                    ),
                  ),
                ],
              ),
            ),
            if (isDeleting)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              InkWell(
                onTap: () => _delete(item),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                child: const Padding(
                  padding: EdgeInsets.all(6),
                  child: Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: StatusColors.red,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
