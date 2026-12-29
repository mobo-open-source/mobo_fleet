import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/exceptions/app_exceptions.dart';
import '../../../core/security/app_lock.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/odoo_error_text.dart';
import '../../../models/model_attachment.dart';
import '../../services/attachment_service.dart';
import '../dialogs/common_dialog.dart';
import '../images/full_image_screen.dart';
import '../snackbars/custom_snackbar.dart';
import '../empty_state.dart';

/// Files picked while the record doesn't exist yet (a create form). Held in
/// memory by the owning screen and handed to [uploadAll] once the record has
/// an id, so a new record can carry attachments from the moment it's created
/// instead of only after a second trip into its edit screen.
class PendingAttachments extends ChangeNotifier {
  int _nextId = -1;
  final List<AttachmentItem> items = [];
  final Map<int, Uint8List> _bytes = {};

  Uint8List? bytesOf(int id) => _bytes[id];

  void add(String name, Uint8List bytes, String mimetype) {
    final id = _nextId--;
    items.add(
      AttachmentItem(
        id: id,
        name: name,
        mimetype: mimetype,
        fileSize: bytes.length,
        createDate: '',
      ),
    );
    _bytes[id] = bytes;
    notifyListeners();
  }

  void remove(int id) {
    items.removeWhere((a) => a.id == id);
    _bytes.remove(id);
    notifyListeners();
  }

  void clear() {
    items.clear();
    _bytes.clear();
    notifyListeners();
  }

  /// Uploads everything held to [resModel]/[resId]. Returns how many failed
  /// (the record itself is already saved by then, so it isn't fatal).
  Future<int> uploadAll({required String resModel, required int resId}) async {
    var failed = 0;
    final all = List.of(items);
    for (final (index, item) in all.indexed) {
      try {
        await AttachmentService.uploadAttachment(
          resModel: resModel,
          resId: resId,
          filename: item.name,
          base64Data: base64Encode(_bytes[item.id]!),
          mimetype: item.mimetype,
        );
      } on AccountChangedException {
        // The next account must not get the rest of these files.
        return failed + all.length - index;
      } catch (_) {
        failed++;
      }
    }
    return failed;
  }
}

/// Drop-in "Attachments" card for any Odoo record — snap a photo (or pick
/// one from the gallery) and attach it straight from the phone, which the
/// Odoo desktop chatter can't do nearly as directly. Self-contained: given
/// just [resModel]/[resId] it fetches, uploads, previews and deletes its
/// own `ir.attachment` records, so it drops onto any detail screen without
/// that screen's own provider needing to know attachments exist.
class AttachmentsSection extends StatefulWidget {
  final String resModel;

  /// Null on a create form — pass [pending] instead and the files are held
  /// locally until the owner uploads them with [PendingAttachments.uploadAll].
  final int? resId;
  final PendingAttachments? pending;
  final bool isDarkTheme;

  /// Set when this section is placed inside a tab/card that already
  /// supplies its own background, border and shadow (e.g. a details page's
  /// tabbed content card) — skips this widget's own matching chrome so it
  /// doesn't render as a card nested inside another card, and matches the
  /// plain content styling its sibling tabs use.
  final bool embedded;

  /// View-only: no add button, no delete buttons. Used on detail screens,
  /// where files are managed from the record's edit screen instead.
  final bool readOnly;

  /// Lottie shown instead of the grey panel when there is nothing attached
  /// (view-only mode).
  final String? emptyAsset;

