import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/shared/widgets/filters/filter_sheet_parts.dart';
import 'package:provider/provider.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';
import 'vehicles_provider.dart';

/// "Filter & Group By" bottom sheet for the vehicles list — a drag handle,
/// header, Filter/Group By tabs, active-filter chips, and a Clear All/Apply
/// footer, matching the shared filter+group-by shell used across the app's
/// list screens.
///
/// Filter selection is applied live against [VehiclesProvider] as chips are
/// tapped (matching the sheet's previous behaviour); only the Group By
/// choice and the final fetch are deferred to Apply, since switching how the
/// list is grouped has no server round-trip to batch.
class VehiclesFilterBottomSheet extends StatefulWidget {
  final bool isDarkTheme;

  /// True when hosted in a centred dialog (landscape) rather than slid up
  /// from the bottom — drops the drag handle, rounds all four corners and
  /// stops pinning the height to 80 percent of the screen.
  final bool isDialog;

  const VehiclesFilterBottomSheet({
    super.key,
    required this.isDarkTheme,
    this.isDialog = false,
  });

  @override
  State<VehiclesFilterBottomSheet> createState() =>
      _VehiclesFilterBottomSheetState();
}

class _VehiclesFilterBottomSheetState extends State<VehiclesFilterBottomSheet>
    with TickerProviderStateMixin {
  late final TabController _tabController;
  late VehicleGroupBy _groupBy;

  static const List<String> _filterChips = [
    'Car',
    'Bike',
    'Available',
    'Trailer Hook',
    'Planned for Change',
    'Need Action',
    'In Use',
    'Archived',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() => setState(() {}));
    _groupBy = context.read<VehiclesProvider>().groupBy;
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _apply(VehiclesProvider provider) {
    provider.setGroupBy(_groupBy);

    /// `applyFilterAll` pops the sheet itself once the filter fetch is
    /// under way — popping here too would dismiss an extra route beneath it.
    provider.applyFilterAll(context);
  }

  void _clearAll(VehiclesProvider provider) {
    Navigator.pop(context);
    provider.clearAllFilter();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDarkTheme;
    final provider = context.watch<VehiclesProvider>();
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
      padding: const EdgeInsets.fromLTRB(16, 0, 4, 4),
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
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedCancel01,
              color: isDark ? Colors.white : Colors.black87,
            ),
            splashRadius: 20,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          ),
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

  Widget _buildFilterTab(bool isDark, VehiclesProvider provider) {
    final active = provider.selectedFilters.toList();
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (active.isNotEmpty) ...[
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
              children: active
                  .map(
                    (f) => _buildActiveChip(
                      f,
                      isDark,
                      () => provider.toggleFilter(f),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 4),
          ],
          _buildSection('Filters', _filterChips, isDark, provider),
        ],
      ),
    );
  }

  Widget _buildActiveChip(String label, bool isDark, VoidCallback onRemove) =>
      ActiveFilterCapsule(label: label, onRemove: onRemove);

  Widget _buildSection(
    String title,
    List<String> items,
    bool isDark,
    VehiclesProvider provider,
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
            final selected = provider.isFilterSelected(label);
            return FilterOptionChip(
              label: label,
              selected: selected,
              onTap: () => provider.toggleFilter(label),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildGroupByTab(bool isDark) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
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
          const SizedBox(height: 20),
          for (var i = 0; i < VehicleGroupBy.values.length; i++) ...[
            _buildGroupByTile(VehicleGroupBy.values[i], isDark),
            if (i == 0) ...[
              const SizedBox(height: 10),
              Divider(
                height: 1,
                thickness: 1,
                color: isDark ? Colors.grey[700] : Colors.grey[300],
              ),
              const SizedBox(height: 10),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildGroupByTile(VehicleGroupBy option, bool isDark) {
    return GroupOptionTile(
      title: option.label,
      description: option.subtitle,
      selected: _groupBy == option,
      onTap: () => setState(() => _groupBy = option),
    );
  }

  Widget _buildBottomActions(bool isDark, VehiclesProvider provider) {
    return Container(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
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
