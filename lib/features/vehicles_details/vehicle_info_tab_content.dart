import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';
import 'package:mobo_projects/core/utils/app_date.dart';
import 'package:mobo_projects/features/vehicles_details/fetch_fleet_manager.dart';
import 'package:mobo_projects/features/vehicles_details/vehicle_form_values.dart';
import 'package:mobo_projects/features/vehicles_details/vehicles_details_provider.dart';
import 'package:mobo_projects/models/model_fetched_fleet_fuel_type_selections.dart';
import 'package:mobo_projects/shared/widgets/attachments/attachments_section.dart';
import 'package:mobo_projects/shared/widgets/empty_state.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_bool_field.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_search_select_field.dart';
import 'package:mobo_projects/shared/widgets/cards/shadow_bleed.dart';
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
    return ShadowScrollRow(
      child: Row(
        children: [
          for (var i = 0; i < _labels.length; i++)
            InkWell(
              onTap: () => provider.setSelectedVehicleDetailsLog(i),
              splashColor: Colors.transparent,
              highlightColor: Colors.transparent,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 100),
                height: 40,
                alignment: Alignment.center,
                margin: const EdgeInsets.only(right: 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 30,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: provider.selectedVehicleDetailsIndex == i
                      ? (isDarkTheme ? Colors.white : Colors.black)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isDarkTheme ? Colors.grey[700]! : Colors.black12,
                  ),
                ),
                child: Text(
                  _labels[i],
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: provider.selectedVehicleDetailsIndex == i
                        ? (isDarkTheme ? Colors.black : Colors.white)
                        : (isDarkTheme ? Colors.white : Colors.black),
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
        return _headed('Tax Info', _taxInfo(provider));
      case 1:
        return _headed(
          'Model',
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
          fontSize: 13,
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
                fontSize: 13,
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
                fontSize: 13,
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
        hintStyle: AppTheme.fieldHintStyle(_dark),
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

  /// "Catalog Value (VAT Incl.)" → "Enter catalog value (VAT incl.)". Words
  /// that are acronyms (CO₂, VAT) keep their capitals.
  String _defaultHint(String label) {
    final words = label.split(' ').map((w) {
      final isAcronym =
          w.length > 1 &&
          w.substring(1) == w.substring(1).toUpperCase() &&
          RegExp(r'[A-Z]').hasMatch(w.substring(1));
      return isAcronym || w.isEmpty ? w : w[0].toLowerCase() + w.substring(1);
    });
    return 'Enter ${words.join(' ')}';
  }

  Widget _text(
    String label,
    TextEditingController c, {
    bool numeric = false,
    bool decimals = false,
    String? hint,
  }) {
    return _property(
      label,
      _textInput(
        c,
        hint: hint ?? _defaultHint(label),
        keyboardType: numeric
            ? TextInputType.numberWithOptions(decimal: decimals)
            : null,
        formatters: numeric ? [NumberInputFormatter(decimals: decimals)] : null,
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
    String emptyText = 'No data found',
    String? hint,
    List<List<dynamic>>? leadingIcon,
  }) {
    if (!_edit) {
      return _property(label, const SizedBox.shrink(), controller.text);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: MoboSearchSelectField<T>(
        subText: label,
        leadingIcon: leadingIcon,
        controller: controller,
        hintText: hint ?? 'Select ${_defaultHint(label).substring(6)}',
        dropdownIcon: HugeIcons.strokeRoundedArrowDown01,
        showDropdown: showDropdown,
        isLoading: isLoading,
        items: items,
        titleBuilder: title,
        onSearch: onSearch,
        onFieldTap: onFieldTap,
        onItemTap: onItemTap,
        emptyText: emptyText,
        isDarkTheme: _dark,
      ),
    );
  }

  Widget _bool(String label, bool value, ValueChanged<bool> onChanged) {
    if (!_edit) {
      return _property(label, const SizedBox.shrink(), value ? 'Yes' : 'No');
    }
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
            decimals: true,
          ),
        ],

        /// Only needed to separate it from Fiscality; on its own it would just
        /// repeat the "Tax Info" title above.
        if (p.supportsHorsepowerTax) _section('Contract'),
        _date('First Contract Date', p.firstContractDateController, p),
        _text(
          'Catalog Value (VAT Incl.)',
          p.catalogValueController,
          numeric: true,
          decimals: true,
        ),
        _text(
          'Purchase Value',
          p.purchaseValueController,
          numeric: true,
          decimals: true,
        ),
        _text(
          'Residual Value',
          p.residualValueController,
          numeric: true,
          decimals: true,
        ),
      ],
    );
  }

  Widget _model(VehiclesDetailsProvider p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
          ),
          _text('Number of Doors', p.modelNoOfDoorsController, numeric: true),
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
            emptyText: emptyPickerText('fuel types', failed: p.fuelTypeError),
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
            emptyText: emptyPickerText(
              'transmission types',
              failed: p.transmissionTypeError,
            ),
          ),
          _text(
            'Power',
            p.enginePowerController,
            numeric: true,
            decimals: p.powerTakesDecimals,
          ),

          /// Odoo only grew `vehicle_range` in 18, so on a 17 database this
          /// field has no value to show and nowhere to save to.
          if (p.supportsVehicleRange)
            _text('Range', p.engineRangeController, numeric: true),
          _text(
            'CO₂ Emissions',
            p.engineC02EmissionController,
            numeric: true,
            decimals: true,
          ),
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
            emptyText: emptyPickerText(
              'frame types',
              failed: p.bikeFrameTypeError,
            ),
          ),
          _text(
            'Frame Size (cm)',
            p.bikeFrameSizeController,
            numeric: true,
            decimals: true,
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

  /// The Note tab, laid out like the Attachments one: a "Note" title row, a
  /// hairline, then the body. The host card gives this tab no padding of its
  /// own (the same as Attachments), so the header and divider run edge to
  /// edge and the body supplies its own inset.
  Widget _notes(VehiclesDetailsProvider p) =>
      _headed('Note', _notesBody(p), scrolls: false);

  /// A tab laid out like Note and Attachments: a title row, a hairline, then
  /// the body. The host card gives these tabs no padding of its own, so the
  /// header and divider run edge to edge and the body supplies its own inset.
  Widget _headed(
    String title,
    Widget content, {
    Key? key,
    bool scrolls = true,
  }) {
    final padded = Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
      child: content,
    );
    final body = scrolls && !_edit
        ? SingleChildScrollView(key: key, child: padded)
        : padded;
    return Column(
      key: scrolls ? null : key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          child: Row(
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.valueColor(_dark),
                ),
              ),

              /// Same row height as the Attachments header, whose "+ Add"
              /// button sets it, so every tab's header lines up.
              const SizedBox(height: 36),
            ],
          ),
        ),
        Divider(
          height: 1,
          thickness: 1,
          color: _dark ? Colors.grey[700] : AppTheme.divider,
        ),

        /// Read-only: the details card gives this a fixed-height slot, so the
        /// body fills it and scrolls inside. On the edit form the page itself
        /// scrolls, so the body just takes its natural height.
        if (_edit) body else Expanded(child: body),
      ],
    );
  }

  Widget _notesBody(VehiclesDetailsProvider p) {
    if (_edit) {
      final input = _textInput(
        p.vehicleDetailsNotes,
        maxLines: 8,
        hint: 'Add notes about this vehicle…',
      );
      if (!hasNoteFormatting(p.notesHtml)) return input;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          input,
          const SizedBox(height: 8),
          Text(
            'This note has formatting. Changing it here saves it as plain text.',
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.secondaryLabelColor(_dark),
            ),
          ),
        ],
      );
    }
    final notes = p.notesHtml;
    if (notesToText(notes).isEmpty && !hasNoteFormatting(notes)) {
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
