// The walk's ribosome on a real device, in a release or profile build: what
// the engine itself measures for every frame while it plays six stretches of
// one protein's translation, and the chain's flight into the protein page.
//
// The app ships no protein data, so the record and its catalog row come in
// at build time, from the tests' own fixtures:
//
//   python3 tool/ribosome_frames_defines.py insulin > /tmp/ribosome_ins.json
//   flutter run --release -d <device> -t tool/ribosome_frames.dart \
//       --dart-define-from-file=/tmp/ribosome_ins.json
//
// (`dystrophin` for the catalog's longest.) It opens the walk, turns to the
// transcript, taps "Ribosome ›" and plays five seconds from each of:
// scanning, the first cycle, the middle of the coding sequence, the signal
// peptide (or the first residue) leaving the tunnel, and the stop codon; then
// reads the stop codon and lets the chain fly. It prints one line a stretch
// and quits: the frames drawn, and the mean, 99th-percentile and worst time
// of the UI thread's share (build) and the raster thread's, the worst frame
// in all, and how many took longer than a 60 Hz display allows.
//
// It drives the screen by its keys and the player's own controller, and
// names nothing of how the ribosome is drawn, so the same file measures any
// version of it.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show FramePhase, FrameTiming, PointerDeviceKind;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:helixpeek/core/catalog/protein_target.dart';
import 'package:helixpeek/core/theme/app_theme.dart';
import 'package:helixpeek/features/gene_lookup/data/models/gene_record_dto.dart';
import 'package:helixpeek/features/gene_lookup/presentation/anatomy/anatomy_screen.dart';
import 'package:helixpeek/shared/motion/timeline_controller.dart';
import 'package:helixpeek/shared/ribosome/translation_player.dart';
import 'package:helixpeek/shared/ribosome/translation_timeline.dart';

const String _record = String.fromEnvironment('RECORD');
const String _target = String.fromEnvironment('TARGET');

/// How long each stretch is played and measured.
const Duration _played = Duration(seconds: 5);

/// The engine reports a frame's times up to a second after it; a stretch's
/// frames are all in once the player has stood still this long.
const Duration _reported = Duration(milliseconds: 1500);

final List<FrameTiming> _timings = <FrameTiming>[];

Element? _find(bool Function(Widget widget) wanted) {
  Element? found;
  void visit(Element element) {
    if (found != null) {
      return;
    }
    if (wanted(element.widget)) {
      found = element;
      return;
    }
    element.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
  return found;
}

Rect _rectOf(Element element) {
  final RenderBox box = element.renderObject! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

int _pointer = 1;

Future<void> _drag(Offset from, Offset by) async {
  final int pointer = _pointer++;
  final GestureBinding gestures = GestureBinding.instance;
  gestures.handlePointerEvent(
    PointerDownEvent(
      pointer: pointer,
      position: from,
      kind: PointerDeviceKind.touch,
    ),
  );
  const int steps = 8;
  for (int i = 1; i <= steps; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 16));
    gestures.handlePointerEvent(
      PointerMoveEvent(
        pointer: pointer,
        position: from + by * (i / steps),
        delta: by / steps.toDouble(),
        kind: PointerDeviceKind.touch,
        timeStamp: Duration(milliseconds: 16 * i),
      ),
    );
  }
  gestures.handlePointerEvent(
    PointerUpEvent(
      pointer: pointer,
      position: from + by,
      kind: PointerDeviceKind.touch,
      timeStamp: const Duration(milliseconds: 16 * (steps + 1)),
    ),
  );
}

Future<void> _tap(Offset at) => _drag(at, Offset.zero);

String _of(List<int> micros) {
  final List<int> sorted = List<int>.of(micros)..sort();
  String ms(int value) => (value / 1000).toStringAsFixed(2);
  final int mean = sorted.reduce((int a, int b) => a + b) ~/ sorted.length;
  return 'mean ${ms(mean)}, 99th '
      '${ms(sorted[(sorted.length * 0.99).floor().clamp(0, sorted.length - 1)])}, '
      'worst ${ms(sorted.last)} ms';
}

