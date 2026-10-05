import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:mobo_projects/models/model_attachment.dart';

/// Wraps `ir.attachment` so any record's file list can be shown/managed
/// from the app — until now the app never touched this model at all, so
/// attaching a registration doc/insurance PDF/invoice meant going to the
/// Odoo backend. Kept as a plain static-method class (not a
/// `ChangeNotifier`) so it has no page/provider affinity and any screen's
/// own `AttachmentsSection` can call it directly.
class AttachmentService {
  const AttachmentService._();

  static Future<List<AttachmentItem>> fetchAttachments({
    required String resModel,
    required int resId,
  }) async {
    final odooClient = await OdooSessionManager.callKwWithCompany;
    final List<dynamic> response = await odooClient({
      'model': 'ir.attachment',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': [
          ['res_model', '=', resModel],
          ['res_id', '=', resId],
        ],
        'fields': ['id', 'name', 'mimetype', 'file_size', 'create_date'],
        'order': 'create_date desc',
      },
    });

    return response
        .map((e) => AttachmentItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Uploads one file as a new attachment on [resModel]/[resId]. [base64Data]
  /// is the raw file content already base64-encoded — the same shape the
  /// app already sends for a profile-photo `image_1920` write.
  ///
  /// Written to `raw`, not `datas`: Odoo 20 dropped the `datas` field from
  /// `ir.attachment` entirely (kept on 17-19 only as a compatibility shim
  /// over `raw`). Writing `datas` there isn't an error — `create()` just
  /// silently discards it — so this used to "succeed" while creating an
  /// attachment with no actual file content. `raw` is the one name that has
  /// always worked, on every version this app supports.
  static Future<int> uploadAttachment({
    required String resModel,
    required int resId,
    required String filename,
    required String base64Data,
    required String mimetype,
  }) async {
    final odooClient = await OdooSessionManager.callKwWithCompany;
    final int newId = await odooClient({
      'model': 'ir.attachment',
      'method': 'create',
      'args': [
        {
          'name': filename,
          'raw': base64Data,
          'res_model': resModel,
          'res_id': resId,
          'mimetype': mimetype,
        },
      ],
      'kwargs': {},
    });
    return newId;
  }

  /// Fetches one attachment's raw base64 content — deliberately not part of
  /// [fetchAttachments]'s own fields, since the file content can be several
  /// MB and the list view only needs it on demand (tapping to preview an
  /// image). Reads `raw`, not `datas` — see [uploadAttachment].
  static Future<String?> fetchAttachmentData(int attachmentId) async {
    final odooClient = await OdooSessionManager.callKwWithCompany;
    final List<dynamic> response = await odooClient({
      'model': 'ir.attachment',
      'method': 'read',
      'args': [
        [attachmentId],
      ],
      'kwargs': {
        'fields': ['raw'],
      },
    });
    if (response.isEmpty) return null;
    final data = response.first['raw'];
    return data is String ? data : null;
  }

  static Future<bool> deleteAttachment(int attachmentId) async {
    final odooClient = await OdooSessionManager.callKwWithCompany;
    final bool result = await odooClient({
      'model': 'ir.attachment',
      'method': 'unlink',
      'args': [
        [attachmentId],
      ],
      'kwargs': {},
    });
    return result;
  }

  /// "2.3 MB" / "480 KB" / "12 B" — no reusable byte-size formatter existed
  /// anywhere in the app before this feature.
  static String formatFileSize(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB'];
    var size = bytes.toDouble();
    var unitIndex = 0;
    while (size >= 1024 && unitIndex < units.length - 1) {
      size /= 1024;
      unitIndex++;
    }
    final precision = unitIndex == 0 ? 0 : 1;
    return '${size.toStringAsFixed(precision)} ${units[unitIndex]}';
  }
}
