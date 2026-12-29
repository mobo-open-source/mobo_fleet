import 'package:mobo_projects/models/model_service_type_list.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';

/// Looks up service types (`fleet.service.type`) for the log forms' pickers.
class FetchFleetServicesTypes {
  static Future<ModelServiceTypeList> fetchServiceTypes({
    String? query,
    String? category,
    int offset = 0,
  }) async {
    final List<dynamic> response = await OdooSessionManager.callKwWithCompany({
      'model': 'fleet.service.type',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': [
          if (category != null && category.isNotEmpty)
            ['category', '=', category],

          if (query != null && query.trim().isNotEmpty)
            ['name', 'ilike', query],
        ],
        'fields': ['id', 'name', 'category'],
        'limit': 20,
        'offset': offset,
      },
    });

    return ModelServiceTypeList.fromJson(response);
  }
}
