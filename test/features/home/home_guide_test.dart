import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:helixpeek/app.dart';
import 'package:helixpeek/core/theme/app_spacing.dart';
import 'package:helixpeek/core/theme/app_theme.dart';
import 'package:helixpeek/features/home/data/guide_seen.dart';
import 'package:helixpeek/features/home/presentation/guide/guide_cards.dart';
import 'package:helixpeek/features/home/presentation/guide/guide_sheet.dart';
import 'package:helixpeek/features/home/presentation/screens/home_screen.dart';
import 'package:helixpeek/features/home/presentation/widgets/dna_helix.dart';
import 'package:helixpeek/features/home/presentation/widgets/how_to_use.dart';
import 'package:helixpeek/features/home/presentation/widgets/protein_analyses_cta.dart';

import '../gene_lookup/anatomy/anatomy_fixture.dart';

/// Home and the guide: opened by home itself once an install, on its first
/// launch, and from "How to use" whenever it is asked for.

void main() {
  late Directory folder;

  setUpAll(loadAppFonts);
  setUp(() => folder = Directory.systemTemp.createTempSync('home_guide_test'));
  tearDown(() => folder.deleteSync(recursive: true));

  /// This install's mark, with its answer already in: read where a file can
  /// be, outside the test's own clock, as the app has read it by the time
  /// home is drawn.
  Future<GuideSeen> storeOf(WidgetTester tester, {bool shown = false}) async {
    final GuideSeen seen = GuideSeen(directory: folder);
    await tester.runAsync(() async {
      if (shown) {
        await seen.mark();
      }
      await seen.read();
    });
    return seen;
  }

  /// The frames the guide takes to open or to close. Home's helix never
  /// rests, so nothing here settles.
  Future<void> frames(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Widget provided(GuideSeen? seen, Widget app) => seen == null
      ? app
      : RepositoryProvider<GuideSeen>.value(value: seen, child: app);

  Future<void> pumpHome(WidgetTester tester, {GuideSeen? seen}) async {
    await tester.pumpWidget(
      provided(seen, const MaterialApp(home: HomeScreen())),
    );
    await frames(tester);
  }

  group('a first launch', () {
    testWidgets('opens the guide over home, on its first card, and marks it '
        'as shown', (WidgetTester tester) async {
      final GuideSeen seen = await storeOf(tester);
      expect(seen.known, isFalse);
      await pumpHome(tester, seen: seen);

      expect(find.byType(GuideSheet), findsOneWidget);
      expect(find.text(guideCards.first.title), findsOneWidget);
      // Over home, which is still there under it.
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(DnaHelix), findsOneWidget);
      expect(seen.known, isTrue);
    });

    testWidgets('it opens in home’s own theme, as the app’s sheets '
        'are drawn', (WidgetTester tester) async {
      final GuideSeen seen = await storeOf(tester);
      // Inside the cool theme the app began on: home brings its own.
      await tester.pumpWidget(
        provided(
          seen,
          MaterialApp(theme: AppTheme.dark, home: const HomeScreen()),
        ),
      );
      await frames(tester);
      final ThemeData worn = Theme.of(tester.element(find.byType(GuideSheet)));
      expect(worn.colorScheme.surface, AppTheme.home.colorScheme.surface);
      expect(worn.bottomSheetTheme, AppTheme.home.bottomSheetTheme);
    });

    testWidgets('once put away, it does not open by itself again', (
      WidgetTester tester,
    ) async {
      final GuideSeen seen = await storeOf(tester);
      await pumpHome(tester, seen: seen);
      await tester.tap(find.byKey(const ValueKey<String>('guide-skip')));
      await frames(tester);
      expect(find.byType(GuideSheet), findsNothing);

      // Home drawn again in this run, and then by the next run.
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpHome(tester, seen: seen);
      expect(find.byType(GuideSheet), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(seen.mark);
      await pumpHome(tester, seen: await storeOf(tester));
      expect(find.byType(GuideSheet), findsNothing);
    });

    testWidgets('left open when the app is closed, it still counts as shown', (
      WidgetTester tester,
    ) async {
      final GuideSeen seen = await storeOf(tester);
      await pumpHome(tester, seen: seen);
      expect(find.byType(GuideSheet), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpHome(tester, seen: seen);
      expect(find.byType(GuideSheet), findsNothing);
    });

    testWidgets('in the app itself it opens over home', (
      WidgetTester tester,
    ) async {
      final GuideSeen seen = await storeOf(tester);
      await tester.pumpWidget(provided(seen, const HelixPeekApp()));
      await frames(tester);
      expect(find.byType(GuideSheet), findsOneWidget);
      expect(find.byType(HomeScreen), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('guide-skip')));
      await frames(tester);
      expect(find.byType(GuideSheet), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('under another page, home opens nothing and marks nothing', (
      WidgetTester tester,
    ) async {
      final GuideSeen seen = await storeOf(tester);
      await tester.pumpWidget(
        provided(
          seen,
          MaterialApp(
            home: const HomeScreen(),
            // Both from the start: home, and a page over it.
            initialRoute: '/over',
            routes: <String, WidgetBuilder>{
              '/over': (BuildContext context) =>
                  const Scaffold(body: Text('over home')),
            },
          ),
        ),
      );
      await frames(tester);
      expect(find.text('over home'), findsOneWidget);
      expect(find.byType(GuideSheet), findsNothing);
      expect(seen.known, isFalse);

      // Back on home, nothing opens under the reader: the next launch does.
      Navigator.of(tester.element(find.text('over home'))).pop();
      await frames(tester);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(GuideSheet), findsNothing);
      expect(seen.known, isFalse);
    });
  });

  group('otherwise home opens nothing by itself', () {
    testWidgets('where the guide has been shown', (WidgetTester tester) async {
      await pumpHome(tester, seen: await storeOf(tester, shown: true));
      expect(find.byType(GuideSheet), findsNothing);
    });

    testWidgets('where nothing provides the mark, as the router’s tests '
        'pump it', (WidgetTester tester) async {
      await pumpHome(tester);
      expect(find.byType(GuideSheet), findsNothing);
    });
  });

  group('How to use', () {
    testWidgets('opens the guide on its first card, shown before or not', (
      WidgetTester tester,
    ) async {
      for (final GuideSeen? seen in <GuideSeen?>[
        null,
        await storeOf(tester, shown: true),
      ]) {
        await pumpHome(tester, seen: seen);
        expect(find.byType(GuideSheet), findsNothing);
        await tester.tap(find.text(HowToUse.label));
        await frames(tester);
        expect(find.byType(GuideSheet), findsOneWidget);
        expect(find.text(guideCards.first.title), findsOneWidget);

        // Put away and asked for again, it is on its first card again.
        await tester.tap(find.byKey(const ValueKey<String>('guide-next')));
        await frames(tester);
        expect(find.text(guideCards[1].title), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey<String>('guide-skip')));
        await frames(tester);
        expect(find.byType(GuideSheet), findsNothing);
        await tester.tap(find.text(HowToUse.label));
        await frames(tester);
        expect(find.text(guideCards.first.title), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('is under the rows, in the quiet ink, and not one of them', (
      WidgetTester tester,
    ) async {
      await pumpHome(tester);
      expect(HowToUse.label, 'How to use');
      final Finder entry = find.byType(HowToUse);
      expect(entry, findsOneWidget);
      expect(
        find.ancestor(
          of: find.text(HowToUse.label),
          matching: find.byType(ProteinAnalysesCta),
        ),
        findsNothing,
      );
      for (final Element row in find.byType(ProteinAnalysesCta).evaluate()) {
        expect(
          tester.getRect(find.byWidget(row.widget)).bottom,
          lessThanOrEqualTo(tester.getRect(entry).top),
        );
      }
      // The rows are in the accent: this is quieter than they are.
      final ThemeData theme = AppTheme.home;
      expect(
        DefaultTextStyle.of(tester.element(find.text(HowToUse.label)))
            .style
            .color,
        theme.colorScheme.onSurfaceVariant,
      );
      expect(
        tester
            .widget<Text>(find.text(ProteinAnalysesCta.defaultLabel))
            .style
            ?.color,
        theme.colorScheme.primary,
      );
      // No chevron: it opens a sheet over this page, not another page.
      expect(
        find.descendant(of: entry, matching: find.byType(Icon)),
        findsNothing,
      );
      expect(tester.getSize(entry).height, greaterThanOrEqualTo(48));
    });
  });

  group('home’s column', () {
    Future<void> pumpAt(
      WidgetTester tester,
      Size size,
      double textScale,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const HomeScreen(),
        ),
      );
      await tester.pump();
    }

    ScrollPosition columnOf(WidgetTester tester) => tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byType(HomeScreen),
            matching: find.byType(Scrollable),
          ),
        )
        .position;

    testWidgets('fills the screen where it fits, the helix taking what the '
        'rest leaves', (WidgetTester tester) async {
      for (final Size size in const <Size>[
        Size(360, 640),
        Size(375, 667),
        Size(390, 844),
        Size(440, 956),
      ]) {
        await pumpAt(tester, size, 1);
        expect(tester.takeException(), isNull, reason: '$size');
        expect(columnOf(tester).maxScrollExtent, 0, reason: '$size');
        // The helix from the screen's padding down, and the last entry that
        // padding and the column's own eight off the foot: nothing between.
        expect(
          tester.getRect(find.byType(DnaHelix)).top,
          AppSpacing.screenPadding,
          reason: '$size',
        );
        expect(
          tester.getSize(find.byType(DnaHelix)).height,
          greaterThan(0),
          reason: '$size',
        );
        expect(
          tester.getRect(find.byType(HowToUse)).bottom,
          size.height - AppSpacing.screenPadding - AppSpacing.sm,
          reason: '$size',
        );
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('scrolls, and never overflows, where it does not fit', (
      WidgetTester tester,
    ) async {
      int scrolled = 0;
      for (final Size size in const <Size>[
        Size(320, 568),
        Size(360, 640),
        Size(375, 667),
        Size(390, 844),
      ]) {
        for (final double textScale in const <double>[1, 1.3, 2, 3.2]) {
          final String at = '$size at $textScale';
          await pumpAt(tester, size, textScale);
          expect(tester.takeException(), isNull, reason: at);
          final ScrollPosition column = columnOf(tester);
          if (column.maxScrollExtent > 0) {
            scrolled++;
            column.jumpTo(column.maxScrollExtent);
            await tester.pump();
          }
          // Every entry can be reached and pressed, the last one too.
          expect(find.byType(HowToUse).hitTestable(), findsOne, reason: at);
          await tester.tap(find.byType(HowToUse));
          await frames(tester);
          expect(find.byType(GuideSheet), findsOneWidget, reason: at);
          expect(tester.takeException(), isNull, reason: at);
          await tester.pumpWidget(const SizedBox.shrink());
        }
      }
      expect(scrolled, greaterThan(0), reason: 'some of these do not fit');
    });
  });
}
