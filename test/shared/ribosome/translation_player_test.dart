import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:helixpeek/core/biology/gene_record.dart';
import 'package:helixpeek/core/theme/app_theme.dart';
import 'package:helixpeek/features/gene_lookup/data/models/gene_record_dto.dart';
import 'package:helixpeek/shared/anatomy/sequence_scrubber.dart';
import 'package:helixpeek/shared/format.dart';
import 'package:helixpeek/shared/motion/timeline_controller.dart';
import 'package:helixpeek/shared/motion/transport_bar.dart';
import 'package:helixpeek/shared/ribosome/caption_generator.dart';
import 'package:helixpeek/shared/ribosome/director.dart';
import 'package:helixpeek/shared/ribosome/translation_painter.dart';
import 'package:helixpeek/shared/ribosome/translation_player.dart';
import 'package:helixpeek/shared/ribosome/translation_timeline.dart';

import '../../support/test_catalog.dart';

GeneRecord _gene(String gene) => GeneRecordDto.fromJson(
  jsonDecode(File('test/fixtures/mock/gene_$gene.json').readAsStringSync())
      as Map<String, dynamic>,
).toEntity();

late TranslationDirector _director;
late TimelineController _controller;

/// The player on its own, with the clock a caller would give it.
Future<void> _host(
  WidgetTester tester,
  String slug,
  String gene, {
  Size size = const Size(390, 844),
  double textScale = 1,
  bool reduceMotion = false,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final GeneRecord record = _gene(gene);
  final TranslationTimeline translation = TranslationTimeline(
    record,
    chain: TestCatalog.bySlug(slug)!.chain,
  );
  _director = TranslationDirector(
    translation,
    captions: CaptionGenerator(translation, record),
  );
  _controller = TimelineController(
    vsync: tester,
    timeline: _director.show,
    beat: _director.beat,
    speedCurve: _director.curve,
  );
  addTearDown(_controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.analysis,
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reduceMotion,
        ),
        child: Scaffold(
          body: SafeArea(
            child: TranslationPlayer(
              director: _director,
              controller: _controller,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(ValueKey<String>(key))).data!;

final Finder _canvas = find.byKey(const ValueKey<String>('ribosome-canvas'));

/// Where the painter drew [id] at the moment on screen, on the screen.
Offset _markOf(WidgetTester tester, String id) {
  final TranslationPainter painter =
      tester.widget<CustomPaint>(_canvas).painter! as TranslationPainter;
  final Size size = tester.getSize(_canvas);
  return tester.getTopLeft(_canvas) +
      painter
          .marksAt(size, _controller.t)
          .firstWhere((TranslationMark mark) => mark.id == id)
          .at;
}

void main() {
  testWidgets('says the moment’s sentence, the residues made and a cell’s '
      'time', (WidgetTester tester) async {
    await _host(tester, 'insulin', 'ins');
    expect(find.byType(TransportBar), findsOneWidget);
    expect(find.byType(SequenceScrubber), findsOneWidget);
    expect(
      _text(tester, 'ribosome-caption'),
      'The small subunit scans the 5′ UTR, 59 bases, from the cap to the '
      'start codon.',
    );
    expect(_text(tester, 'ribosome-count'), '0 of 110 residues');
    expect(_text(tester, 'ribosome-cell-time'), 'In a cell: 0.0 s of 19.5 s');
    // The sentence names the moment: no phase name over the controls.
    expect(
      find.byKey(const ValueKey<String>('transport-phase')),
      findsNothing,
    );

    // Codon 59's bond: the 58th since the first, 10.4 s into a cell's 19.5.
    final TranslationTimeline timeline = _director.timeline;
    _controller.seek(timeline.beatStart(timeline.beatOfCodon(59) + 0.99));
    await tester.pump();
    expect(_text(tester, 'ribosome-count'), '59 of 110 residues');
    expect(_text(tester, 'ribosome-cell-time'), 'In a cell: 10.4 s of 19.5 s');
    expect(
      _text(tester, 'ribosome-caption'),
      'All 24 residues of the signal peptide are out of the tunnel: signal '
      'recognition particle can bind them now.',
    );
  });

  testWidgets('the step buttons go from landmark to landmark', (
    WidgetTester tester,
  ) async {
    await _host(tester, 'insulin', 'ins');
    final TranslationTimeline timeline = _director.timeline;
    final List<double> expected = <double>[
      for (final (double t, _) in _director.landmarks) t,
      1,
    ];
    for (final double landmark in expected) {
      await tester.tap(find.byTooltip('Step forward'));
      await tester.pump();
      expect(_controller.t, landmark);
      expect(_controller.isPlaying, isFalse);
    }
    await tester.tap(find.byTooltip('Step back'));
    await tester.pump();
    expect(_controller.t, timeline.beatStart(timeline.firstTerminationBeat));
    expect(
      _text(tester, 'ribosome-caption'),
      'The stop codon UAG reaches the A site. No tRNA reads it; a release '
      'factor does.',
    );
    // A step onto a landmark inside a hurried stretch says its sentence.
    _controller.seek(timeline.firstExit!);
    await tester.pump();
    await tester.tap(find.byTooltip('Step forward'));
    await tester.pump();
    expect(_controller.t, timeline.nmdThresholdT);
    expect(
      _text(tester, 'ribosome-caption'),
      startsWith('A stop codon here, at codon 44'),
    );
    // Reset still goes to the beginning.
    await tester.tap(find.byTooltip('Reset'));
    await tester.pump();
    expect(_controller.t, 0);
  });

  testWidgets('offers no speed at which the cycle cannot be followed', (
    WidgetTester tester,
  ) async {
    await _host(tester, 'insulin', 'ins');
    await tester.tap(find.byTooltip('Playback speed'));
    await tester.pumpAndSettle();
    expect(find.text('0.5×'), findsOneWidget);
    expect(find.text('2×'), findsOneWidget);
    expect(find.text('4×'), findsNothing);
    await tester.tap(find.text('2×'));
    await tester.pumpAndSettle();
    expect(_controller.speed, TranslationDirector.fastestSpeed);
  });

  testWidgets('a tap on a tRNA, a residue or a codon pauses and names it; '
      'a tap elsewhere plays on', (WidgetTester tester) async {
    await _host(tester, 'insulin', 'ins');
    final TranslationTimeline timeline = _director.timeline;
    _controller.seek(timeline.beatStart(timeline.beatOfCodon(3) + 0.2));
    _controller.play();
    await tester.pump();
    expect(_controller.isPlaying, isTrue);

    await tester.tapAt(_markOf(tester, 'trna 2'));
    await tester.pump();
    expect(_controller.isPlaying, isFalse);
    expect(
      _text(tester, 'ribosome-name'),
      'tRNA · anticodon 3′-CGG-5′ on codon 2, GCC · holds the chain, 2 '
      'residues',
    );
    expect(find.byKey(const ValueKey<String>('ribosome-caption')), findsNothing);

    // Another thing tapped is named in its place, still paused.
    final Rect canvas = tester.getRect(_canvas);
    final double mrna = _markOf(tester, '40S').dy - 40;
    await tester.tapAt(Offset(canvas.center.dx + 63, mrna));
    await tester.pump();
    expect(_text(tester, 'ribosome-name'), 'Codon 3 · CUG · Leu3');
    expect(_controller.isPlaying, isFalse);

    // A tap on nothing puts the name away and plays on.
    await tester.tapAt(canvas.topLeft + const Offset(20, 20));
    await tester.pump();
    expect(find.byKey(const ValueKey<String>('ribosome-name')), findsNothing);
    expect(_controller.isPlaying, isTrue);
    expect(
      _text(tester, 'ribosome-caption'),
      'Codon 3 reads CUG, and the tRNA that pairs with it brings leucine.',
    );
    _controller.pause();
    await tester.pump();

    // Paused already, a name put away leaves it paused; and a tap on
    // nothing with nothing named does nothing.
    await tester.tapAt(_markOf(tester, 'residue 0'));
    await tester.pump();
    expect(_text(tester, 'ribosome-name'), startsWith('Met1 · methionine'));
    await tester.tapAt(canvas.topLeft + const Offset(20, 20));
    await tester.pump();
    expect(_controller.isPlaying, isFalse);
    await tester.tapAt(canvas.topLeft + const Offset(20, 20));
    await tester.pump();
    expect(_controller.isPlaying, isFalse);

    // Played or moved on, a name is put away.
    await tester.tapAt(_markOf(tester, 'trna 2'));
    await tester.pump();
    expect(find.byKey(const ValueKey<String>('ribosome-name')), findsOneWidget);
    await tester.tap(find.byTooltip('Step forward'));
    await tester.pump();
    expect(find.byKey(const ValueKey<String>('ribosome-name')), findsNothing);
  });

  testWidgets('the canvas keeps its size whatever is said under it', (
    WidgetTester tester,
  ) async {
    for (final Size phone in <Size>[
      const Size(390, 844),
      const Size(320, 568),
    ]) {
      await _host(tester, 'insulin', 'ins', size: phone);
      final Size canvas = tester.getSize(_canvas);
      for (final NarrationSpan span in _director.narration) {
        _controller.seek((span.from + span.to) / 2);
        await tester.pump();
        expect(tester.getSize(_canvas), canvas, reason: '${span.sentence}');
        expect(tester.takeException(), isNull);
      }
      for (final (double t, _) in _director.landmarks) {
        _controller.seek(t);
        await tester.pump();
        expect(tester.getSize(_canvas), canvas);
      }
      // The whole of every sentence is inside its box.
      final Rect box = tester.getRect(
        find.byKey(const ValueKey<String>('ribosome-caption')),
      );
      expect(
        box.bottom,
        lessThanOrEqualTo(
          tester
                  .getRect(find.byKey(const ValueKey<String>('ribosome-count')))
                  .top +
              0.5,
        ),
      );
    }
  });

  testWidgets('plays through, a short protein and the longest', (
    WidgetTester tester,
  ) async {
    for (final (String slug, String gene) in <(String, String)>[
      ('insulin', 'ins'),
      ('dystrophin', 'dmd'),
    ]) {
      await _host(tester, slug, gene);
      await tester.tap(find.byTooltip('Play'));
      await tester.pump();
      // To the end, at two frames a second, in the time the director says.
      final int halves = (_director.seconds * 2).ceil() + 2;
      for (int i = 0; i < halves; i++) {
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull, reason: '$slug at ${i / 2} s');
      }
      expect(_controller.t, 1);
      final String all = grouped(_director.timeline.protein.length);
      expect(_text(tester, 'ribosome-count'), '$all of $all residues');
    }
  });

  testWidgets('reduced motion holds one still frame a sentence', (
    WidgetTester tester,
  ) async {
    await _host(tester, 'insulin', 'ins', reduceMotion: true);
    expect(_controller.reducedMotion, isTrue);
    await tester.tap(find.byTooltip('Play'));
    await tester.pump();
    final Set<double> seen = <double>{};
    final Set<String> said = <String>{};
    for (int i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      seen.add(_controller.t);
      said.add(_text(tester, 'ribosome-caption'));
      expect(tester.takeException(), isNull);
    }
    // Thirty seconds in: only ever on a still, and a few of them.
    expect(seen.every(_director.stills.contains), isTrue);
    expect(seen.length, inInclusiveRange(4, 12));
    expect(said.length, greaterThanOrEqualTo(4));
    await tester.tap(find.byTooltip('Pause'));
    await tester.pump();
  });

  testWidgets('stays whole at twice the text size on a small phone', (
    WidgetTester tester,
  ) async {
    await _host(
      tester,
      'insulin',
      'ins',
      size: const Size(320, 568),
      textScale: 2,
    );
    final TranslationTimeline timeline = _director.timeline;
    for (final double t in <double>[
      0,
      timeline.beatStart(timeline.beatOfCodon(2) + 0.2),
      timeline.beatStart(timeline.beatOfCodon(80)),
      timeline.srpWindow!.$1,
      1,
    ]) {
      _controller.seek(t);
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 't $t');
    }
    // The picture keeps most of the page, and every control is on it.
    final Rect screen = tester.getRect(find.byType(TranslationPlayer));
    expect(tester.getSize(_canvas).height, greaterThan(screen.height / 4));
    for (final String label in <String>['Reset', 'Play', 'Playback speed']) {
      expect(
        screen.contains(tester.getCenter(find.byTooltip(label))),
        isTrue,
        reason: label,
      );
    }
    final Size count = tester.getSize(
      find.byKey(const ValueKey<String>('ribosome-count')),
    );
    expect(count.width, lessThanOrEqualTo(screen.width));
  });

  test('a count is stepped so that it can be read', () {
    expect(TranslationPlayer.stepFor(0), 1);
    expect(TranslationPlayer.stepFor(8), 1);
    expect(TranslationPlayer.stepFor(9), 2);
    expect(TranslationPlayer.stepFor(30), 5);
    expect(TranslationPlayer.stepFor(70), 10);
    expect(TranslationPlayer.stepFor(250), 50);
    expect(TranslationPlayer.stepFor(0.3, finest: 0.1), 0.1);
    expect(TranslationPlayer.clock(10.36), '10.4 s');
    expect(TranslationPlayer.clock(19.46), '19.5 s');
    expect(TranslationPlayer.clock(42, tenths: false), '42 s');
    expect(TranslationPlayer.clock(657.9), '10 min 58 s');
  });
}
