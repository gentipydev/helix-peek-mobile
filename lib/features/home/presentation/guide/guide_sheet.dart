import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_spacing.dart';
import 'guide_cards.dart';

/// Opens the guide over [context]'s page: its cards on a sheet, swiped
/// through or stepped with Next, and put away from any of them by Skip, a
/// drag down, a tap outside it or Back.
Future<void> showGuide(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  // Under reduced motion it is there at once, and gone at once.
  sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : null,
  builder: (BuildContext context) => const GuideSheet(),
);

/// The guide as a bottom sheet: one card across it at a time, and under them
/// Skip, a mark for each card, and Next, which on the last card is Done.
///
/// The cards are held at the tallest of them at this width and text size, so
/// the sheet does not resize from one to the next; past four fifths of the
/// screen a card scrolls instead.
class GuideSheet extends StatefulWidget {
  const GuideSheet({this.cards = guideCards, super.key});

  final List<GuideCard> cards;

  /// A card's sides, the app's other sheets' own.
  static const double inset = 24;

  /// Under a card's title, and between two of its lines.
  static const double titleGap = 16;
  static const double lineGap = 10;

  /// How long Next takes to bring the next card across.
  static const Duration turn = Duration(milliseconds: 280);

  /// The smallest a control may be, on either side.
  static const double target = 48;

  /// What the marks say for a screen reader, which hears each change.
  static String placeOf(int card, int count) => 'Card ${card + 1} of $count';

  @override
  State<GuideSheet> createState() => _GuideSheetState();
}

class _GuideSheetState extends State<GuideSheet> {
  final PageController _pages = PageController();

