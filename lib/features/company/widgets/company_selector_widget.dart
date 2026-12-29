import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';
import '../../../shared/widgets/toggles/mobo_checkbox.dart';
import '../../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../../core/services/session_service.dart';
import '../../../core/globalkey/global_keys.dart';
import '../providers/company_provider.dart';

/// A comprehensive company selector widget with two modes:
/// 1. Compact mode: Dropdown showing active company (for AppBar)
/// 2. Expanded mode: Bottom sheet with multi-select for allowed companies
class CompanySelectorWidget extends StatefulWidget {
  final bool showMultiSelect;
  final VoidCallback? onCompanyChanged;

  const CompanySelectorWidget({
    super.key,
    this.showMultiSelect = false,
    this.onCompanyChanged,
  });

  @override
  State<CompanySelectorWidget> createState() => _CompanySelectorWidgetState();
}

class _CompanySelectorWidgetState extends State<CompanySelectorWidget> {
  /// Tracks which session (userId@serverUrl#database) we last initialised
  /// for. Null = not yet initialised. On account switch the tuple changes,
  /// so the widget detects it and re-runs `CompanyProvider.initialize()`
  /// against the new session instead of rendering the previous account's
  /// company name until the dropdown is next opened manually.
  String? _initialisedFor;

  /// Guards the *automatic* retry-on-error path so a persistent failure
  /// (e.g. the server staying unreachable) retries exactly once instead of
  /// looping forever: initialize() fails -> notifyListeners() -> rebuild ->
  /// error is still non-null -> without this flag we'd schedule another
  /// initialize() immediately, fail again, and repeat indefinitely.
  bool _hasAutoRetriedThisFailure = false;

  String? _sessionKey(SessionService session) {
    final s = session.currentSession;
    if (s == null) return null;
    return '${s.userId}@${s.serverUrl}#${s.database}';
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<CompanyProvider, SessionService>(
      builder: (context, provider, session, _) {
        final sessionKey = _sessionKey(session);

        /// Re-run initialize when: first mount with no data, the logged-in
        /// user changed (account switch), or the previous attempt failed
        /// (e.g. the server was unreachable) — otherwise a single failed
        /// load would leave the pill permanently stuck on "No companies"
        /// for the rest of the session. Skip while already loading, skip
        /// once companies are successfully loaded (avoid refetching on
        /// every tab switch), and only auto-retry a given failure once to
        /// avoid retry-fail-retry looping.
        final isNewSession =
            sessionKey != null && sessionKey != _initialisedFor;
        if (isNewSession) {
          _initialisedFor = sessionKey;
          _hasAutoRetriedThisFailure = false;
        }
        final shouldAutoRetry =
            provider.companies.isEmpty &&
            !provider.isLoading &&
            (isNewSession ||
                (provider.error != null && !_hasAutoRetriedThisFailure));
        if (shouldAutoRetry) {
          _hasAutoRetriedThisFailure = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) provider.initialize();
          });
        }

        if (provider.isLoading && provider.companies.isEmpty) {
          return _buildLoadingState(context);
        }

        if (provider.companies.isEmpty) {
          return _buildEmptyState(context, provider);
        }