/// Waits for the stretch's frames to be reported, prints them, and clears.
Future<void> _report(String gene, String stretch) async {
  await Future<void>.delayed(_reported);
  final List<FrameTiming> frames = List<FrameTiming>.of(_timings);
  _timings.clear();
  if (frames.isEmpty) {
    // ignore: avoid_print
    print('RIBOSOME_FRAMES $gene $stretch: no frames');
    return;
  }
  final int slow = frames
      .where(
        (FrameTiming frame) =>
            frame.buildDuration + frame.rasterDuration >
            const Duration(microseconds: 16667),
      )
      .length;
  final int worst = frames
      .map(
        (FrameTiming f) =>
            f.buildDuration.inMicroseconds + f.rasterDuration.inMicroseconds,
      )
      .reduce((int a, int b) => a > b ? a : b);
  // The pace the display kept, from the frames' own times.
  final int span =
      frames.last.timestampInMicroseconds(FramePhase.rasterFinish) -
      frames.first.timestampInMicroseconds(FramePhase.vsyncStart);
  final double rate = span <= 0 ? 0 : (frames.length - 1) * 1e6 / span;
  // ignore: avoid_print
  print(
    'RIBOSOME_FRAMES $gene $stretch: ${frames.length} frames at '
    '${rate.toStringAsFixed(1)} a second; build '
    '${_of(<int>[for (final FrameTiming f in frames) f.buildDuration.inMicroseconds])}; '
    'raster '
    '${_of(<int>[for (final FrameTiming f in frames) f.rasterDuration.inMicroseconds])}; '
    'worst frame ${(worst / 1000).toStringAsFixed(2)} ms; '
    '$slow over 16.7 ms',
  );
}

Future<void> _run(String gene) async {
  await Future<void>.delayed(const Duration(seconds: 3));
  // To the transcript page, by the walk's own swipe.
  final Rect screen = _rectOf(_find((Widget w) => w is AnatomyScreen)!);
  await _drag(
    Offset(screen.center.dx, screen.bottom - screen.height * 0.05),
    Offset(-screen.width * 0.45, 0),
  );
  await Future<void>.delayed(const Duration(seconds: 3));
  final Element? pill = _find(
    (Widget w) => w.key == const ValueKey<String>('open-ribosome'),
  );
  if (pill == null) {
    // ignore: avoid_print
    print('RIBOSOME_FRAMES $gene: the transcript page offers no ribosome');
    exit(1);
  }
  await _tap(_rectOf(pill).center);
  await Future<void>.delayed(const Duration(milliseconds: 500));
  final TranslationPlayer player =
      _find((Widget w) => w is TranslationPlayer)!.widget as TranslationPlayer;
  final TimelineController controller = player.controller;
  final TranslationTimeline timeline = player.translation;
  controller.pause();
  await Future<void>.delayed(_reported);
  _timings.clear();

  final double beat = 1 / timeline.beats;
  final Map<String, double> stretches = <String, double>{
    'scanning': 0,
    'first cycle': timeline.beatStart(timeline.beatOfCodon(2)),
    'middle': timeline.beatStart(
      timeline.beatOfCodon(timeline.protein.length ~/ 2),
    ),
    'leaving the tunnel':
        (timeline.srpWindow?.$1 ?? timeline.firstExit ?? 0.5) - 0.5 * beat,
    'stop codon': timeline.beatStart(timeline.firstTerminationBeat),
  };
  for (final MapEntry<String, double> stretch in stretches.entries) {
    controller.seek(stretch.value);
    controller.play();
    await Future<void>.delayed(_played);
    controller.pause();
    await _report(gene, stretch.key);
  }
  // The stop codon read: the chain flies into the protein page.
  controller.seek(1);
  await Future<void>.delayed(_played);
  await _report(gene, 'flight');
  exit(0);
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (_record.isEmpty || _target.isEmpty) {
    // ignore: avoid_print
    print('RIBOSOME_FRAMES: build with --dart-define-from-file, see the top');
    exit(2);
  }
  final ProteinTarget target = ProteinTarget.fromJson(
    jsonDecode(_target) as Map<String, dynamic>,
  );
  final AnatomyScreen walk = AnatomyScreen(
    target: target,
    record: GeneRecordDto.fromJson(
      jsonDecode(_record) as Map<String, dynamic>,
    ).toEntity(),
  );
  SchedulerBinding.instance.addTimingsCallback(_timings.addAll);
  // On a desktop, the walk at a phone's size, in the middle of the window.
  final bool desktop = Platform.isMacOS || Platform.isLinux || Platform.isWindows;
  const Size phone = Size(390, 844);
  runApp(
    MaterialApp(
      theme: AppTheme.analysis,
      debugShowCheckedModeBanner: false,
      home: desktop
          ? ColoredBox(
              color: AppTheme.analysis.colorScheme.surface,
              child: FittedBox(
                child: SizedBox.fromSize(
                  size: phone,
                  child: MediaQuery(
                    data: const MediaQueryData(size: phone),
                    child: walk,
                  ),
                ),
              ),
            )
          : walk,
    ),
  );
  unawaited(_run(target.gene));
}