  /// The card on screen: the one most of the sheet shows.
  int _card = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  /// On to the next card: across the sheet, or at once under reduced motion.
  void _next() {
    final int to = _card + 1;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(to);
    } else {
      unawaited(
        _pages.animateToPage(
          to,
          duration: GuideSheet.turn,
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  void _close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final _Type type = _Type.of(context);
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    final TextDirection direction = Directionality.of(context);
    final List<GuideCard> cards = widget.cards;
    final bool last = _card == cards.length - 1;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints box) {
            final double width = math.max(
              0,
              box.maxWidth - 2 * GuideSheet.inset,
            );
            double tallest = 0;
            for (final GuideCard card in cards) {
              tallest = math.max(
                tallest,
                type.heightOf(card, width, scaler, direction),
              );
            }
            return Column(
              key: const ValueKey<String>('guide-sheet'),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // As tall as the tallest card, or as the screen leaves.
                Flexible(
                  child: SizedBox(
                    height: tallest.ceilToDouble(),
                    child: PageView(
                      key: const ValueKey<String>('guide-cards'),
                      controller: _pages,
                      onPageChanged: (int card) => setState(() => _card = card),
                      children: <Widget>[
                        for (final GuideCard card in cards)
                          _Card(card: card, type: type),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Padding(
                  // A button's own eight, so its word starts where a card's
                  // lines do.
                  padding: const EdgeInsets.fromLTRB(
                    GuideSheet.inset - AppSpacing.sm,
                    0,
                    GuideSheet.inset - AppSpacing.sm,
                    AppSpacing.sm,
                  ),
                  child: _Foot(
                    card: _card,
                    count: cards.length,
                    onSkip: _close,
                    onNext: last ? _close : _next,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The guide's type, the app's sheets' own: a title, quiet lines, and in them
/// each control's name in the bright ink.
@immutable
final class _Type {
  const _Type({required this.title, required this.body, required this.name});

  factory _Type.of(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    // Bold text is asked for of the whole app: `Text` grants it to a style it
    // is given, and a line's own runs have to be granted it here.
    final TextStyle heavier = MediaQuery.boldTextOf(context)
        ? const TextStyle(fontWeight: FontWeight.bold)
        : const TextStyle();
    final TextStyle body = (theme.textTheme.bodyMedium ?? const TextStyle())
        .merge(heavier);
    return _Type(
      title: (theme.textTheme.titleLarge ?? const TextStyle()).merge(heavier),
      body: body,
      name: body
          .copyWith(
            color: theme.colorScheme.onSurface,
            fontWeight: FontWeight.w500,
          )
          .merge(heavier),
    );
  }

  final TextStyle title;
  final TextStyle body;
  final TextStyle name;

  /// [line] as it is drawn: its words quiet, the controls it names bright.
  TextSpan lineOf(String line) => TextSpan(
    style: body,
    children: <TextSpan>[
      for (final (String text, bool named) in GuideCard.runsOf(line))
        TextSpan(text: text, style: named ? name : null),
    ],
  );

  /// How tall [card] stands at [width], as [_Card] lays it out.
  double heightOf(
    GuideCard card,
    double width,
    TextScaler scaler,
    TextDirection direction,
  ) {
    double tall(InlineSpan span) {
      final TextPainter painter = TextPainter(
        text: span,
        textDirection: direction,
        textScaler: scaler,
      )..layout(maxWidth: width);
      final double height = painter.height;
      painter.dispose();
      return height;
    }

    double height = tall(TextSpan(text: card.title, style: title));
    height += GuideSheet.titleGap;
    for (final String line in card.lines) {
      height += tall(lineOf(line));
    }
    return height + GuideSheet.lineGap * math.max(0, card.lines.length - 1);
  }
}

/// One card: its title over its lines. It scrolls only where the screen is
/// too short for it at the reader's text size.
class _Card extends StatelessWidget {
  const _Card({required this.card, required this.type});

  final GuideCard card;
  final _Type type;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.symmetric(horizontal: GuideSheet.inset),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(header: true, child: Text(card.title, style: type.title)),
        const SizedBox(height: GuideSheet.titleGap),
        for (int i = 0; i < card.lines.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: GuideSheet.lineGap),
          Text.rich(type.lineOf(card.lines[i])),
        ],
      ],
    ),
  );
}

/// Under the cards: Skip, a mark for each card, and Next or Done.
class _Foot extends StatelessWidget {
  const _Foot({
    required this.card,
    required this.count,
    required this.onSkip,
    required this.onNext,
  });

  final int card;
  final int count;
  final VoidCallback onSkip;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final bool last = card == count - 1;
    return Row(
      children: <Widget>[
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            // Done is the way out of the last card. Skip keeps its place
            // there, unseen and untappable, so nothing in the foot moves.
            child: Visibility(
              visible: !last,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: _FootButton(
                key: const ValueKey<String>('guide-skip'),
                label: 'Skip',
                color: colors.onSurfaceVariant,
                alignment: AlignmentDirectional.centerStart,
                onPressed: onSkip,
              ),
            ),
          ),
        ),
        _Marks(card: card, count: count),
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: _FootButton(
              key: const ValueKey<String>('guide-next'),
              label: last ? 'Done' : 'Next',
              color: colors.primary,
              alignment: AlignmentDirectional.centerEnd,
              onPressed: onNext,
            ),
          ),
        ),
      ],
    );
  }
}

/// A word to press at one end of the foot, which it is set against: Skip
/// starts where a card's lines start, and Next ends where they end.
class _FootButton extends StatelessWidget {
  const _FootButton({
    required this.label,
    required this.color,
    required this.alignment,
    required this.onPressed,
    super.key,
  });

  final String label;
  final Color color;
  final AlignmentGeometry alignment;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(
      minHeight: GuideSheet.target,
      minWidth: GuideSheet.target,
    ),
    child: TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: color,
        alignment: alignment,
        minimumSize: const Size.square(GuideSheet.target),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      ),
      // One word, whole: at a text size its half of the foot cannot hold, it
      // is drawn smaller, never cut.
      child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)),
    ),
  );
}

/// Where the reader is among the cards, marked as the walk's stage bar marks
/// its page: a short accent bar for the card on screen, a dot for each other.
class _Marks extends StatelessWidget {
  const _Marks({required this.card, required this.count});

  final int card;
  final int count;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final Duration glide = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return Semantics(
      label: GuideSheet.placeOf(card, count),
      liveRegion: true,
      child: Row(
        key: const ValueKey<String>('guide-marks'),
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (int i = 0; i < count; i++)
            AnimatedContainer(
              duration: glide,
              width: i == card ? 18 : 4,
              height: 3,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: i == card
                    ? colors.primary
                    : colors.onSurfaceVariant.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
        ],
      ),
    );
  }
}
