import 'package:mobo_projects/models/model_driving_history_vehicles.dart';
import 'package:mobo_projects/models/model_fetch_fleet_manager.dart';
import 'package:mobo_projects/models/model_fetch_vehicle_category.dart';
import 'package:mobo_projects/models/model_fleet_vehicle_state.dart';
import 'package:mobo_projects/models/model_fleet_vehicle_tags.dart';
import 'package:mobo_projects/models/model_vehicles_list.dart';
import 'package:mobo_projects/core/services/fleet_capabilities.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';

/// Reads the records and options offered by the vehicle form's pickers.
class FetchFleetManager {
  static Future<ModelFetchFleetManager> fetchUsers({
    String query = '',
    int offset = 0,
  }) async {
    final odooClient = OdooSessionManager.callKwWithCompany;
    final term = query.trim();

    final Map<String, dynamic> response = await odooClient({
      'model': 'res.users',
      'method': 'web_search_read',
      'args': [
        [
          ['state', '=', 'active'],
          if (term.isNotEmpty) ['name', 'ilike', term],
        ],
        {'id': {}, 'name': {}, 'login': {}, 'state': {}},
        offset,
        50,
      ],

      'kwargs': {},
    });

    return ModelFetchFleetManager.fromJson(response);
  }

  static Future<ModelFetchVehicleCategory> fetchVehicleCategories({
    String query = '',
    int limit = 20,
    int offset = 0,
  }) async {
    final odooClient = OdooSessionManager.callKwWithCompany;
    final term = query.trim();

    final List<dynamic> response = await odooClient({
      'model': 'fleet.vehicle.model.category',
      'method': 'search_read',
      'args': [
        if (term.isNotEmpty)
          [
            ['name', 'ilike', term],
          ],
      ],
      'kwargs': {
        'limit': limit,
        'offset': offset,
        'fields': ['id', 'sequence', 'name'],
      },
    });

    return ModelFetchVehicleCategory.fromJson({
      'length': response.length,
      'records': response,
    });
  }

  /// The fleet Kanban's stage list (New Request, Registered, To Renew, …) —
  /// same `fleet.vehicle.state` model Odoo's desktop Kanban drags cards
  /// between, ordered the same way (by `sequence`).
  static Future<ModelFleetVehicleState> fetchVehicleStates() async {
    final odooClient = OdooSessionManager.callKwWithCompany;

    final List<dynamic> response = await odooClient({
      'model': 'fleet.vehicle.state',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'fields': ['id', 'sequence', 'name'],
        'order': 'sequence asc',
      },
    });

