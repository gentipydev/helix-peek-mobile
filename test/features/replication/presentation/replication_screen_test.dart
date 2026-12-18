import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:helixpeek/core/router/app_router.dart';
import 'package:helixpeek/core/theme/app_theme.dart';
import 'package:helixpeek/core/theme/app_typography.dart';
import 'package:helixpeek/features/replication/domain/replication_tour.dart';
import 'package:helixpeek/features/replication/presentation/replication_proteins.dart';
import 'package:helixpeek/features/replication/presentation/replication_scene.dart';
import 'package:helixpeek/features/replication/presentation/replication_screen.dart';
import 'package:helixpeek/features/replication/replication_routes.dart';
import 'package:helixpeek/shared/motion/timeline_controller.dart';
import 'package:helixpeek/shared/motion/transport_bar.dart';

import '../../gene_lookup/anatomy/anatomy_fixture.dart';

TimelineController controllerOf(WidgetTester tester) =>
    tester.widget<TransportBar>(find.byType(TransportBar)).controller;

Future<void> host(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  double textScale = 1,
  bool reducedMotion = false,
  EdgeInsets safeInsets = EdgeInsets.zero,
  ReplicationTour tour = ReplicationTour.full,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.analysis,
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reducedMotion,
          padding: safeInsets,
          viewPadding: safeInsets,
        ),
        child: child!,
      ),
      home: ReplicationScreen(tour: tour),
    ),
  );
  await tester.pump();
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('opens and plays locally without a catalog or a gene', (
    WidgetTester tester,
  ) async {
    await host(tester);
    expect(find.text('Replication'), findsOneWidget);
    expect(find.text('Human DNA · 200 bp'), findsOneWidget);
    expect(controllerOf(tester).isPlaying, isTrue);
    await tester.pump(const Duration(seconds: 3));
    expect(
      controllerOf(tester).t,
      closeTo(3 / ReplicationTimeline.durationSeconds, 0.001),
    );
    controllerOf(tester).pause();
    final double paused = controllerOf(tester).t;
    await tester.pump(const Duration(seconds: 2));
    expect(controllerOf(tester).t, paused);
  });

  testWidgets('its own route and old lab links open the genome animation', (
    WidgetTester tester,
  ) async {
    final GoRouter router = buildAppRouter(
      extra: <RouteBase>[...replicationRoutes],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    for (final String path in <String>[
      RoutePaths.replication,
      '/lab/replication',
      '/lab/replication/insulin',
    ]) {
      router.go(path);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final Finder screen = find.byType(ReplicationScreen);
      expect(screen, findsOneWidget, reason: path);
      expect(
        router.routeInformationProvider.value.uri.path,
        RoutePaths.replication,
      );
      // Out of the lab's shell, it still wears the walk's theme.
      expect(
        Theme.of(tester.element(screen)).scaffoldBackgroundColor,
        AppTheme.analysis.scaffoldBackgroundColor,
      );
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'seeking and stepping give the caption for each biological phase',
    (WidgetTester tester) async {
      await host(tester);
      final TimelineController c = controllerOf(tester)..reset();
      for (final ReplicationChapter stage in ReplicationChapter.values) {
        c.seek(stage.second / ReplicationTimeline.durationSeconds);
        await tester.pump();
        final Text caption = tester.widget(
          find.byKey(const ValueKey<String>('replication-caption')),
        );
        expect(caption.data, ReplicationMoment(stage.second).caption);
        expect(find.text(stage.title), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      c.reset();
      c.stepToNextPhase();
      expect(
        c.t,
        ReplicationChapter.licensing.second /
            ReplicationTimeline.durationSeconds,
      );
      c.stepToPreviousPhase();
      expect(c.t, 0);
      c.seek(1);
      c.play();
      expect(c.atEnd, isFalse);
    },
  );

  testWidgets('reduced motion opens on a still and supports phase stepping', (
    WidgetTester tester,
  ) async {
    await host(tester, reducedMotion: true);
    final TimelineController c = controllerOf(tester);
    expect(c.isPlaying, isFalse);
    expect(c.reducedMotion, isTrue);
    c.stepToNextPhase();
    await tester.pump();
    expect(c.phase?.name, ReplicationChapter.licensing.title);
  });

  testWidgets('the side scrubber seeks without scrolling the scene', (
    WidgetTester tester,
  ) async {
    await host(tester, size: const Size(320, 568));
    final TimelineController c = controllerOf(tester);
    final Finder canvas = find.byKey(
      const ValueKey<String>('replication-canvas'),
    );
    final Offset scenePosition = tester.getTopLeft(canvas);
    final Finder scrubber = find.byKey(
      const ValueKey<String>('sequence-scrubber'),
    );
    final Rect track = tester.getRect(scrubber);
    final TestGesture drag = await tester.startGesture(
      Offset(track.center.dx, track.top + 20),
    );
    await drag.moveTo(Offset(track.center.dx, track.bottom - 20));
    await tester.pump();
    expect(c.isPlaying, isFalse);
    expect(c.t, 1);
    expect(find.textContaining('212 / 212 s'), findsOneWidget);
    expect(tester.getTopLeft(canvas), scenePosition);
    await drag.moveTo(Offset(track.center.dx, track.top + 20));
    await drag.up();
    await tester.pump();
    expect(c.t, 0);
    expect(tester.getTopLeft(canvas), scenePosition);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'whole fork and close-ups share the same paused synthesis state',
    (WidgetTester tester) async {
      await host(tester);
      final TimelineController c = controllerOf(tester)
        ..pause()
        ..seek(177 / ReplicationTimeline.durationSeconds);
      await tester.pump();
      ReplicationScene scene() =>
          tester
                  .widget<CustomPaint>(
                    find.byKey(const ValueKey<String>('replication-canvas')),
                  )
                  .painter!
              as ReplicationScene;
      final ReplicationMoment moment = scene().timeline.stateAt(scene().at());
      expect(scene().followCamera, isTrue);
      await tester.tap(find.text('Whole fork'));
      await tester.pump();
      expect(scene().followCamera, isFalse);
      expect(scene().timeline.stateAt(scene().at()), moment);
      await tester.tap(find.text('Follow steps'));
      await tester.pump();
      expect(scene().followCamera, isTrue);
      expect(c.isPlaying, isFalse);
      expect(scene().timeline.stateAt(scene().at()), moment);
      await tester.tap(find.byTooltip('Hide molecule labels'));
      await tester.pump();
      expect(scene().showLabels, isFalse);
      expect(scene().timeline.stateAt(scene().at()), moment);
    },
  );

  testWidgets(
    'phone safe areas leave playback controls visible in every phase',
    (WidgetTester tester) async {
      const Size phone = Size(390, 844);
      const EdgeInsets insets = EdgeInsets.only(top: 59, bottom: 34);
      await host(tester, size: phone, safeInsets: insets);
      final TimelineController c = controllerOf(tester)..pause();
      for (final ReplicationChapter chapter in ReplicationChapter.values) {
        c.seek((chapter.second + 3) / ReplicationTimeline.durationSeconds);
        await tester.pump();
        for (final String tooltip in <String>[
          'Reset',
          'Step back',
          'Play',
          'Step forward',
          'Playback speed',
        ]) {
          final Finder control = find.byTooltip(tooltip);
          expect(
            control.hitTestable(),
            findsOneWidget,
            reason: '${chapter.title} / $tooltip',
          );
          expect(
            tester.getRect(control).bottom,
            lessThanOrEqualTo(phone.height - insets.bottom),
            reason: '${chapter.title} / $tooltip',
          );
        }
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('backgrounding pauses and resumes only active playback', (
    WidgetTester tester,
  ) async {
    await host(tester);
    final TimelineController c = controllerOf(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(c.isPlaying, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(c.isPlaying, isTrue);
    c.pause();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(c.isPlaying, isFalse);
  });

  testWidgets('the science sheet pauses and resumes the animation', (
    WidgetTester tester,
  ) async {
    await host(tester);
    await tester.tap(find.byTooltip('About this replication model'));
    await tester.pumpAndSettle();
    expect(controllerOf(tester).isPlaying, isFalse);
    expect(find.text('From an origin to two forks'), findsOneWidget);
    Navigator.of(
      tester.element(find.text('From an origin to two forks')),
    ).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(controllerOf(tester).isPlaying, isTrue);
  });

  testWidgets(
    'short, narrow and enlarged-text layouts keep controls reachable',
    (WidgetTester tester) async {
      for (final (Size size, double textScale) in <(Size, double)>[
        (const Size(320, 568), 1),
        (const Size(844, 390), 1),
        (const Size(390, 844), 2),
        (const Size(320, 568), 3.2),
      ]) {
        await host(tester, size: size, textScale: textScale);
        controllerOf(tester).pause();
        await tester.ensureVisible(find.byTooltip('Step forward'));
        await tester.pump();
        await tester.tap(find.byTooltip('Step forward'));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '$size / $textScale');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  // --- The two tours ---

  const ReplicationTour essentials = ReplicationTour.essentials;
  ReplicationTour tourOf(WidgetTester tester) =>
      (controllerOf(tester).timeline as ReplicationTimeline).tour;
  double modelOf(WidgetTester tester) => ReplicationMoment(
    controllerOf(tester).t * tourOf(tester).seconds,
    tourOf(tester),
  ).frame.seconds;
  String captionOf(WidgetTester tester) => tester
      .widget<Text>(find.byKey(const ValueKey<String>('replication-caption')))
      .data!;
  final Finder canvas = find.byKey(
    const ValueKey<String>('replication-canvas'),
  );
  final Finder card = find.byKey(
    const ValueKey<String>('replication-protein'),
  );
  final Finder recap = find.byKey(const ValueKey<String>('replication-recap'));

  /// The scene's layout as the screen has it now.
  SceneLayout layoutOf(WidgetTester tester) => SceneLayout.at(
    ReplicationMoment(
      controllerOf(tester).t * tourOf(tester).seconds,
      tourOf(tester),
    ),
    tester.getSize(canvas),
  );

  testWidgets('it opens on the essentials tour, saying what replication is', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.analysis, home: const ReplicationScreen()),
    );
    await tester.pump();
    expect(tourOf(tester), essentials);
    expect(controllerOf(tester).isPlaying, isTrue);
    expect(find.text('Essentials'), findsOneWidget);
    expect(find.text('Full detail'), findsOneWidget);
    // Plain words first, with no protein named on the scene or under it.
    expect(captionOf(tester), const ReplicationMoment(0, essentials).caption);
    expect(find.text('One DNA becomes two'), findsOneWidget);
    final SceneLayout opening = layoutOf(tester);
    expect(
      <String>[for (final label in opening.stage.labels) label.text],
      unorderedEquals(<String>[
        'Parental DNA',
        'Copy 1',
        'Copy 2',
        'New strand',
        'Old strand',
      ]),
    );
    await tester.pump(const Duration(seconds: 3));
    expect(controllerOf(tester).t, closeTo(3 / essentials.seconds, 0.001));
    controllerOf(tester).pause();
  });

  testWidgets('every stop of the essentials tour has its caption and name', (
    WidgetTester tester,
  ) async {
    await host(tester, tour: essentials);
    final TimelineController c = controllerOf(tester)..pause();
    final TextStyle style = AppTheme.analysis.textTheme.bodyMedium!;
    expect(style.fontFamily, AppTypography.sansFamily);
    for (final TourStop stop in essentials.stops) {
      c.seek(stop.second / essentials.seconds);
      await tester.pump();
      expect(
        captionOf(tester),
        ReplicationMoment(stop.second, essentials).caption,
      );
      expect(find.text(stop.title), findsOneWidget);
      // Two lines at the most on a phone, so the scene never gives way.
      final TextPainter painter = TextPainter(
        text: TextSpan(text: captionOf(tester), style: style),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 350);
      expect(
        painter.computeLineMetrics().length,
        lessThanOrEqualTo(2),
        reason: stop.key,
      );
      painter.dispose();
      expect(tester.takeException(), isNull);
    }
    // The scrubber counts this tour's seconds.
    c.seek(1);
    await tester.pump();
    expect(c.t, 1);
  });

  testWidgets('the other tour is a tap away, at the same moment of the model', (
    WidgetTester tester,
  ) async {
    await host(tester, tour: essentials);
    // Mid-way through the leading strand, playing.
    controllerOf(tester).seek(34 / essentials.seconds);
    await tester.pump();
    final double model = modelOf(tester);
    await tester.tap(find.text('Full detail'));
    await tester.pump();
    expect(tourOf(tester), ReplicationTour.full);
    expect(modelOf(tester), closeTo(model, 1e-3));
    expect(controllerOf(tester).isPlaying, isTrue);
    // Wherever in the full tour that moment is: here, Pol δ taking over
    // on the other strand, which the essentials tour looks away from.
    expect(
      controllerOf(tester).phase?.name,
      ReplicationMoment(ReplicationTour.full.secondAt(model)).stop.title,
    );
    expect(tester.takeException(), isNull);

    // Paused in the full tour where the essentials tour shows nothing: back
    // on the next thing it does show, still paused.
    controllerOf(tester)
      ..pause()
      ..seek(140 / ReplicationTimeline.durationSeconds);
    await tester.pump();
    await tester.tap(find.text('Essentials'));
    await tester.pump();
    expect(tourOf(tester), essentials);
    expect(controllerOf(tester).isPlaying, isFalse);
    expect(find.text('Lagging strand'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // The speed chosen goes with the reader.
    controllerOf(tester).speed = 2;
    await tester.tap(find.text('Full detail'));
    await tester.pump();
    expect(controllerOf(tester).speed, 2);
  });

  testWidgets('a tap on a protein holds the frame and says what it is; a tap '
      'elsewhere plays on', (WidgetTester tester) async {
    await host(tester, tour: essentials);
    // On the helicase, playing.
    controllerOf(tester).seek(10 / essentials.seconds);
    await tester.pump();
    expect(controllerOf(tester).isPlaying, isTrue);
    final Offset corner = tester.getTopLeft(canvas);
    ProteinHit proteinOf(ProteinKind kind) => layoutOf(
      tester,
    ).proteins.firstWhere((ProteinHit hit) => hit.protein == kind);

    await tester.tapAt(corner + proteinOf(ProteinKind.helicase).bounds.center);
    await tester.pump();
    expect(controllerOf(tester).isPlaying, isFalse);
    expect(card, findsOneWidget);
    expect(
      find.descendant(of: card, matching: find.text('CMG helicase')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.text(ProteinKind.helicase.role),
      ),
      findsOneWidget,
    );
    final double held = controllerOf(tester).t;
    await tester.pump(const Duration(seconds: 1));
    expect(controllerOf(tester).t, held);

    // Another protein: its card, and the frame still held.
    await tester.tapAt(corner + proteinOf(ProteinKind.polEpsilon).bounds.center);
    await tester.pump();
    expect(find.descendant(of: card, matching: find.text('Pol ε')), findsOne);
    expect(controllerOf(tester).t, held);

    // Elsewhere: the card goes and the tour plays on.
    final SceneLayout layout = layoutOf(tester);
    final Offset empty = <Offset>[
      for (double x = 10; x < layout.size.width; x += 20)
        for (double y = 10; y < layout.size.height; y += 20)
          if (layout.proteinAt(Offset(x, y)) == null) Offset(x, y),
    ].first;
    await tester.tapAt(corner + empty);
    await tester.pump();
    expect(card, findsNothing);
    expect(controllerOf(tester).isPlaying, isTrue);

    // Paused by the reader first: a tap elsewhere leaves it paused.
    controllerOf(tester).pause();
    await tester.pump();
    await tester.tapAt(corner + proteinOf(ProteinKind.helicase).bounds.center);
    await tester.pump();
    expect(card, findsOneWidget);
    await tester.tapAt(corner + empty);
    await tester.pump();
    expect(card, findsNothing);
    expect(controllerOf(tester).isPlaying, isFalse);

    // The card belongs to its frame: playing on puts it away.
    await tester.tapAt(corner + proteinOf(ProteinKind.helicase).bounds.center);
    await tester.pump();
    expect(card, findsOneWidget);
    controllerOf(tester).play();
    await tester.pump();
    expect(card, findsNothing);
    controllerOf(tester).pause();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the last frame sums the tour up, with Replay and the other '
      'tour', (WidgetTester tester) async {
    await host(tester, tour: essentials);
    expect(recap, findsNothing);
    controllerOf(tester).seek(1);
    await tester.pump();
    expect(recap, findsOneWidget);
    expect(
      find.text('Each copy keeps one old strand and gains one new strand.'),
      findsOneWidget,
    );
    final Finder replay = find.widgetWithText(FilledButton, 'Replay');
    final Finder fullDetail = find.widgetWithText(OutlinedButton, 'Full detail');
    expect(replay, findsOneWidget);
    expect(fullDetail, findsOneWidget);
    // Over the scene, and leaving most of it in sight.
    expect(
      tester.getRect(canvas).contains(tester.getRect(recap).topLeft),
      isTrue,
    );
    expect(
      tester.getSize(recap).height,
      lessThan(tester.getSize(canvas).height * 0.4),
    );
    for (final Finder button in <Finder>[replay, fullDetail]) {
      expect(tester.getSize(button).height, greaterThanOrEqualTo(44));
    }

    await tester.tap(replay);
    await tester.pump();
    expect(recap, findsNothing);
    expect(tourOf(tester), essentials);
    expect(controllerOf(tester).t, lessThan(0.01));
    expect(controllerOf(tester).isPlaying, isTrue);

    controllerOf(tester).seek(1);
    await tester.pump();
    await tester.tap(fullDetail);
    await tester.pump();
    expect(recap, findsNothing);
    expect(tourOf(tester), ReplicationTour.full);
    expect(controllerOf(tester).t, lessThan(0.01));
    expect(controllerOf(tester).isPlaying, isTrue);

    // The full tour's last frame offers the short one.
    controllerOf(tester).seek(1);
    await tester.pump();
    expect(recap, findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Essentials'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion steps the essentials tour to its recap', (
    WidgetTester tester,
  ) async {
    await host(tester, tour: essentials, reducedMotion: true);
    expect(controllerOf(tester).isPlaying, isFalse);
    expect(controllerOf(tester).t, 0);
    for (final TourStop stop in essentials.stops.skip(1)) {
      await tester.tap(find.byTooltip('Step forward'));
      await tester.pump();
      expect(controllerOf(tester).phase?.name, stop.title);
      expect(controllerOf(tester).isPlaying, isFalse);
      expect(recap, findsNothing);
    }
    await tester.tap(find.byTooltip('Step forward'));
    await tester.pump();
    expect(recap, findsOneWidget);
    // A protein can still be asked about, and nothing starts to play.
    await tester.tap(find.widgetWithText(FilledButton, 'Replay'));
    await tester.pump();
    expect(controllerOf(tester).t, 0);
    expect(controllerOf(tester).isPlaying, isFalse);
    await tester.tapAt(
      tester.getTopLeft(canvas) +
          layoutOf(tester).proteins
              .firstWhere(
                (ProteinHit hit) => hit.protein == ProteinKind.helicase,
              )
              .bounds
              .center,
    );
    await tester.pump();
    expect(card, findsOneWidget);
    await tester.tapAt(tester.getTopLeft(canvas) + const Offset(4, 4));
    await tester.pump();
    expect(card, findsNothing);
    expect(controllerOf(tester).isPlaying, isFalse);
    // The other tour opens still, too.
    await tester.tap(find.text('Full detail'));
    await tester.pump();
    expect(tourOf(tester), ReplicationTour.full);
    expect(controllerOf(tester).isPlaying, isFalse);
    expect(controllerOf(tester).reducedMotion, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('short, narrow and enlarged-text layouts hold both tours, a '
      'protein\'s card and the recap', (WidgetTester tester) async {
    for (final ReplicationTour tour in ReplicationTour.values) {
      for (final (Size size, double textScale) in <(Size, double)>[
        (const Size(320, 568), 1),
        (const Size(844, 390), 1),
        (const Size(390, 844), 2),
        (const Size(320, 568), 3.2),
      ]) {
        final String at = '${tour.name} $size ×$textScale';
        await host(tester, size: size, textScale: textScale, tour: tour);
        controllerOf(tester)
          ..pause()
          ..seek(10 / tour.seconds);
        await tester.pump();
        expect(tester.takeException(), isNull, reason: at);
        // Both tours' names and the camera's switch are whole and in reach.
        for (final String name in <String>[
          'Essentials',
          'Full detail',
          'Whole fork',
        ]) {
          final Finder text = find.text(name);
          await tester.ensureVisible(text);
          await tester.pump();
          expect(text.hitTestable(), findsOneWidget, reason: '$at $name');
          final RenderParagraph words = tester.renderObject(text);
          expect(words.didExceedMaxLines, isFalse, reason: '$at $name');
        }
        // A protein's card.
        await tester.ensureVisible(canvas);
        await tester.pump();
        final List<ProteinHit> proteins = layoutOf(tester).proteins;
        if (proteins.isNotEmpty) {
          await tester.tapAt(
            tester.getTopLeft(canvas) + proteins.first.bounds.center,
            // The scene may be partly scrolled under the bar here.
            buttons: kPrimaryButton,
          );
          await tester.pump();
        }
        expect(tester.takeException(), isNull, reason: '$at card');
        // The recap, with both its buttons in reach.
        controllerOf(tester).seek(1);
        await tester.pump();
        expect(recap, findsOneWidget, reason: at);
        expect(tester.takeException(), isNull, reason: '$at recap');
        final Finder replay = find.widgetWithText(FilledButton, 'Replay');
        await tester.ensureVisible(replay);
        await tester.pump();
        await tester.tap(replay);
        await tester.pump();
        expect(controllerOf(tester).t, lessThan(0.01), reason: at);
        expect(tester.takeException(), isNull, reason: at);
        controllerOf(tester).pause();
        await tester.pumpWidget(const SizedBox.shrink());
      }
    }
  });

  testWidgets('phone safe areas leave the essentials tour its controls', (
    WidgetTester tester,
  ) async {
    const Size phone = Size(390, 844);
    const EdgeInsets insets = EdgeInsets.only(top: 59, bottom: 34);
    await host(tester, size: phone, safeInsets: insets, tour: essentials);
    final TimelineController c = controllerOf(tester)..pause();
    for (final TourStop stop in essentials.stops) {
      c.seek((stop.second + 3) / essentials.seconds);
      await tester.pump();
      for (final String tooltip in <String>[
        'Reset',
        'Step back',
        'Play',
        'Step forward',
        'Playback speed',
      ]) {
        final Finder control = find.byTooltip(tooltip);
        expect(
          control.hitTestable(),
          findsOneWidget,
          reason: '${stop.key} / $tooltip',
        );
        expect(
          tester.getRect(control).bottom,
          lessThanOrEqualTo(phone.height - insets.bottom),
          reason: '${stop.key} / $tooltip',
        );
      }
      // Nothing to scroll: the scene, its key, the caption and the player
      // fit the phone.
      final ScrollableState scroll = tester.state(
        find.descendant(
          of: find.byKey(const ValueKey<String>('replication-scroll')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(scroll.position.maxScrollExtent, 0, reason: stop.key);
      expect(tester.takeException(), isNull);
    }
  });
}
