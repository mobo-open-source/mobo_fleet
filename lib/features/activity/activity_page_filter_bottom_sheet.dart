import 'package:flutter/material.dart';
import 'package:mobo_projects/features/activity/activity_page_provider.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';
import 'package:provider/provider.dart';

/// "Filter & Group By" bottom sheet for the activity log tabs (fuel/
/// odometer/service/contract) — a drag handle, header, Filter/Group By tabs,
/// sectioned choice chips, and a Clear All/Apply footer, matching the shared
/// filter+group-by shell used across the app's list screens.
///
/// Every tab has both a Filter and a Group By tab. Fuel shares Service's
/// "Archived" filter (both read `fleet.vehicle.log.services.active`); Service
/// and Contract each have their own filter sets; Odometer's one filter,
/// "No Driver", is the one meaningful thing left to filter on a model with
/// no `active`/`state` field of its own.
class ActivityPageFilterBottomSheet extends StatefulWidget {
  final bool isDarkTheme;
  final int activityIndex;

  /// True when hosted in a centred dialog (landscape) rather than slid up
  /// from the bottom — drops the drag handle, rounds all four corners and
  /// stops pinning the height to 80 percent of the screen.
  final bool isDialog;

  const ActivityPageFilterBottomSheet({
    super.key,
    required this.isDarkTheme,
    required this.activityIndex,
    this.isDialog = false,
  });

  @override
  State<ActivityPageFilterBottomSheet> createState() =>
      _ActivityPageFilterBottomSheetState();
}

