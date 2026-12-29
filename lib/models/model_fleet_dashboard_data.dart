/// All the figures of the dashboard.
class ModelFleetDashboardData {
  ModelFleetDashboardData({
    required this.quickStats,
    required this.costOverview,
    required this.upcoming,
    this.monthlyCostTrend = const [],
  });

  final QuickStats? quickStats;
  final CostOverview? costOverview;
  final Upcoming? upcoming;

  /// Total fleet cost, services and contracts, for each of the last 6 months,
  /// oldest first — backs the Cost Analysis trend chart.
  final List<MonthlyCostPoint> monthlyCostTrend;

  factory ModelFleetDashboardData.fromJson(Map<String, dynamic> json) {
    return ModelFleetDashboardData(
      quickStats: json["quickStats"] == null
          ? null
          : QuickStats.fromJson(json["quickStats"]),
      costOverview: json["costOverview"] == null
          ? null
          : CostOverview.fromJson(json["costOverview"]),
      upcoming: json["upcoming"] == null
          ? null
          : Upcoming.fromJson(json["upcoming"]),
    );
  }

  Map<String, dynamic> toJson() => {
    "quickStats": quickStats?.toJson(),
    "costOverview": costOverview?.toJson(),
    "upcoming": upcoming?.toJson(),
  };
}

/// What the fleet costs, in total and by kind.
class CostOverview {
  CostOverview({
    required this.monthlyFleetCost,
    required this.fuelCost,
    required this.serviceAndRepairCost,
    this.contractCost = 0,
    this.today = PeriodCost.zero,
    this.month = PeriodCost.zero,
    this.skipsCompanies = false,
  });

  /// Whether selected companies were left out of the costs because they use
  /// another currency than the active one.
  final bool skipsCompanies;

  /// Cost Overview figures for the Today / This month toggle. [fuelCost] and
  /// [serviceAndRepairCost] below stay all-time — they back Cost Analysis.
  final PeriodCost today;
  final PeriodCost month;

  final num monthlyFleetCost;
  final num fuelCost;
  final num serviceAndRepairCost;

  /// All-time contract cost, one-off and recurring — the third slice of the
  /// Cost Analysis category breakdown, alongside [fuelCost] and
  /// [serviceAndRepairCost].
  final num contractCost;

  factory CostOverview.fromJson(Map<String, dynamic> json) {
    return CostOverview(
      monthlyFleetCost: json["Monthly fleet cost"] ?? 0,
      fuelCost: json["Fuel cost"] ?? 0,
      serviceAndRepairCost: json["Service and repair cost"] ?? 0,
      contractCost: json["Contract cost"] ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    "Monthly fleet cost": monthlyFleetCost,
    "Fuel cost": fuelCost,
    "Service and repair cost": serviceAndRepairCost,
    "Contract cost": contractCost,
  };
}

/// Total, fuel, service-and-repair and contract cost for one date range.
/// [fleet] is the sum of the other three.
class PeriodCost {
  const PeriodCost({
    this.fleet = 0,
    this.fuel = 0,
    this.service = 0,
    this.contract = 0,
  });

  static const zero = PeriodCost();

  final num fleet;
  final num fuel;
  final num service;
  final num contract;
}

/// One point on the Cost Analysis trend chart: a calendar month and the
/// total fleet cost recorded in it.
class MonthlyCostPoint {
  const MonthlyCostPoint({required this.monthLabel, required this.amount});

  final String monthLabel;
  final double amount;
}

/// The vehicle and driver counts at the top of the dashboard.
class QuickStats {
  QuickStats({
    required this.totalVehicles,
    required this.activeDrivers,
    required this.vehiclesInService,
    required this.vehiclesInUse,
  });

  final num totalVehicles;
  final num activeDrivers;
  final num vehiclesInService;
  final num vehiclesInUse;

  factory QuickStats.fromJson(Map<String, dynamic> json) {
    return QuickStats(
      totalVehicles: json["Total vehicles"] ?? 0,
      activeDrivers: json["Active Drivers"] ?? 0,
      vehiclesInService: json["vehicles in Service"] ?? 0,
      vehiclesInUse: json["vehicles in Use"] ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    "Total vehicles": totalVehicles,
    "Active Drivers": activeDrivers,
    "vehicles in Service": vehiclesInService,
    "vehicles in Use": vehiclesInUse,
  };
}

/// How many contracts, services and insurances are due soon.
class Upcoming {
  Upcoming({
    required this.contractRenewal,
    required this.serviceDues,
    required this.insuranceExpiry,
  });

  final num contractRenewal;
  final num serviceDues;
  final num insuranceExpiry;

  factory Upcoming.fromJson(Map<String, dynamic> json) {
    return Upcoming(
      contractRenewal: json["Contract renewal"] ?? 0,
      serviceDues: json["Service dues"] ?? 0,
      insuranceExpiry: json["Insurance expiry"] ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    "Contract renewal": contractRenewal,
    "Service dues": serviceDues,
    "Insurance expiry": insuranceExpiry,
  };
}
