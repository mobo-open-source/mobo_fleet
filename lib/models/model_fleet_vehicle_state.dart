/// The states a vehicle can be in.
class ModelFleetVehicleState {
  final int length;
  final List<VehicleStateItem> records;

  ModelFleetVehicleState({required this.length, required this.records});

  factory ModelFleetVehicleState.fromJson(Map<String, dynamic> json) {
    return ModelFleetVehicleState(
      length: json['length'] ?? 0,
      records: (json['records'] as List<dynamic>? ?? [])
          .map((e) => VehicleStateItem.fromJson(e))
          .toList(),
    );
  }
}

/// One vehicle state, such as registered or ordered.
class VehicleStateItem {
  final int id;
  final int sequence;
  final String name;

  VehicleStateItem({
    required this.id,
    required this.sequence,
    required this.name,
  });

  factory VehicleStateItem.fromJson(Map<String, dynamic> json) {
    return VehicleStateItem(
      id: json['id'] ?? 0,
      sequence: json['sequence'] ?? 0,
      name: json['name'] ?? '',
    );
  }
}