class _ActivityPageFilterBottomSheetState
    extends State<ActivityPageFilterBottomSheet>
    with TickerProviderStateMixin {
  bool get _isFuel => widget.activityIndex == 0;
  bool get _isOdometer => widget.activityIndex == 1;
  bool get _isService => widget.activityIndex == 2;

  late final TabController _tabController;
  late FuelGroupBy _fuelGroupBy;
  late OdometerGroupBy _odometerGroupBy;
  late ServiceGroupBy _serviceGroupBy;
  late ContractGroupBy _contractGroupBy;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() => setState(() {}));
    final provider = context.read<ActivityPageProvider>();
    _fuelGroupBy = provider.fuelGroupBy;
    _odometerGroupBy = provider.odometerGroupBy;
    _serviceGroupBy = provider.serviceGroupBy;
    _contractGroupBy = provider.contractGroupBy;
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _clearAll(ActivityPageProvider provider) {
    Navigator.pop(context);
    if (_isFuel) {
      provider.clearFuelFilters();
      provider.setFuelGroupBy(FuelGroupBy.none);
      provider.resetFuelPagination();
      provider.fetchFuelLogActivity(resetPage: true);
    } else if (_isOdometer) {
      provider.clearOdometerFilters();
      provider.setOdometerGroupBy(OdometerGroupBy.none);
      provider.resetOdometerPagination();
      provider.fetchOdometerActivityDetails(resetPage: true);
    } else if (_isService) {
      provider.clearServiceFilters();
      provider.setServiceGroupBy(ServiceGroupBy.none);
      provider.resetServicePagination();
      provider.fetchServiceActivityDetails(resetPage: true);
    } else {
      provider.clearContractFilters();
      provider.setContractGroupBy(ContractGroupBy.none);
      provider.resetContractPagination();
      provider.fetchContractActivityDetails(resetPage: true);
    }
  }

  void _apply(ActivityPageProvider provider) {
    Navigator.pop(context);
    if (_isFuel) {
      provider.setFuelGroupBy(_fuelGroupBy);
      provider.resetFuelPagination();
      provider.fetchFuelLogActivity(resetPage: true);
    } else if (_isOdometer) {
      provider.setOdometerGroupBy(_odometerGroupBy);
      provider.resetOdometerPagination();
      provider.fetchOdometerActivityDetails(resetPage: true);
    } else if (_isService) {
      provider.setServiceGroupBy(_serviceGroupBy);
      provider.resetServicePagination();
      provider.fetchServiceActivityDetails(resetPage: true);
    } else {
      provider.setContractGroupBy(_contractGroupBy);
      provider.resetContractPagination();
      provider.fetchContractActivityDetails(resetPage: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDarkTheme;
    final provider = context.watch<ActivityPageProvider>();

    return Container(
      height: widget.isDialog
          ? MediaQuery.of(context).size.height - 48
          : MediaQuery.of(context).size.height * 0.8,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.grey[50],
        borderRadius: widget.isDialog
            ? BorderRadius.circular(16)
            : const BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.isDialog)
            const SizedBox(height: 8)
          else
            _buildHandle(isDark),
          _buildHeader(isDark),
          _buildTabBar(isDark),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildFilterTab(isDark, provider),
                _buildGroupByTab(isDark),
              ],
            ),
          ),
          _buildBottomActions(isDark, provider),
        ],
      ),
    );
  }

  Widget _buildTabBar(bool isDark) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[900] : Colors.grey[100],
        borderRadius: BorderRadius.circular(12),
      ),
      child: TabBar(
        controller: _tabController,
        indicator: BoxDecoration(
          color: AppTheme.primaryColor,
          borderRadius: BorderRadius.circular(10),
        ),
        indicatorPadding: const EdgeInsets.all(4),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelColor: Colors.white,
        unselectedLabelColor: isDark ? Colors.grey[500] : Colors.grey[600],
        labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        unselectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 14,
        ),
        splashFactory: NoSplash.splashFactory,
        overlayColor: WidgetStateProperty.all(Colors.transparent),
        tabs: const [
          Tab(height: 48, text: 'Filter'),
          Tab(height: 48, text: 'Group By'),
        ],
        onTap: (_) => setState(() {}),
      ),
    );
  }

  Widget _buildGroupByTab(bool isDark) {
    final List<_GroupByOption> options;
    if (_isFuel) {
      options = FuelGroupBy.values
          .map(
            (o) => _GroupByOption(
              label: o.label,
              subtitle: o.subtitle,
              selected: o == _fuelGroupBy,
              onSelect: () => setState(() => _fuelGroupBy = o),
            ),
          )
          .toList();
    } else if (_isOdometer) {
      options = OdometerGroupBy.values
          .map(
            (o) => _GroupByOption(
              label: o.label,
              subtitle: o.subtitle,
              selected: o == _odometerGroupBy,
              onSelect: () => setState(() => _odometerGroupBy = o),
            ),
          )
          .toList();
    } else if (_isService) {
      options = ServiceGroupBy.values
          .map(
            (o) => _GroupByOption(
              label: o.label,
              subtitle: o.subtitle,
              selected: o == _serviceGroupBy,
              onSelect: () => setState(() => _serviceGroupBy = o),
            ),
          )
          .toList();
    } else {
      options = ContractGroupBy.values
          .map(
            (o) => _GroupByOption(
              label: o.label,
              subtitle: o.subtitle,
              selected: o == _contractGroupBy,
              onSelect: () => setState(() => _contractGroupBy = o),
            ),
          )
          .toList();
    }

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Group by',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : Colors.grey[800],
            ),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < options.length; i++) ...[
            _buildGroupByTile(options[i], isDark),
            if (i == 0) ...[
              const SizedBox(height: 8),
              Divider(color: isDark ? Colors.grey[800] : Colors.grey[200]),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildGroupByTile(_GroupByOption option, bool isDark) {
    return RadioListTile<bool>(
      title: Text(
        option.label,
        style: TextStyle(
          color: isDark ? Colors.white : Colors.black87,
          fontWeight: FontWeight.w500,
        ),
      ),
      subtitle: Text(
        option.subtitle,
        style: TextStyle(
          color: isDark ? Colors.grey[500] : Colors.grey[600],
          fontSize: 12,
        ),
      ),
      value: true,
      groupValue: option.selected,
      onChanged: (_) => option.onSelect(),
      activeColor: AppTheme.primaryColor,
      contentPadding: EdgeInsets.zero,
    );
  }

  Widget _buildHandle(bool isDark) {
    return Container(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: Center(
        child: Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: isDark ? Colors.grey[700] : Colors.grey[300],
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Filter & Group By',
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black87,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: Icon(
              Icons.close,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
            splashRadius: 20,
          ),
        ],
      ),
    );
  }

  Widget _buildFilterTab(bool isDark, ActivityPageProvider provider) {
    final activeFilters = _isFuel
        ? provider.selectedFuelFilters
        : _isOdometer
        ? provider.selectedOdometerFilters
        : _isService
        ? provider.selectedServiceFilters
        : provider.selectedContractFilters;

    VoidCallback toggleFor(String filter) {
      if (_isFuel) return () => provider.toggleFuelFilter(filter);
      if (_isOdometer) return () => provider.toggleOdometerFilter(filter);
      if (_isService) return () => provider.toggleServiceFilter(filter);
      return () => provider.toggleContractFilter(filter);
    }

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (activeFilters.isNotEmpty) ...[
            Text(
              'Active Filters',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppTheme.primaryColor,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: activeFilters
                  .map((f) => _buildActiveChip(f, isDark, toggleFor(f)))
                  .toList(),
            ),
            const SizedBox(height: 4),
          ],
          if (_isFuel)
            _buildSection(
              'Filters',
              provider.fuelFilterDomains.keys.toList(),
              isDark,
              provider.isFuelFilterSelected,
              provider.toggleFuelFilter,
            )
          else if (_isOdometer)
            _buildSection(
              'Filters',
              provider.odometerFilterDomains.keys.toList(),
              isDark,
              provider.isOdometerFilterSelected,
              provider.toggleOdometerFilter,
            )
          else if (_isService)
            _buildSection(
              'Filters',
              provider.serviceFilterDomains.keys.toList(),
              isDark,
              provider.isServiceFilterSelected,
              provider.toggleServiceFilter,
            )
          else ...[
            _buildSection(
              'Status',
              provider.contractFilterDomains.keys.toList(),
              isDark,
              provider.isContractFilterSelected,
              provider.toggleContractFilter,
            ),
            _buildSection(
              'Filters',
              provider.contractFilterDomains1.keys.toList(),
              isDark,
              provider.isContractFilterSelected,
              provider.toggleContractFilter,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActiveChip(String label, bool isDark, VoidCallback onRemove) {
    const primary = AppTheme.primaryColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: primary.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: primary,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: onRemove,
            child: const Icon(Icons.close, size: 14, color: primary),
          ),
        ],
      ),
    );
  }

  Widget _buildSection(
    String title,
    List<String> items,
    bool isDark,
    bool Function(String) isSelected,
    void Function(String) onToggle,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 24, 0, 12),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: items.map((label) {
            final selected = isSelected(label);
            return ChoiceChip(
              label: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected
                      ? Colors.white
                      : (isDark ? Colors.grey[300] : Colors.black87),
                ),
              ),
              selected: selected,
              selectedColor: AppTheme.primaryColor,
              backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.08),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(
                  color: selected
                      ? AppTheme.primaryColor
                      : (isDark ? Colors.grey[800]! : Colors.grey[300]!),
                ),
              ),
              onSelected: (_) => onToggle(label),
              showCheckmark: false,
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildBottomActions(bool isDark, ActivityPageProvider provider) {
    return Container(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: 20 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.grey[50],
        border: Border(
          top: BorderSide(
            color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 52,
              child: OutlinedButton(
                onPressed: () => _clearAll(provider),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.primaryColor,
                  side: BorderSide(color: AppTheme.primaryColor, width: 1.5),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Clear All',
                  style: TextStyle(fontWeight: FontWeight.w500, fontSize: 16),
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: SizedBox(
              height: 52,
              child: ElevatedButton(
                onPressed: () => _apply(provider),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: const Text(
                  'Apply',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A single Group By radio choice, erasing which of the four per-tab
/// `*GroupBy` enums it actually came from so [_buildGroupByTile] can render
/// any of them identically.
class _GroupByOption {
  final String label;
  final String subtitle;
  final bool selected;
  final VoidCallback onSelect;

  const _GroupByOption({
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.onSelect,
  });
}
