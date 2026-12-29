import 'package:flutter/foundation.dart';
import 'package:mobo_projects/core/services/odoo_field_support.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:mobo_projects/models/model_attachment.dart';

/// Wraps `ir.attachment` so any record's file list can be shown and managed
/// from the app. Kept as a plain static-method class (not a
/// `ChangeNotifier`) so it has no page/provider affinity and any screen's
/// own `AttachmentsSection` can call it directly.
class AttachmentService {
  const AttachmentService._();

  static const String _model = 'ir.attachment';

  /// The field that carries a file as base64, given the [fields] the server's
  /// `ir.attachment` has.
  ///
  /// `datas` as long as it exists, which is up to Odoo 19: `raw` takes bytes
  /// there, which JSON can't carry, so base64 sent to it is stored as text
  /// and the file is broken. Odoo 20 dropped `datas` and reads base64 from
  /// `raw`. When the server couldn't be asked ([fields] empty), its
  /// [majorVersion] decides, and null means neither is known.
  @visibleForTesting
  static String? contentField({
    required Set<String> fields,
    required int majorVersion,
  }) {
    if (fields.contains('datas')) return 'datas';
    if (fields.contains('raw')) return 'raw';
    if (majorVersion == 0) return null;
    return majorVersion >= 20 ? 'raw' : 'datas';
  }

  static Future<String> _contentField() async {
    final field = contentField(
      fields: await OdooFieldSupport.fieldsOf(_model),
      majorVersion: await OdooSessionManager.getServerMajorVersion(),
    );
    if (field == null) {
      throw Exception('Could not read how this server stores files');
    }
    return field;
  }

  static Future<List<AttachmentItem>> fetchAttachments({
    required String resModel,
    required int resId,
  }) async {
    final List<dynamic> response = await OdooSessionManager.callKwWithCompany({
      'model': _model,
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
  /// is the file content already base64-encoded.
  static Future<int> uploadAttachment({
    required String resModel,
    required int resId,
    required String filename,
    required String base64Data,
    required String mimetype,
  }) async {
    final int newId = await OdooSessionManager.callKwWithCompany({
      'model': _model,
      'method': 'create',
      'args': [
        {
          'name': filename,
          await _contentField(): base64Data,
          'res_model': resModel,
          'res_id': resId,
          'mimetype': mimetype,
        },
      ],
      'kwargs': {},
    });
    return newId;
  }

  /// One attachment's content as base64, or null when it has none. Not part
  /// of [fetchAttachments]: it can be several MB.
  static Future<String?> fetchAttachmentData(int attachmentId) async {
    final field = await _contentField();
    final List<dynamic> response = await OdooSessionManager.callKwWithCompany({
      'model': _model,
      'method': 'read',
      'args': [
        [attachmentId],
      ],
      'kwargs': {
        'fields': [field],
      },
    });
    if (response.isEmpty) return null;
    final data = response.first[field];
    return data is String ? data : null;
  }

  static Future<bool> deleteAttachment(int attachmentId) async {
    final bool result = await OdooSessionManager.callKwWithCompany({
      'model': _model,
      'method': 'unlink',
      'args': [
        [attachmentId],
      ],
      'kwargs': {},
    });
    return result;
  }

  /// "2.3 MB" / "480 KB" / "12 B".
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