        return _buildCompactDropdown(context, provider);
      },
    );
  }

  Widget _buildLoadingState(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[900] : Colors.white,
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(
                isDark ? Colors.white70 : Colors.black54,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Loading...',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  /// No company to show: none in Odoo, or a load that failed, which a tap
  /// tries again.
  Widget _buildEmptyState(BuildContext context, CompanyProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final failed = provider.error != null;
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[900] : Colors.white,
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            failed ? Icons.refresh : Icons.apartment_rounded,
            size: 14,
            color: isDark ? Colors.white70 : Colors.black54,
          ),
          const SizedBox(width: 8),
          Text(
            failed ? 'Retry' : 'No companies',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
        ],
      ),
    );
    if (!failed) return pill;
    return Tooltip(
      message: provider.error,
      child: InkWell(
        onTap: provider.initialize,
        borderRadius: BorderRadius.circular(20),
        child: pill,
      ),
    );
  }

  Widget _buildCompactDropdown(BuildContext context, CompanyProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white70 : Colors.black87;
    final rawName =
        provider.selectedCompany?['name']?.toString() ?? 'Select Company';
    final displayName = formatCompanyName(rawName);

    return InkWell(
      onTap: () => _showDropdownMenu(context, provider),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isDark ? Colors.grey[900] : Colors.white,
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.06),
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.apartment_rounded, size: 16, color: textColor),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                displayName,
                style: TextStyle(
                  fontSize: 13,
                  color: textColor,
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),

            HugeIcon(
              icon: HugeIcons.strokeRoundedArrowDown01,
              color: textColor,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }

  void _showDropdownMenu(BuildContext context, CompanyProvider provider) async {
    /// Always read again on open, for companies added in Odoo since. The list
    /// opens at once and follows the provider.
    unawaited(provider.initialize());
    final screenSize = MediaQuery.of(context).size;

    /// Use bottom sheet on very narrow screens
    if (screenSize.width < 1000) {
      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          return Container(
            decoration: BoxDecoration(
              color: isDark ? Colors.grey[900] : Colors.white,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
            ),
            padding: const EdgeInsets.only(top: 8, bottom: 16),
            child: _CompanyDropdownContent(
              provider: provider,
              onCompanyChanged: widget.onCompanyChanged,
              width: screenSize.width,

              /// take full width inside sheet
            ),
          );
        },
      );
      return;
    }

    /// Popover for wider screens; clamp within viewport and set responsive width
    final RenderBox button = context.findRenderObject() as RenderBox;
    final RenderBox overlay =
        Navigator.of(context).overlay!.context.findRenderObject() as RenderBox;

    final buttonPosition = button.localToGlobal(Offset.zero, ancestor: overlay);
    final buttonSize = button.size;

    final double popoverWidth = math.min(360, screenSize.width - 24);
    final double left = math.max(
      12,
      math.min(buttonPosition.dx, screenSize.width - popoverWidth - 12),
    );
    final double top = math.min(
      buttonPosition.dy + buttonSize.height + 4,
      screenSize.height - 16 - 300,

      /// leave room at bottom
    );

    await showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 150),
      pageBuilder: (context, animation, secondaryAnimation) {
        return Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              child: Material(
                elevation: 10,
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: popoverWidth),
                  child: _CompanyDropdownContent(
                    provider: provider,
                    onCompanyChanged: widget.onCompanyChanged,
                    width: popoverWidth,
                  ),
                ),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        );
      },
    );
  }

  String formatCompanyName(String name) {
    final match = RegExp(r'\(([^)]+)\)').firstMatch(name);
    return match != null ? match.group(1)! : name;
  }
}

/// The list of companies shown when the selector is opened.
class _CompanyDropdownContent extends StatefulWidget {
  final CompanyProvider provider;
  final VoidCallback? onCompanyChanged;
  final double? width;

  const _CompanyDropdownContent({
    required this.provider,
    this.onCompanyChanged,
    this.width,
  });

  @override
  State<_CompanyDropdownContent> createState() =>
      _CompanyDropdownContentState();
}

class _CompanyDropdownContentState extends State<_CompanyDropdownContent> {
  late int _tempSelectedCompanyId;
  late Set<int> _tempAllowedCompanyIds;
  bool _applying = false;
  bool _resetting = false;

  @override
  void initState() {
    super.initState();
    _showCurrentSelection();
  }

  void _onConfirm() async {
    final provider = widget.provider;

    /// If nothing changed, just close
    final noActiveChange = _tempSelectedCompanyId == provider.selectedCompanyId;
    final noAllowedChange = _setEquals(
      _tempAllowedCompanyIds,
      provider.selectedAllowedCompanyIds.toSet(),
    );
    if (noActiveChange && noAllowedChange) {
      if (mounted) Navigator.pop(context);
      return;
    }

    setState(() => _applying = true);
    final allowed = _tempAllowedCompanyIds.toList();
    var switched = true;
    try {
      if (noActiveChange) {
        await provider.setAllowedCompanies(allowed);
      } else {
        switched = await provider.switchCompany(
          _tempSelectedCompanyId,
          allowed: allowed,
        );
      }
    } finally {
      if (mounted) setState(() => _applying = false);
    }

    if (switched) widget.onCompanyChanged?.call();
    if (!mounted) return;
    if (switched) {
      Navigator.pop(context);
    } else {
      /// Still in the old company: the banner above the list says why.
      setState(_showCurrentSelection);
    }
  }

  void _showCurrentSelection() {
    _tempSelectedCompanyId = widget.provider.selectedCompanyId ?? -1;
    _tempAllowedCompanyIds = widget.provider.selectedAllowedCompanyIds.toSet();
  }

