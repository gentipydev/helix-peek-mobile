import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:helixpeek/core/theme/app_theme.dart';
import 'package:helixpeek/features/home/presentation/guide/guide_cards.dart';
import 'package:helixpeek/features/home/presentation/guide/guide_sheet.dart';

import '../gene_lookup/anatomy/anatomy_fixture.dart';

/// The guide's sheet: its cards turned by Next and by a swipe, put away at
/// any of them, one height throughout, and whole at any text size.

const Key _sheet = ValueKey<String>('guide-sheet');
const Key _cards = ValueKey<String>('guide-cards');
const Key _skip = ValueKey<String>('guide-skip');
const Key _next = ValueKey<String>('guide-next');
const Key _marks = ValueKey<String>('guide-marks');

/// A page with a button that opens the guide over it, as home does.
Future<void> host(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  double textScale = 1,
  bool reducedMotion = false,
}) async {
  // The view itself, so that `MediaQuery` is the phone's size too: a
  // surface size alone reaches the canvas and not the query.
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.analysis,
      // Here, so that the sheet's own route is given it too.
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reducedMotion,
        ),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => Align(
            alignment: Alignment.topCenter,
            child: TextButton(
              onPressed: () => showGuide(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> open(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  double textScale = 1,
  bool reducedMotion = false,
}) async {
  await host(
    tester,
    size: size,
    textScale: textScale,
    reducedMotion: reducedMotion,
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// The card on screen, by its title.
int cardOnScreen(WidgetTester tester) {
  final List<int> shown = <int>[
    for (int i = 0; i < guideCards.length; i++)
      if (find.text(guideCards[i].title).evaluate().isNotEmpty) i,
  ];
  expect(shown, hasLength(1), reason: 'one card across the sheet at a time');
  return shown.single;
}

/// The scroll view of the card on screen: down the card, where the pager's
/// own runs across it.
ScrollableState cardScroll(WidgetTester tester) =>
    tester.state<ScrollableState>(
      find.descendant(
        of: find.byKey(_cards),
        matching: find.byWidgetPredicate(
          (Widget w) =>
              w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      ),
    );

double pageOf(WidgetTester tester) =>
    tester.widget<PageView>(find.byKey(_cards)).controller!.page!;

String labelOf(WidgetTester tester, Key button) => tester
    .widget<Text>(
      find.descendant(of: find.byKey(button), matching: find.byType(Text)),
    )
    .data!;

void main() {
  setUpAll(loadAppFonts);

  testWidgets('opens on its first card, and Next goes through every card', (
    WidgetTester tester,
  ) async {
    await open(tester);
    for (int card = 0; card < guideCards.length; card++) {
      expect(cardOnScreen(tester), card);
      expect(
        find.bySemanticsLabel(GuideSheet.placeOf(card, guideCards.length)),
        findsOneWidget,
      );
      for (final String line in guideCards[card].lines) {
        expect(find.text(GuideCard.plain(line), findRichText: true), findsOne);
      }
      final bool last = card == guideCards.length - 1;
      expect(labelOf(tester, _next), last ? 'Done' : 'Next');
      // Skip is offered on every card but the last, whose way out is Done.
      expect(find.byKey(_skip).hitTestable(), last ? findsNothing : findsOne);
      if (!last) {
        await tester.tap(find.byKey(_next));
        await tester.pumpAndSettle();
      }
    }
    await tester.tap(find.byKey(_next));
    await tester.pumpAndSettle();
    expect(find.byType(GuideSheet), findsNothing);
  });

  testWidgets('a swipe turns the card, either way', (
    WidgetTester tester,
  ) async {
    await open(tester);
    await tester.drag(find.byKey(_cards), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(cardOnScreen(tester), 1);
    await tester.drag(find.byKey(_cards), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(cardOnScreen(tester), 2);
    await tester.drag(find.byKey(_cards), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(cardOnScreen(tester), 1);
    // Nothing before the first card.
    await tester.drag(find.byKey(_cards), const Offset(300, 0));
    await tester.pumpAndSettle();
    await tester.drag(find.byKey(_cards), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(cardOnScreen(tester), 0);
  });

  testWidgets('Skip puts it away, from a card in the middle too', (
    WidgetTester tester,
  ) async {
    await open(tester);
    await tester.tap(find.byKey(_skip));
    await tester.pumpAndSettle();
    expect(find.byType(GuideSheet), findsNothing);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // Opened again, it is on its first card again.
    expect(cardOnScreen(tester), 0);
    await tester.tap(find.byKey(_next));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_skip));
    await tester.pumpAndSettle();
    expect(find.byType(GuideSheet), findsNothing);
  });

  testWidgets('a tap outside it, Back and a drag down put it away', (
    WidgetTester tester,
  ) async {
    await open(tester);
    await tester.tapAt(const Offset(20, 120));
    await tester.pumpAndSettle();
    expect(find.byType(GuideSheet), findsNothing);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(GuideSheet), findsNothing);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.fling(find.byKey(_marks), const Offset(0, 300), 1500);
    await tester.pumpAndSettle();
    expect(find.byType(GuideSheet), findsNothing);
  });

  testWidgets('the sheet is one height on every card, and no card scrolls '
      'where the screen holds it', (WidgetTester tester) async {
    for (final Size size in const <Size>[
      Size(320, 568),
      Size(375, 667),
      Size(390, 844),
      Size(440, 956),
    ]) {
      await open(tester, size: size);
      final double height = tester.getSize(find.byKey(_sheet)).height;
      double tallest = 0;
      for (int card = 0; card < guideCards.length; card++) {
        expect(
          tester.getSize(find.byKey(_sheet)).height,
          height,
          reason: '$size, card $card',
        );
        final ScrollableState page = cardScroll(tester);
        expect(
          page.position.maxScrollExtent,
          0,
          reason: '$size, card $card scrolls',
        );
        // What the card itself needs, whatever it is given.
        final double needs = tester
            .getSize(
              find.descendant(
                of: find.byWidget(page.widget),
                matching: find.byType(Column),
              ),
            )
            .height;
        tallest = needs > tallest ? needs : tallest;
        if (card < guideCards.length - 1) {
          await tester.tap(find.byKey(_next));
          await tester.pumpAndSettle();
        }
      }
      // Held at the tallest card, to the point: no taller than that.
      expect(
        tester.getSize(find.byKey(_cards)).height,
        tallest.ceilToDouble(),
        reason: '$size',
      );
      expect(tester.takeException(), isNull, reason: '$size');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a control the guide names is in the bright ink, the words '
      'round it in the quiet', (WidgetTester tester) async {
    await open(tester);
    final ThemeData theme = AppTheme.analysis;
    final String line = guideCards.first.lines.first;
    final RichText drawn = tester.widget<RichText>(
      find.text(GuideCard.plain(line), findRichText: true),
    );
    final Map<String, Color?> inks = <String, Color?>{};
    drawn.text.visitChildren((InlineSpan span) {
      if (span is TextSpan && span.text != null) {
        // A run with no style of its own is drawn in its line's.
        inks[span.text!] = (span.style ?? drawn.text.style)?.color;
      }
      return true;
    });
    final List<String> names = GuideCard.namesIn(line);
    expect(names, isNotEmpty);
    for (final (String text, bool named) in GuideCard.runsOf(line)) {
      expect(
        inks[text],
        named
            ? theme.colorScheme.onSurface
            : theme.colorScheme.onSurfaceVariant,
        reason: text,
      );
    }
    expect(
      theme.colorScheme.onSurface,
      isNot(theme.colorScheme.onSurfaceVariant),
    );
  });

  testWidgets('every control is a tap target, and its word starts where a '
      'card’s lines do', (WidgetTester tester) async {
    await open(tester);
    for (final Key button in <Key>[_skip, _next]) {
      final Size size = tester.getSize(find.byKey(button));
      expect(size.width, greaterThanOrEqualTo(GuideSheet.target));
      expect(size.height, greaterThanOrEqualTo(GuideSheet.target));
    }
    final double lines = tester
        .getTopLeft(find.text(guideCards.first.title))
        .dx;
    expect(lines, GuideSheet.inset);
    expect(
      tester
          .getTopLeft(
            find.descendant(of: find.byKey(_skip), matching: find.text('Skip')),
          )
          .dx,
      lines,
    );
    // And Next ends where they end.
    expect(
      tester
          .getBottomRight(
            find.descendant(of: find.byKey(_next), matching: find.text('Next')),
          )
          .dx,
      390 - GuideSheet.inset,
    );
  });

  group('reduced motion', () {
    testWidgets('the sheet is there at once, and Next shows the next card at '
        'once', (WidgetTester tester) async {
      await host(tester, reducedMotion: true);
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump();
      final double top = tester.getTopLeft(find.byKey(_sheet)).dy;
      await tester.pump(const Duration(seconds: 1));
      expect(tester.getTopLeft(find.byKey(_sheet)).dy, top);

      await tester.tap(find.byKey(_next));
      await tester.pump();
      expect(pageOf(tester), 1);
      expect(cardOnScreen(tester), 1);
    });

    testWidgets('with motion, Next brings the next card across', (
      WidgetTester tester,
    ) async {
      await open(tester);
      await tester.tap(find.byKey(_next));
      await tester.pump();
      await tester.pump(GuideSheet.turn ~/ 2);
      expect(pageOf(tester), allOf(greaterThan(0), lessThan(1)));
      await tester.pumpAndSettle();
      expect(pageOf(tester), 1);
    });
  });

  group('large text', () {
    for (final (Size size, double textScale) in const <(Size, double)>[
      (Size(390, 844), 2),
      (Size(320, 568), 2),
      (Size(320, 568), 3.2),
      (Size(844, 390), 1),
    ]) {
      testWidgets('at $textScale× on ${size.width.toInt()}×'
          '${size.height.toInt()} nothing overflows and every card can be '
          'read and left', (WidgetTester tester) async {
        await open(tester, size: size, textScale: textScale);
        expect(tester.takeException(), isNull);
        // Never more than four fifths of the screen, the app's sheets' own.
        expect(
          tester.getSize(find.byKey(_sheet)).height,
          lessThanOrEqualTo(size.height * 0.8),
        );
        for (int card = 0; card < guideCards.length; card++) {
          expect(cardOnScreen(tester), card);
          // Its last line can be read to its end, by scrolling where the
          // card is taller than the screen leaves it.
          final ScrollPosition down = cardScroll(tester).position;
          if (down.maxScrollExtent > 0) {
            await tester.drag(find.byKey(_cards), const Offset(0, -80));
            await tester.pump();
            expect(down.pixels, greaterThan(0), reason: 'card $card');
            down.jumpTo(down.maxScrollExtent);
            await tester.pump();
          }
          expect(
            tester
                .getRect(
                  find.text(
                    GuideCard.plain(guideCards[card].lines.last),
                    findRichText: true,
                  ),
                )
                .bottom,
            lessThanOrEqualTo(tester.getRect(find.byKey(_cards)).bottom + 0.5),
            reason: 'card $card',
          );
          expect(find.byKey(_next).hitTestable(), findsOne);
          expect(
            tester.getSize(find.byKey(_next)).height,
            greaterThanOrEqualTo(GuideSheet.target),
          );
          expect(tester.takeException(), isNull, reason: 'card $card');
          await tester.tap(find.byKey(_next));
          await tester.pumpAndSettle();
        }
        expect(find.byType(GuideSheet), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a card taller than the screen leaves it scrolls, and the '
        'sheet stays one height', (WidgetTester tester) async {
      const Size size = Size(320, 568);
      await open(tester, size: size, textScale: 3.2);
      final double height = tester.getSize(find.byKey(_sheet)).height;
      bool scrolled = false;
      for (int card = 0; card < guideCards.length; card++) {
        expect(tester.getSize(find.byKey(_sheet)).height, height);
        final ScrollableState page = cardScroll(tester);
        scrolled = scrolled || page.position.maxScrollExtent > 0;
        if (card < guideCards.length - 1) {
          await tester.tap(find.byKey(_next));
          await tester.pumpAndSettle();
        }
      }
      expect(scrolled, isTrue);
    });
  });
}