  const AttachmentsSection({
    super.key,
    required this.resModel,
    this.resId,
    this.pending,
    required this.isDarkTheme,
    this.embedded = false,
    this.readOnly = false,
    this.emptyAsset,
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

  bool get _isPending => widget.resId == null;

  @override
  void initState() {
    super.initState();
    if (_isPending) {
      _attachments = widget.pending?.items ?? [];
      widget.pending?.addListener(_onPendingChanged);
      return;
    }
    _fetch();
  }

  void _onPendingChanged() {
    if (mounted) setState(() => _attachments = widget.pending?.items ?? []);
  }

  @override
  void dispose() {
    widget.pending?.removeListener(_onPendingChanged);
    for (final waiting in _waitingPreviews) {
      waiting.complete();
    }
    for (final thumbnail in _thumbnails) {
      thumbnail.dispose();
    }
    super.dispose();
  }

  Future<void> _fetch() async {
    if (_isPending) return;
    setState(() {
      _isLoading = true;
      _loadError = false;
    });
    try {
      final result = await AttachmentService.fetchAttachments(
        resModel: widget.resModel,
        resId: widget.resId!,
      );
      if (!mounted) return;
      setState(() => _attachments = result);
    } on AccountChangedException {
      return;
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickAndUpload(ImageSource source) async {
    try {
      final picked = await AppLock.errand(
        () => _picker.pickImage(source: source, imageQuality: 80),
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      if (_isPending) {
        final ext = picked.name.contains('.')
            ? picked.name.split('.').last.toLowerCase()
            : 'jpg';
        widget.pending?.add(
          picked.name,
          bytes,
          ext == 'png' ? 'image/png' : 'image/jpeg',
        );
        return;
      }

      setState(() => _isUploading = true);

      final base64Data = base64Encode(bytes);
      final extension = picked.name.contains('.')
          ? picked.name.split('.').last.toLowerCase()
          : 'jpg';
      final mimetype = extension == 'png' ? 'image/png' : 'image/jpeg';

      await AttachmentService.uploadAttachment(
        resModel: widget.resModel,
        resId: widget.resId!,
        filename: picked.name,
        base64Data: base64Data,
        mimetype: mimetype,
      );

      await _fetch();
      if (!mounted) return;
      CustomSnackbar.showSuccess(context, "Attachment added");
    } on AccountChangedException {
      return;
    } catch (e) {
      if (!mounted) return;
      CustomSnackbar.showFailure(
        context,
        title: "Failed to add attachment",
        message: OdooErrorText.message(e),
      );
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _delete(AttachmentItem item) async {
    if (item.id < 0) {
      widget.pending?.remove(item.id);
      return;
    }
    final confirmed = await CommonDialog.confirm(
      context,
      title: 'Delete Attachment',
      message:
          'Are you sure you want to delete "${item.name}"? '
          'It is deleted from Odoo too.',
      confirmText: 'Delete',
      cancelText: 'Cancel',
      destructive: true,
      icon: HugeIcons.strokeRoundedDelete02,
    );
    if (confirmed != true || !mounted) return;

    setState(() => _deletingIds.add(item.id));
    try {
      final success = await AttachmentService.deleteAttachment(item.id);
      if (!mounted) return;
      if (success) {
        setState(() => _attachments?.removeWhere((a) => a.id == item.id));
      } else {
        CustomSnackbar.showError(context, "Failed to delete attachment");
      }
    } on AccountChangedException {
      return;
    } catch (e) {
      if (mounted) {
        CustomSnackbar.showFailure(
          context,
          title: "Failed to delete attachment",
          message: OdooErrorText.message(e),
        );
      }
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
      final Uint8List bytes;
      if (item.id < 0) {
        final local = widget.pending?.bytesOf(item.id);
        if (local == null) return;
        bytes = local;
      } else {
        final base64Data = await AttachmentService.fetchAttachmentData(item.id);
        if (!mounted) return;
        if (base64Data == null) {
          CustomSnackbar.showError(context, "This file is empty in Odoo");
          return;
        }
        bytes = base64Decode(base64Data);
      }
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              FullImageScreen(imageBytes: bytes, imageName: item.name),
        ),
      );
    } on AccountChangedException {
      return;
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
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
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

              /// Pale-primary "+ Add" pill (tag-chip tint, radius 12).
              /// In the empty state the add action moves into the body as a
              /// full-width button instead (see [_buildBody]).
              ///
              /// Hidden (but keeping its 40px of height, so the header doesn't
              /// jump) while the first load is still showing the skeleton:
              /// there is nothing to attach to until the list is known.
              if (_showEmptyState ||
                  widget.readOnly ||
                  (_isLoading && _attachments == null))
                const SizedBox(height: 36)
              else
                SizedBox(
                  height: 36,
                  child: OutlinedButton(
                    onPressed: _isUploading ? null : _showAddSheet,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.primaryColor,
                      side: const BorderSide(
                        color: AppTheme.primaryColor,
                        width: 1.5,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                    ),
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
                              Icon(Icons.add, size: 16),
                              SizedBox(width: 4),
                              Text(
                                "Add",
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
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
          thickness: 1,
          color: isDark ? Colors.grey[700] : AppTheme.divider,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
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
      return _shimmerEmptyPanel(isDark);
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

    if (attachments.isEmpty && !_isUploading && widget.emptyAsset != null) {
      return EmptyState(
        title: 'No attachments yet',
        subtitle: 'Use Edit to attach files to this vehicle',
        lottieAsset: widget.emptyAsset,
        illustrationSize: 140,
        padding: EdgeInsets.zero,
      );
    }

    if (attachments.isEmpty && !_isUploading) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!widget.readOnly) ...[
            _emptyAddButton(isDark),
            const SizedBox(height: 12),
          ],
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
      clipBehavior: Clip.none,
      itemCount: tileCount,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.76,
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
            widget.readOnly
                ? 'Use Edit to attach files'
                : 'Tap "Add" to attach a file',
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

  /// Loading skeleton shaped like the empty-state panel (icon circle, title
  /// bar, subtitle bar inside the soft grey well), so the layout doesn't jump
  /// when the load resolves to "no attachments".
  Widget _shimmerEmptyPanel(bool isDark) {
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
      ),
    );
    return Shimmer.fromColors(
      baseColor: isDark ? Colors.grey[800]! : Colors.grey[300]!,
      highlightColor: isDark ? Colors.grey[700]! : Colors.grey[100]!,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 48, 16, 38),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(height: 26),
            bar(170, 16),
            const SizedBox(height: 10),
            bar(120, 12),
          ],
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
        decoration: BoxDecoration(
          color: isDark ? Colors.grey[850] : const Color(0xFFF7F7F8),
          borderRadius: radius,
        ),

        /// The outline is painted over the content (not under it), so the
        /// clipped image / text block can never eat into the rounded corners.
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
          ),
        ),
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
            if (!widget.readOnly)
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
                    child: const Center(
                      child: HugeIcon(
                        icon: HugeIcons.strokeRoundedDelete02,
                        size: 17,
                        color: StatusColors.red,
                      ),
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

    final local = item.id < 0 ? widget.pending?.bytesOf(item.id) : null;
    if (local != null) {
      return Image.memory(
        local,
        fit: BoxFit.cover,
        width: double.infinity,
        errorBuilder: (_, _, _) => fileIcon,
      );
    }

    /// Read through the same authenticated RPC session the tap-to-preview
    /// uses. The address-based `/web/image/<id>` thumbnail was dropped: when
    /// the stored session cookie isn't accepted Odoo answers 200 with its own
    /// grey placeholder image instead of an error, so the failure was
    /// undetectable and the tile showed that placeholder rather than the
    /// picture.
    return _rpcPreview(item, isDark, fileIcon);
  }

  /// How many previews are read at the same time: each is the whole photo.
  static const int _maxPreviewLoads = 2;

  /// Previews are kept this wide. The photos themselves would fill the memory
  /// on a record with many of them.
  static const int _thumbnailWidth = 400;

  int _previewLoads = 0;
  final List<Completer<void>> _waitingPreviews = [];
  final Map<int, Future<ui.Image?>> _previews = {};
  final List<ui.Image> _thumbnails = [];

  Widget _rpcPreview(AttachmentItem item, bool isDark, Widget fallback) {
    return FutureBuilder<ui.Image?>(
      future: _previews.putIfAbsent(item.id, () => _loadPreview(item.id)),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return _previewShimmer(isDark);
        }
        final thumbnail = snap.data;
        if (thumbnail == null) return fallback;
        return RawImage(
          image: thumbnail,
          fit: BoxFit.cover,
          width: double.infinity,
        );
      },
    );
  }

  /// Reads one photo, when it is its turn, and keeps a small copy.
  Future<ui.Image?> _loadPreview(int id) async {
    if (_previewLoads >= _maxPreviewLoads) {
      final turn = Completer<void>();
      _waitingPreviews.add(turn);
      await turn.future;
    }
    if (!mounted) return null;

    _previewLoads++;
    ui.Image? thumbnail;
    try {
      final data = await AttachmentService.fetchAttachmentData(id);
      if (data != null && mounted) {
        final codec = await ui.instantiateImageCodec(
          base64Decode(data),
          targetWidth: _thumbnailWidth,
          allowUpscaling: false,
        );
        thumbnail = (await codec.getNextFrame()).image;
        codec.dispose();
      }
    } catch (_) {
      // The file icon is shown instead.
    }
    _previewLoads--;
    if (!mounted) {
      thumbnail?.dispose();
      return null;
    }
    if (_waitingPreviews.isNotEmpty) _waitingPreviews.removeAt(0).complete();

    if (thumbnail == null) {
      /// Not kept, so the next rebuild tries again.
      _previews.remove(id);
    } else {
      _thumbnails.add(thumbnail);
    }
    return thumbnail;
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
