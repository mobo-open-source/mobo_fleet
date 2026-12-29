import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/shared/services/attachment_service.dart';

import '../../helpers/fake_odoo.dart';

/// Files travel in the field the Odoo version decodes base64 from.
void main() {
  group('the field for a file', () {
    String? field(Set<String> fields, int version) =>
        AttachmentService.contentField(fields: fields, majorVersion: version);

    test('is datas as long as the server has it', () {
      for (final version in [16, 17, 18, 19]) {
        expect(field({'datas', 'raw'}, version), 'datas');
      }
      expect(field({'raw'}, 20), 'raw');
    });

    test('follows the version when the fields could not be read', () {
      expect(field({}, 16), 'datas');
      expect(field({}, 19), 'datas');
      expect(field({}, 20), 'raw');
      expect(field({}, 0), isNull);
    });
  });

  for (final (version, field) in [('16.0', 'datas'), ('20.0', 'raw')]) {
    test('Odoo $version gets and gives a file in $field', () async {
      final odoo = await FakeOdoo.start(version: version);
      addTearDown(odoo.stop);
      odoo
        ..on(
          'ir.attachment',
          'fields_get',
          (_) => {field: <String, dynamic>{}, 'raw': <String, dynamic>{}},
        )
        ..on('ir.attachment', 'create', (_) => 12)
        ..on(
          'ir.attachment',
          'read',
          (call) => [
            {'id': 12, for (final f in call.kwargs['fields']) f: 'QUJD'},
          ],
        );

      final id = await AttachmentService.uploadAttachment(
        resModel: 'fleet.vehicle',
        resId: 1,
        filename: 'a.jpg',
        base64Data: 'QUJD',
        mimetype: 'image/jpeg',
      );
      expect(id, 12);
      final values = odoo.callsTo('ir.attachment', 'create').single.args[0];
      expect(values[field], 'QUJD');
      expect(values.keys.where({'datas', 'raw'}.contains), [field]);
      expect(await AttachmentService.fetchAttachmentData(12), 'QUJD');
    });
  }
}
