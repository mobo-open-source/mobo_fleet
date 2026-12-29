/// The odometer readings shown on the activity page.
class ModelActivityOdometerLog {
  final List<OdometerLogItem> records;

  const ModelActivityOdometerLog({required this.records});

  factory ModelActivityOdometerLog.fromJson(List<dynamic> json) {
    return ModelActivityOdometerLog(
      records: json
          .map((e) => OdometerLogItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// One odometer reading (`fleet.vehicle.odometer`).
class OdometerLogItem {
  final int id;

  /// Odoo's computed record name ("vehicle / date").
  final String name;
  final String date;
  final ListConvert vehicle;
  final ListConvert driver;
  final ListConvert driverEmployee;
  final double value;
  final String unit;

  const OdometerLogItem({
    required this.id,
    this.name = "-",
    required this.date,
    required this.vehicle,
    required this.driver,
    required this.driverEmployee,
    required this.value,
    required this.unit,
  });

  factory OdometerLogItem.fromJson(Map<String, dynamic> json) {
    return OdometerLogItem(
      id: json['id'] is int ? json['id'] : 0,
      name: json['name'] is String ? json['name'] : "-",
      date: json['date']?.toString() ?? "-",
      vehicle: ListConvert.fromJson(json['vehicle_id']),
      driver: ListConvert.fromJson(json['driver_id']),
      driverEmployee: ListConvert.fromJson(json['driver_employee_id']),
      value: (json['value'] as num?)?.toDouble() ?? 0.0,
      unit: json['unit']?.toString() ?? "-",
    );
  }
}

/// An Odoo many2one value: the linked record's id and name.
class ListConvert {
  final int? id;
  final String name;

  const ListConvert({this.id, required this.name});

  factory ListConvert.fromJson(dynamic json) {
    if (json == null || json == false) {
      return const ListConvert(id: null, name: "-");
    }

    if (json is List && json.isNotEmpty) {
      return ListConvert(
        id: json[0] is int ? json[0] : null,
        name: json.length > 1 && json[1] != null ? json[1].toString() : "-",
      );
    }

    return const ListConvert(id: null, name: "-");
  }
}
