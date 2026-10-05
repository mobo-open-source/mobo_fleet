import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/services/odoo_session_manager.dart';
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

  /// Set when this section is placed inside a tab/card that already
  /// supplies its own background, border and shadow (e.g. a details page's
  /// tabbed content card) — skips this widget's own matching chrome so it
  /// doesn't render as a card nested inside another card, and matches the
  /// plain content styling its sibling tabs use.
  final bool embedded;

  const AttachmentsSection({
    super.key,
    required this.resModel,
    required this.resId,
    required this.isDarkTheme,
    this.embedded = false,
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

  /// Server address + session cookie for `/web/image` thumbnails. Loaded
  /// once; image tiles show a shimmer until it's known.
  String? _serverUrl;
  Map<String, String>? _imageHeaders;

  @override
  void initState() {
    super.initState();
    _loadImageAuth();
    _fetch();
  }

  Future<void> _loadImageAuth() async {
    try {
      final session = await OdooSessionManager.getCurrentSession();
      if (session == null || !mounted) return;
      final url = session.serverUrl.replaceAll(RegExp(r'/+$'), '');
      setState(() {
        _serverUrl = url;
        _imageHeaders = {'Cookie': 'session_id=${session.odooSession.id}'};
      });
    } catch (_) {
      /// Thumbnails just fall back to the file icon.
    }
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

  /// Loaded successfully with nothing attached (and nothing mid-upload).
  bool get _showEmptyState =>
      _attachments != null &&
      _attachments!.isEmpty &&
      !_loadError &&
      !_isUploading;

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDarkTheme;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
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

              /// Pale-primary "+ Add" pill (§10 tag-chip tint, radius 12).
              /// In the empty state the add action moves into the body as a
              /// full-width button instead (see [_buildBody]).
              if (_showEmptyState)
                const SizedBox(height: 40)
              else
                InkWell(
                  onTap: _isUploading ? null : _showAddSheet,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppTheme.primaryColor.withValues(alpha: 0.18)
                          : AppTheme.primaryTint,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    alignment: Alignment.center,
                    child: _isUploading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppTheme.primaryColor,
                            ),
                          )
                        : const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.add,
                                size: 16,
                                color: AppTheme.primaryColor,
                              ),
                              SizedBox(width: 4),
                              Text(
                                "Add",
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                            ],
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
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          child: _buildBody(isDark),
        ),
      ],
    );

    if (widget.embedded) return content;

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface(isDark),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppTheme.cardBorder(isDark), width: 0.5),
        boxShadow: AppShadows.card,
      ),
      child: content,
    );
  }

  Widget _buildBody(bool isDark) {
    if (_isLoading && _attachments == null) {
      return _shimmerGrid(isDark, count: 4);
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

    /// Soft grey well holding either the empty state or the file rows.
    final panelDecoration = BoxDecoration(
      color: isDark ? Colors.grey[850] : const Color(0xFFF7F7F8),
      borderRadius: BorderRadius.circular(AppRadius.md),
      border: Border.all(color: isDark ? Colors.grey[700]! : Colors.grey[300]!),
    );

    if (attachments.isEmpty && !_isUploading) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _emptyAddButton(isDark),
          const SizedBox(height: 12),
          _emptyPanel(isDark, panelDecoration),
        ],
      );
    }

    /// A placeholder tile leads the grid while a file is uploading, so the
    /// new attachment visibly "arrives" instead of the list silently
    /// pausing.
    final tileCount = attachments.length + (_isUploading ? 1 : 0);
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: tileCount,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1,
      ),
      itemBuilder: (context, index) {
        if (_isUploading && index == 0) return _uploadingTile(isDark);
        final item = attachments[index - (_isUploading ? 1 : 0)];
        return _attachmentTile(item, isDark);
      },
    );
  }

  /// Full-width grey "+ Add" button sitting above the empty area.
  Widget _emptyAddButton(bool isDark) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton.icon(
        onPressed: _showAddSheet,
        icon: Icon(
          Icons.add,
          size: 20,
          color: isDark ? Colors.white : AppTheme.dark,
        ),
        label: Text(
          "Add",
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : AppTheme.dark,
          ),
        ),
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: isDark ? Colors.grey[700] : Colors.grey[200],
          foregroundColor: isDark ? Colors.white : AppTheme.dark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
        ),
      ),
    );
  }

  Widget _emptyPanel(bool isDark, BoxDecoration decoration) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 48, 16, 38),
      decoration: decoration,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark ? Colors.grey[700] : Colors.grey[200],
            ),
            child: Icon(
              Icons.attach_file_rounded,
              size: 24,
              color: isDark ? Colors.grey[400] : Colors.grey[500],
            ),
          ),
          const SizedBox(height: 26),
          Text(
            "No attachments added yet",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppTheme.valueColor(isDark),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Tap "Add" to attach a file',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.grey[500] : Colors.grey[400],
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _tileDecoration(bool isDark) => BoxDecoration(
    color: isDark ? Colors.grey[850] : const Color(0xFFF7F7F8),
    borderRadius: BorderRadius.circular(AppRadius.md),
    border: Border.all(color: isDark ? Colors.grey[700]! : Colors.grey[300]!),
  );

  Widget _shimmerGrid(bool isDark, {required int count}) {
    return Shimmer.fromColors(
      baseColor: isDark ? Colors.grey[800]! : Colors.grey[300]!,
      highlightColor: isDark ? Colors.grey[700]! : Colors.grey[100]!,
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: count,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1,
        ),
        itemBuilder: (_, __) => Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
        ),
      ),
    );
  }

  Widget _uploadingTile(bool isDark) {
    return Container(
      decoration: _tileDecoration(isDark),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: AppTheme.primaryColor,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            "Uploading...",
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppTheme.secondaryLabelColor(isDark),
            ),
          ),
        ],
      ),
    );
  }

  /// One grid cell: a thumbnail for images, a typed icon for other files,
  /// the name + size along the bottom and a delete button in the corner.
  Widget _attachmentTile(AttachmentItem item, bool isDark) {
    final isDeleting = _deletingIds.contains(item.id);
    final radius = BorderRadius.circular(AppRadius.md);

    return InkWell(
      onTap: isDeleting ? null : () => _openAttachment(item),
      borderRadius: radius,
      child: Container(
        decoration: _tileDecoration(isDark),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Column(
              children: [
                Expanded(child: _tilePreview(item, isDark)),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  color: AppTheme.surface(isDark),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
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
              ],
            ),
            Positioned(
              top: 6,
              right: 6,
              child: InkWell(
                onTap: isDeleting ? null : () => _delete(item),
                customBorder: const CircleBorder(),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppTheme.surface(isDark),
                    border: Border.all(
                      color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
                    ),
                  ),
                  child: const Icon(
                    Icons.delete_outline,
                    size: 17,
                    color: StatusColors.red,
                  ),
                ),
              ),
            ),
            if (isDeleting)
              Container(
                color: AppTheme.surface(isDark).withValues(alpha: 0.7),
                alignment: Alignment.center,
                child: const SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tilePreview(AttachmentItem item, bool isDark) {
    final fileIcon = _fileTypeIcon(item, isDark);
    if (!item.isImage) return fileIcon;

    final url = _serverUrl;
    final headers = _imageHeaders;
    if (url == null || headers == null) return _previewShimmer(isDark);

    return CachedNetworkImage(
      imageUrl: '$url/web/image/${item.id}?width=400&height=400',
      cacheKey: '${url}_attachment_${item.id}_${item.fileSize}',
      httpHeaders: headers,
      fit: BoxFit.cover,
      width: double.infinity,
      fadeInDuration: const Duration(milliseconds: 200),
      placeholder: (_, __) => _previewShimmer(isDark),
      errorWidget: (_, __, ___) => fileIcon,
    );
  }

  Widget _previewShimmer(bool isDark) {
    return Shimmer.fromColors(
      baseColor: isDark ? Colors.grey[800]! : Colors.grey[300]!,
      highlightColor: isDark ? Colors.grey[700]! : Colors.grey[100]!,
      child: Container(color: Colors.white),
    );
  }

  Widget _fileTypeIcon(AttachmentItem item, bool isDark) {
    final mime = item.mimetype;
    final IconData icon;
    final Color color;
    if (mime.startsWith('image/')) {
      icon = Icons.image_outlined;
      color = StatusColors.blue;
    } else if (mime == 'application/pdf') {
      icon = Icons.picture_as_pdf_outlined;
      color = StatusColors.red;
    } else if (mime.contains('sheet') || mime.contains('excel')) {
      icon = Icons.table_chart_outlined;
      color = StatusColors.green;
    } else {
      icon = Icons.description_outlined;
      color = StatusColors.blue;
    }
    return Center(
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: 0.12),
        ),
        child: Icon(icon, color: color, size: 26),
      ),
    );
  }
}