    return ModelFleetVehicleState.fromJson({
      'length': response.length,
      'records': response,
    });
  }

  static Future<List<List<dynamic>>> fetchFuelTypesRaw() async {
    final odooClient = OdooSessionManager.callKwWithCompany;

    final response = await odooClient({
      'model': 'fleet.vehicle',
      'method': 'fields_get',
      'args': [],
      'kwargs': {
        'attributes': ['selection'],
      },
    });

    return List<List<dynamic>>.from(response['fuel_type']['selection']);
  }

  static Future<List<List<dynamic>>> fetchTransmissionTypeRaw() async {
    final odooClient = OdooSessionManager.callKwWithCompany;

    final response = await odooClient({
      'model': 'fleet.vehicle',
      'method': 'fields_get',
      'args': [],
      'kwargs': {
        'attributes': ['selection'],
      },
    });

    return List<List<dynamic>>.from(response['transmission']['selection']);
  }

  /// Server-side tag search: [query] is matched with `ilike` by Odoo.
  static Future<ModelFleetVehicleTags> fetchTags({
    String query = '',
    int limit = 20,
    int offset = 0,
  }) async {
    final odooClient = OdooSessionManager.callKwWithCompany;
    final term = query.trim();

    final List<dynamic> response = await odooClient({
      'model': 'fleet.vehicle.tag',
      'method': 'search_read',
      'args': [
        if (term.isNotEmpty)
          [
            ['name', 'ilike', term],
          ],
      ],
      'kwargs': {
        'fields': ['id', 'name', 'color'],
        'limit': limit,
        'offset': offset,
        'order': 'name asc',
      },
    });

    return ModelFleetVehicleTags.fromJson(response);
  }

  /// Vehicle models (brand/model) for the vehicle form's Model picker.
  static Future<List<VehicleModelItem>> fetchVehicleModels({
    String? query,
    int limit = 20,
    int offset = 0,
  }) async {
    final odooClient = OdooSessionManager.callKwWithCompany;
    final tokens = (query ?? '')
        .split(RegExp(r'[/\s]+'))
        .where((t) => t.isNotEmpty)
        .toList();
    final domain = <dynamic>[];
    for (final t in tokens) {
      domain.addAll([
        '|',
        ['name', 'ilike', t],
        ['brand_id.name', 'ilike', t],
      ]);
    }

    final List<dynamic> response = await odooClient({
      'model': 'fleet.vehicle.model',
      'method': 'search_read',
      'args': [domain],
      'kwargs': {
        'limit': limit,
        'offset': offset,
        'order': 'name',
        'fields': ['id', 'name', 'display_name', 'brand_id', 'vehicle_type'],
      },
    });

    return response
        .map((e) => VehicleModelItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  static Future<ModelVehicleList> fetchVehicles({
    String? query,
    int limit = 20,
    int offset = 0,
    int? vehicleId,
  }) async {
    final odooClient = OdooSessionManager.callKwWithCompany;
    final bool hasHrFleet = await FleetCapabilities.hasHrFleet();

    /// Each word/segment must match the plate, model or brand. The picker
    /// displays "Brand/Model" (e.g. "Nissan/Micra"), so a half-edited value
    /// like "Nissan/Mic" has to match as two parts — matching it as one
    /// literal string against `model_id` found nothing.
    final tokens = (query ?? '')
        .split(RegExp(r'[/\s]+'))
        .where((t) => t.isNotEmpty)
        .toList();
    final domain = <dynamic>[];
    if (vehicleId != null) domain.add(['id', '=', vehicleId]);
    for (final t in tokens) {
      domain.addAll([
        '|',
        '|',
        ['license_plate', 'ilike', t],
        ['model_id.name', 'ilike', t],
        ['model_id.brand_id.name', 'ilike', t],
      ]);
    }

    final List<dynamic> response = await odooClient({
      'model': 'fleet.vehicle',
      'method': 'search_read',
      'args': [domain],
      'kwargs': {
        'limit': limit,
        'offset': offset,
        'fields': [
          'id',
          'active',
          'license_plate',
          'model_id',
          'category_id',
          'manager_id',
          'driver_id',
          if (hasHrFleet) 'driver_employee_id',
          'vehicle_type',
          'future_driver_id',
          if (hasHrFleet) 'future_driver_employee_id',
          'log_drivers',
          'vin_sn',
          'co2',
          'acquisition_date',
          'tag_ids',
          'state_id',
          'contract_renewal_due_soon',
          'contract_renewal_overdue',
          'contract_state',
          'company_id',
        ],
      },
    });

    return ModelVehicleList.fromJson(response);
  }

  static Future<List<ModelDrivingHistoryVehicles>> fetchDrivingHistory({
    required int vehicleId,
  }) async {
    final odooClient = OdooSessionManager.callKwWithCompany;
    final bool hasHrFleet = await FleetCapabilities.hasHrFleet();
    final List<dynamic> response = await odooClient({
      'model': 'fleet.vehicle.assignation.log',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': [
          ['vehicle_id', '=', vehicleId],
        ],
        'fields': [
          'id',
          'vehicle_id',
          'driver_id',
          if (hasHrFleet) 'driver_employee_id',
          'date_start',
          'date_end',
          if (hasHrFleet) 'attachment_number',
        ],
        'order': 'date_start desc',
      },
    });

    return response
        .map(
          (e) => ModelDrivingHistoryVehicles.fromJson(
            Map<String, dynamic>.from(e),
          ),
        )
        .toList();
  }

  static Future<List<List<dynamic>>> fetchBikeFrameTypesRaw() async {
    final odooClient = OdooSessionManager.callKwWithCompany;

    final response = await odooClient({
      'model': 'fleet.vehicle',
      'method': 'fields_get',
      'args': [],
      'kwargs': {
        'attributes': ['selection'],
      },
    });

    if (response == null ||
        response['frame_type'] == null ||
        response['frame_type']['selection'] == null) {
      return [];
    }

    return List<List<dynamic>>.from(response['frame_type']['selection']);
  }
}

/// One choice of Odoo's bike frame type field.
class BikeFrameTypeItem {
  final String key;
  final String label;

  const BikeFrameTypeItem({required this.key, required this.label});

  factory BikeFrameTypeItem.fromRaw(List<dynamic> raw) {
    return BikeFrameTypeItem(key: raw[0].toString(), label: raw[1].toString());
  }
}
