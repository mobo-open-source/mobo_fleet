import 'package:flutter/material.dart';

/// Lets a scrolling list reach [bleed] px past the page's own side padding, so
/// the soft card shadow ([AppShadows.soft]) has room to fade out instead of
/// being cut off at the viewport edge.
///
/// A list's viewport clips whatever paints outside it, and the page's
/// horizontal padding (16) is smaller than the shadow's reach, so the shadow
/// was sliced flat along the card's left and right sides. The list inside
/// must add [bleed] back as its own horizontal padding so the cards stay where
/// they were.
class ShadowBleed extends StatelessWidget {
  final double bleed;
  final Widget child;

  const ShadowBleed({super.key, required this.child, this.bleed = 16});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth + bleed * 2;
        return OverflowBox(minWidth: width, maxWidth: width, child: child);
      },
    );
  }
}

/// A horizontally scrolling row of shadowed chips/cards whose shadows are not
/// cut off.
///
/// A scroll view clips whatever paints outside its own bounds, and a card
/// shadow reaches well past the card — so the shadows of the chips in a plain
/// `SingleChildScrollView` were sliced flat along the row's top, bottom and
/// ends. This stops the clipping (`Clip.none`, so the shadow can paint past
/// the row's ends into the page margin) and pads [top] / [bottom] for the
/// shadow's vertical reach.
///
/// Unlike [ShadowBleed] this needs no widening, so it is safe in a page that
/// scrolls vertically (where height is unbounded and an `OverflowBox` would
/// try to fill it).
///
/// The padding adds [top] + [bottom] to the row's height, so callers trim the
/// gaps around it by the same amount to keep the surrounding layout.
class ShadowScrollRow extends StatelessWidget {
  final Widget child;

  static const double top = 6;
  static const double bottom = 20;

  const ShadowScrollRow({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    /// Align fills the available width and pins the row to the start, so on a
    /// wide screen (iPad) the pills begin at the left instead of being
    /// centred by a parent Column.
    return Align(
      alignment: Alignment.centerLeft,
      heightFactor: 1,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,

        /// The pills no longer carry a shadow, so the row clips at its own
        /// edges: tabs scroll out along the same vertical line as the cards
        /// above and below instead of bleeding into the page margin.
        clipBehavior: Clip.hardEdge,
        padding: const EdgeInsets.only(top: top, bottom: bottom),
        child: child,
      ),
    );
  }
}
