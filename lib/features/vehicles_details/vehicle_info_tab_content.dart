import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';
import 'package:mobo_projects/core/utils/app_date.dart';
import 'package:mobo_projects/features/vehicles_details/fetch_fleet_manager.dart';
import 'package:mobo_projects/features/vehicles_details/vehicles_details_provider.dart';
import 'package:mobo_projects/models/model_fetched_fleet_fuel_type_selections.dart';
import 'package:mobo_projects/shared/widgets/attachments/attachments_section.dart';
import 'package:mobo_projects/shared/widgets/empty_state.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_bool_field.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_search_select_field.dart';
import 'package:provider/provider.dart';

/// Chip row that switches the Tax Info / Model / Note / Attachments tab.
/// Shared by the vehicle edit and create screen; the details screen has its
/// own, since it renders these tabs read-only.
class VehicleInfoTabBar extends StatelessWidget {
  final bool isDarkTheme;

  const VehicleInfoTabBar({super.key, required this.isDarkTheme});

  static const _labels = ['Tax Info', 'Model', 'Note', 'Attachments'];

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<VehiclesDetailsProvider>();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < _labels.length; i++)
            InkWell(
              onTap: () => provider.setSelectedVehicleDetailsLog(i),
              splashColor: Colors.transparent,
              highlightColor: Colors.transparent,
              child: Container(
                margin: const EdgeInsets.only(right: 10),
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 15,
                ),
                decoration: BoxDecoration(
                  color: provider.selectedVehicleDetailsIndex == i
                      ? (isDarkTheme
                            ? AllDesigns.whiteColor
                            : AllDesigns.blackColor)
                      : AppTheme.surface(isDarkTheme),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  boxShadow: AppShadows.card,
                ),
                child: Text(
                  _labels[i],
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: provider.selectedVehicleDetailsIndex == i
                        ? (isDarkTheme
                              ? AllDesigns.blackColor
                              : AllDesigns.whiteColor)
                        : AppTheme.valueColor(isDarkTheme),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Content of one Tax Info / Model / Note / Attachments tab.
///
/// [editable] false renders it for the details screen (label/value rows, no
/// inputs, view-only attachments); true is the edit/create form. On a create
/// form [vehicleId] is 0 and attachments go into [pending], uploaded once the
/// vehicle exists.
class VehicleInfoTabContent extends StatefulWidget {
  final int index;
  final bool editable;
  final bool isDarkTheme;
  final int vehicleId;
  final PendingAttachments? pending;

  const VehicleInfoTabContent({
    super.key,
    required this.index,
    required this.editable,
    required this.isDarkTheme,
    required this.vehicleId,
    this.pending,
  });

  @override
  State<VehicleInfoTabContent> createState() => _VehicleInfoTabContentState();
}

class _VehicleInfoTabContentState extends State<VehicleInfoTabContent> {
  bool get _dark => widget.isDarkTheme;
  bool get _edit => widget.editable;

  static const _emptyAsset = 'assets/lotties/empty ghost.json';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<VehiclesDetailsProvider>();
    switch (widget.index) {
      case 0:
        return _scrollable(_taxInfo(provider));
      case 1:
        return _scrollable(
          _model(provider),
          key: const Key('test_case_model_widget_key'),
        );
      case 2:
        return _notes(provider);
      case 3:
        return _attachments();
      default:
        return const SizedBox.shrink();
    }
  }

  /// Read-only tabs sit in the details card's fixed-height slot, so they
  /// scroll inside it; on the edit form the page itself scrolls.
  Widget _scrollable(Widget child, {Key? key}) =>
      _edit ? child : SingleChildScrollView(key: key, child: child);

  // ── Building blocks ───────────────────────────────────────────────────────

  /// Small caps group heading ("FISCALITY", "ENGINE", …).
  Widget _section(String title, {bool first = false}) {
    return Padding(
      padding: EdgeInsets.only(top: first ? 0 : 20, bottom: 12),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: AppTheme.secondaryLabelColor(_dark),
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: AppTheme.secondaryLabelColor(_dark),
      ),
    ),
  );

  /// One property: a label-above input when editing, a label/value row when
  /// viewing.
  Widget _property(String label, Widget input, String viewValue) {
    if (_edit) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [_label(label), input],
        ),
      );
    }
    final value = viewValue.trim().isEmpty ? '-' : viewValue.trim();

    /// Every row is the same height whatever its text: a compact minimum, both
    /// sides vertically centred, and the label only wraps once it genuinely
    /// runs out of room (it used to be capped at half the width, so a label
    /// like "Catalog Value (VAT Incl.)" wrapped while its value sat alone).
    return Container(
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            flex: 3,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                color: AppTheme.secondaryLabelColor(_dark),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Flexible(
            flex: 2,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppTheme.valueColor(_dark),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _textInput(
    TextEditingController controller, {
    TextInputType? keyboardType,
    List<TextInputFormatter>? formatters,
    int? maxLines = 1,
    String? hint,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      inputFormatters: formatters,
      style: AppTheme.fieldValueStyle(_dark),
      decoration: InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: AppTheme.inputFill(_dark),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppTheme.primaryColor, width: 2),
        ),
      ),
    );
  }

  Widget _text(
    String label,
    TextEditingController c, {
    bool numeric = false,
    bool digitsOnly = false,
  }) {
    return _property(
      label,
      _textInput(
        c,
        keyboardType: numeric ? TextInputType.number : null,
        formatters: digitsOnly
            ? [FilteringTextInputFormatter.digitsOnly]
            : null,
      ),
      c.text,
    );
  }

  Widget _date(
    String label,
    TextEditingController c,
    VehiclesDetailsProvider provider,
  ) {
    final shown = AppDate.fromString(c.text, empty: '');
    return _property(
      label,
      InkWell(
        onTap: () => provider.chooseDate(context, c),
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppTheme.inputFill(_dark),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Row(
            children: [
              HugeIcon(
                icon: HugeIcons.strokeRoundedCalendar03,
                size: 22,
                color: _dark
                    ? AllDesigns.whiteColor
                    : AllDesigns.greyShade700Color,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  shown.isEmpty ? 'Select date' : shown,
                  style: shown.isEmpty
                      ? TextStyle(
                          fontSize: 14,
                          fontStyle: FontStyle.italic,
                          color: AppTheme.hintColor(_dark),
                        )
                      : AppTheme.fieldValueStyle(_dark),
                ),
              ),
            ],
          ),
        ),
      ),
      shown,
    );
  }

  /// Searchable picker on the form; plain value when viewing.
  Widget _picker<T>({
    required String label,
    required TextEditingController controller,
    required bool showDropdown,
    required bool isLoading,
    required List<T> items,
    required String Function(T) title,
    required ValueChanged<String> onSearch,
    required VoidCallback onFieldTap,
    required ValueChanged<T> onItemTap,
    String hint = 'Select',
    List<List<dynamic>>? leadingIcon,
  }) {
    if (!_edit)
      return _property(label, const SizedBox.shrink(), controller.text);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: MoboSearchSelectField<T>(
        subText: label,
        leadingIcon: leadingIcon,
        controller: controller,
        hintText: hint,
        dropdownIcon: HugeIcons.strokeRoundedArrowDown01,
        showDropdown: showDropdown,
        isLoading: isLoading,
        items: items,
        titleBuilder: title,
        onSearch: onSearch,
        onFieldTap: onFieldTap,
        onItemTap: onItemTap,
        isDarkTheme: _dark,
      ),
    );
  }

  Widget _bool(String label, bool value, ValueChanged<bool> onChanged) {
    if (!_edit)
      return _property(label, const SizedBox.shrink(), value ? 'Yes' : 'No');
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: MoboBoolField(label: label, value: value, onChanged: onChanged),
    );
  }

  // ── Tabs ──────────────────────────────────────────────────────────────────

  Widget _taxInfo(VehiclesDetailsProvider p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (p.supportsHorsepowerTax) ...[
          _section('Fiscality', first: true),
          _text(
            'Horse Power Taxation',
            p.horsePowerTaxationController,
            numeric: true,
            digitsOnly: true,
          ),
        ],
        _section('Contract', first: !p.supportsHorsepowerTax),
        _date('First Contract Date', p.firstContractDateController, p),
        _text(
          'Catalog Value (VAT Incl.)',
          p.catalogValueController,
          numeric: true,
          digitsOnly: true,
        ),
        _text(
          'Purchase Value',
          p.purchaseValueController,
          numeric: true,
          digitsOnly: true,
        ),
        _text(
          'Residual Value',
          p.residualValueController,
          numeric: true,
          digitsOnly: true,
        ),
      ],
    );
  }

  Widget _model(VehiclesDetailsProvider p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _section('Model', first: true),
        _picker<int>(
          label: 'Model Year',
          hint: 'Select Year',
          leadingIcon: HugeIcons.strokeRoundedCalendar01,
          controller: p.modelYearController,
          showDropdown:
              p.showYearDropdown && p.modelYearController.text.trim().isEmpty,
          isLoading: false,
          items: p.filteredYears,
          title: (y) => y.toString(),
          onSearch: p.filterYears,
          onFieldTap: p.toggleYearDropdown,
          onItemTap: p.selectYear,
        ),
        _text('Color', p.modelColorController),
        if (p.isCar) ...[
          _text(
            'Seating Capacity',
            p.modelSeatingCapacityController,
            numeric: true,
            digitsOnly: true,
          ),
          _text(
            'Number of Doors',
            p.modelNoOfDoorsController,
            numeric: true,
            digitsOnly: true,
          ),
          _bool('Trailer Hitch', p.isChecked, p.trailerHitchedToggle),
          _section('Engine'),
          _picker<FuelTypeSelectionItem>(
            label: 'Fuel Type',
            controller: p.engineFuelTypeController,
            showDropdown:
                p.showFuelTypeDropdown &&
                p.engineFuelTypeController.text.trim().isEmpty,
            isLoading: p.isFuelTypeLoading,
            items: p.filteredFuelTypes,
            title: (i) => i.label,
            onSearch: p.filterFuelTypes,
            onFieldTap: p.toggleFuelTypeDropdown,
            onItemTap: p.selectFuelType,
          ),
          _picker<TransmissionTypeSelectionItem>(
            label: 'Transmission Type',
            controller: p.engineTransmissionController,
            showDropdown:
                p.showTransmissionDropDown &&
                p.engineTransmissionController.text.trim().isEmpty,
            isLoading: p.isTransmissionTypeLoading,
            items: p.filteredTransmissionTypes,
            title: (i) => i.label,
            onSearch: p.filterTransmissionTypes,
            onFieldTap: p.toggleTransmissionTypeDropDown,
            onItemTap: p.selectTransmissionType,
          ),
          _text(
            'Power',
            p.enginePowerController,
            numeric: true,
            digitsOnly: true,
          ),

          /// Odoo only grew `vehicle_range` in 18, so on a 17 database this
          /// field has no value to show and nowhere to save to.
          if (p.supportsVehicleRange) _text('Range', p.engineRangeController),
          _text('CO₂ Emissions', p.engineC02EmissionController),
          _text('Emission Standard', p.engineEmissionStandardController),
        ],
        if (p.isBike) ...[
          _section('Bike'),
          _picker<BikeFrameTypeItem>(
            label: 'Bike Frame Type',
            hint: 'Select Frame Type',
            controller: p.bikeFrameTypeController,
            showDropdown:
                p.showBikeFrameTypeDropdown &&
                p.bikeFrameTypeController.text.trim().isEmpty,
            isLoading: p.isBikeFrameTypeLoading,
            items: p.filteredBikeFrameTypes,
            title: (i) => i.label,
            onSearch: p.filterBikeFrameTypes,
            onFieldTap: p.toggleBikeFrameTypeDropdown,
            onItemTap: p.selectBikeFrameType,
          ),
          _text(
            'Frame Size (cm)',
            p.bikeFrameSizeController,
            numeric: true,
            digitsOnly: true,
          ),
          _bool(
            'Electric Assistance',
            p.hasElectricAssistance,
            p.toggleElectricAssistance,
          ),
        ],
      ],
    );
  }

  Widget _notes(VehiclesDetailsProvider p) {
    if (_edit) {
      return _textInput(
        p.vehicleDetailsNotes,
        maxLines: 8,
        hint: 'Add notes about this vehicle…',
      );
    }
    final notes = p.vehicleDetailsNotes.text.trim();
    if (notes.isEmpty) {
      return const EmptyState(
        title: 'No notes yet',
        subtitle: 'Use Edit to add notes to this vehicle',
        lottieAsset: _emptyAsset,
        illustrationSize: 140,
      );
    }
    return SingleChildScrollView(
      child: LayoutBuilder(
        builder: (context, constraints) => SizedBox(
          width: constraints.maxWidth,
          child: Html(
            data: notes,
            style: {
              'body': Style(
                margin: Margins.zero,
                padding: HtmlPaddings.zero,
                fontSize: FontSize(14),
                color: AppTheme.valueColor(_dark),
              ),
            },
          ),
        ),
      ),
    );
  }

  Widget _attachments() {
    if (widget.vehicleId > 0) {
      return _scrollable(
        AttachmentsSection(
          resModel: 'fleet.vehicle',
          resId: widget.vehicleId,
          isDarkTheme: _dark,
          embedded: !_edit,
          readOnly: !_edit,
          emptyAsset: _edit ? null : _emptyAsset,
        ),
      );
    }
    return AttachmentsSection(
      resModel: 'fleet.vehicle',
      pending: widget.pending,
      isDarkTheme: _dark,
    );
  }
}