  /// Goes back to the company and the visible companies Odoo has for the user.
  Future<void> _onReset() async {
    final provider = widget.provider;
    final before = provider.selectedCompanyId;
    final allowedBefore = provider.selectedAllowedCompanyIds.toSet();

    setState(() => _resetting = true);
    await provider.initialize(fromServer: true);

    final failed = provider.error != null;
    final changed =
        before != provider.selectedCompanyId ||
        !_setEquals(allowedBefore, provider.selectedAllowedCompanyIds.toSet());
    if (changed) widget.onCompanyChanged?.call();
    if (!mounted) return;
    setState(() {
      _resetting = false;
      _showCurrentSelection();
    });

    /// A failure is shown in the banner above the list.
    final appContext = navigatorKey.currentContext;
    if (!failed && !changed && appContext != null && appContext.mounted) {
      CustomSnackbar.showSuccess(appContext, 'Synced with server');
    }
  }

  bool _setEquals(Set<int> a, Set<int> b) {
    if (a.length != b.length) return false;
    return a.containsAll(b);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.provider,
    builder: (context, _) => _buildContent(context),
  );

  Widget _buildContent(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;

    return Container(
      width: widget.width ?? 280,
      constraints: const BoxConstraints(maxHeight: 480),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF2C2C2C) : Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          /// Error banner (if any)
          if (widget.provider.error != null)
            Container(
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.red.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline, color: Colors.red, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.provider.error!,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),

          /// Company list
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: widget.provider.companies.length,
              itemBuilder: (context, index) {
                final company = widget.provider.companies[index];
                final companyId = company['id'] as int;
                final companyName = company['name']?.toString() ?? '-';

                final isActive = companyId == _tempSelectedCompanyId;
                final isAllowed = _tempAllowedCompanyIds.contains(companyId);

                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Material(
                    /// The selected row is a brand tint in both themes.
                    color: isActive
                        ? primaryColor.withValues(alpha: 0.1)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: _applying
                          ? null
                          : () {
                              setState(() {
                                _tempSelectedCompanyId = companyId;
                                _tempAllowedCompanyIds.add(companyId);
                              });
                            },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                companyName,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: isActive
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              width: 28,
                              height: 28,
                              child: MoboCheckbox(
                                value: isAllowed,
                                onChanged: _applying
                                    ? null
                                    : (companyId == _tempSelectedCompanyId)
                                    ? null
                                    : (val) {
                                        setState(() {
                                          if (val == true) {
                                            _tempAllowedCompanyIds.add(
                                              companyId,
                                            );
                                          } else {
                                            _tempAllowedCompanyIds.remove(
                                              companyId,
                                            );
                                          }
                                        });
                                      },
                                size: 26,

                                /// The active company's checkbox is locked
                                /// (can't be unchecked) but should still
                                /// read as checked, not greyed-out-disabled —
                                /// same primary fill the enabled/checked
                                /// state already uses (unaffected by theme,
                                /// same as MoboCheckbox's own default).
                                disabledBorderColor: primaryColor,
                                disabledFillColor: primaryColor,
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          /// Action Buttons
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      onPressed: (_applying || _resetting) ? null : _onReset,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: primaryColor,

                        /// Keep the same maroon look while the button is
                        /// briefly disabled (resetting/applying) instead of
                        /// falling back to the shared greyed-out look.
                        disabledForegroundColor: primaryColor,
                        minimumSize: const Size(double.infinity, 48),
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        side: BorderSide(color: primaryColor, width: 1.2),
                      ),
                      child: _resetting
                          ? SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  primaryColor,
                                ),
                              ),
                            )
                          : Text(
                              'Reset',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 16,
                                color: primaryColor,
                              ),
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final noActiveChange =
                          _tempSelectedCompanyId ==
                          widget.provider.selectedCompanyId;
                      final noAllowedChange = _setEquals(
                        _tempAllowedCompanyIds,
                        widget.provider.selectedAllowedCompanyIds.toSet(),
                      );
                      final disabled =
                          _applying ||
                          _resetting ||
                          widget.provider.isSwitching ||
                          (noActiveChange && noAllowedChange);
                      return SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          onPressed: disabled ? null : _onConfirm,
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(double.infinity, 48),

                            /// Brand primary with a white label in both themes.
                            backgroundColor: primaryColor,
                            foregroundColor: Colors.white,

                            /// Keep the same look while disabled (no pending
                            /// change yet) instead of the shared greyed-out
                            /// disabled style — matches the reference design.
                            disabledBackgroundColor: primaryColor,
                            disabledForegroundColor: Colors.white,
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: _applying
                              ? Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
                                              Colors.white,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Applying...',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                )
                              : Text(
                                  'Confirm',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
