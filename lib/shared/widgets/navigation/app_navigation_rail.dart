import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';

/// One tab of [AppNavigationRail].
typedef NavRailItem = ({List<List<dynamic>> icon, String label});

/// Landscape counterpart of the portrait snake bottom bar — a left-side icon
/// rail, the shape most apps switch to once the screen is wide enough that a
/// strip along the bottom wastes the height a rotated phone gives up. Same
/// tabs, same order and colours, and the same "snake" indicator animation
/// (stretch across the gap to the new tile, then snap back to one tile),
/// running vertically and icon-only to stay narrow. `SnakeNavigationBar` is
/// hardcoded to a horizontal Row, so it can't be reused here.
class AppNavigationRail extends StatefulWidget {
  final List<NavRailItem> items;
  final int currentIndex;
  final ValueChanged<int> onTabSelected;

  const AppNavigationRail({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTabSelected,
  });

  @override
  State<AppNavigationRail> createState() => _AppNavigationRailState();
}

class _AppNavigationRailState extends State<AppNavigationRail> {
  // Matches flutter_snake_navigationbar's SnakeView defaults, so the
  // landscape indicator feels like the same component as the portrait bar.
  static const _itemExtent = 64.0;
  static const _indicatorThickness = 4.0;
  static const _animationDuration = Duration(milliseconds: 200);
  static const _delayTransition = Duration(milliseconds: 50);
  static const _snakeCurve = Curves.easeInOut;

  late double _indicatorTop;
  late double _indicatorSpan;

  @override
  void initState() {
    super.initState();
    _indicatorTop = widget.currentIndex * _itemExtent;
    _indicatorSpan = _itemExtent;
  }

  @override
  void didUpdateWidget(covariant AppNavigationRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      _animateTo(oldWidget.currentIndex, widget.currentIndex);
    }
  }

  /// Stretches the indicator over every tile between [from] and [to], then
  /// snaps it back to a single tile at [to] once the stretch has played out.
  void _animateTo(int from, int to) {
    final top = from < to ? from : to;
    final span = ((to - from).abs() + 1) * _itemExtent;
    setState(() {
      _indicatorTop = top * _itemExtent;
      _indicatorSpan = span;
    });

    Future.delayed(_animationDuration + _delayTransition, () {
      if (!mounted || widget.currentIndex != to) return;
      setState(() {
        _indicatorTop = to * _itemExtent;
        _indicatorSpan = _itemExtent;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final unselectedColor = isDark
        ? AllDesigns.greyShade400Color
        : AllDesigns.blackColor;

    return Container(
      width: 72,
      color: isDark ? AllDesigns.greyShade900Color : AllDesigns.whiteColor,
      child: SingleChildScrollView(
        child: SizedBox(
          height: widget.items.length * _itemExtent,
          child: Stack(
            children: [
              AnimatedPositioned(
                duration: _animationDuration,
                curve: _snakeCurve,
                top: _indicatorTop,
                right: 0,
                width: _indicatorThickness,
                child: AnimatedContainer(
                  duration: _animationDuration,
                  curve: _snakeCurve,
                  height: _indicatorSpan,
                  decoration: const BoxDecoration(
                    color: AllDesigns.appColor,
                    borderRadius: BorderRadius.horizontal(
                      left: Radius.circular(4),
                    ),
                  ),
                ),
              ),
              Column(
                children: [
                  for (int i = 0; i < widget.items.length; i++)
                    _railTile(i, isDark, unselectedColor),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _railTile(int index, bool isDark, Color unselectedColor) {
    final item = widget.items[index];
    final isActive = index == widget.currentIndex;
    return SizedBox(
      width: 72,
      height: _itemExtent,
      child: Tooltip(
        message: item.label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => widget.onTabSelected(index),
            child: Center(
              child: HugeIcon(
                icon: item.icon,
                color: isActive
                    ? (isDark ? AllDesigns.whiteColor : AllDesigns.appColor)
                    : unselectedColor,
                size: 24,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
