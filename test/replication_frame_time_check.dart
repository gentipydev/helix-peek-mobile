import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:helixpeek/core/theme/app_theme.dart';
import 'package:helixpeek/features/replication/domain/replication_tour.dart';
import 'package:helixpeek/features/replication/presentation/replication_inks.dart';
import 'package:helixpeek/features/replication/presentation/replication_molecules.dart';
import 'package:helixpeek/features/replication/presentation/replication_scene.dart';

import 'features/gene_lookup/anatomy/anatomy_fixture.dart';

// REPLICATION_FRAME_TIMES=1 flutter test test/replication_frame_time_check.dart
//
// What one frame of each tour costs on this machine, every frame at 60 a
// second on a phone's canvas: staging and painting it (the UI thread's
// share, timed for every frame) and rasterising it (every fourth frame, in
// software here, so only its changes from one build to the next mean
// anything). A phone's own frame times are measured on the phone, with
// `tool/replication_frames.dart`.
void main() {
  setUpAll(loadAppFonts);
  final bool run = Platform.environment['REPLICATION_FRAME_TIMES'] != null;

  testWidgets('frame times of both tours', skip: !run, (
    WidgetTester tester,
  ) async {
    late ReplicationInks inks;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.analysis,
        home: Builder(
          builder: (BuildContext context) {
            inks = ReplicationInks.of(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    const Size size = Size(362, 620);
    const double ratio = 2.75;
    final ReplicationMolecules molecules = ReplicationMolecules();
    addTearDown(molecules.dispose);
    await tester.runAsync(() async {
      for (final ReplicationTour tour in ReplicationTour.values) {
        double t = 0;
        // One painter for the whole tour, as the screen keeps one.
        final ReplicationScene scene = ReplicationScene(
          timeline: ReplicationTimeline(tour),
          at: () => t,
          molecules: molecules,
          inks: inks,
        );
        final int frames = tour.seconds * 60;
        final List<int> paint = <int>[];
        final List<int> raster = <int>[];
        final Stopwatch watch = Stopwatch();
        // Twice through: the first warms the code up.
        for (final bool timed in <bool>[false, true]) {
          for (int frame = 0; frame <= frames; frame++) {
            t = frame / frames;
            watch
              ..reset()
              ..start();
            final ui.PictureRecorder recorder = ui.PictureRecorder();
            final Canvas canvas = Canvas(recorder)..scale(ratio);
            scene.paint(canvas, size);
            final ui.Picture picture = recorder.endRecording();
            watch.stop();
            if (timed) paint.add(watch.elapsedMicroseconds);
            if (timed && frame % 4 == 0) {
              watch
                ..reset()
                ..start();
              final ui.Image image = await picture.toImage(
                (size.width * ratio).round(),
                (size.height * ratio).round(),
              );
              watch.stop();
              raster.add(watch.elapsedMicroseconds);
              image.dispose();
            }
            picture.dispose();
          }
        }
        // ignore: avoid_print
        print(
          '${tour.name}: stage and paint ${_summary(paint)}; '
          'raster ${_summary(raster)}',
        );
      }
    });
  });
}

String _summary(List<int> micros) {
  final List<int> sorted = List<int>.of(micros)..sort();
  String ms(int value) => (value / 1000).toStringAsFixed(2);
  final int mean = sorted.reduce((int a, int b) => a + b) ~/ sorted.length;
  return 'mean ${ms(mean)} ms, 99th ${ms(sorted[(sorted.length * 0.99).floor()])} ms, '
      'worst ${ms(sorted.last)} ms over ${sorted.length} frames';
}
