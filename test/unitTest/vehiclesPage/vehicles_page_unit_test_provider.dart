import 'package:mobo_projects/features/vehicles/vehicles_provider.dart';

class TestVehiclesProvider extends VehiclesProvider {
  List<dynamic>? lastDomain;
  bool fetchedCalled = false;

  @override
  Future<void> fetchVehicles({
    List<dynamic> domain = const [],
    bool resetPage = false,
    bool fetchCount = false,
  }) async {
    lastDomain = domain;
    fetchedCalled = true;
    notifyListeners();
  }
}
