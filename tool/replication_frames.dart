// The replication tours' frame times on a real device, in a release or
// profile build: what the engine itself measures for every frame while a
// tour plays through once at 1×.
//
//   flutter run --release -d <device> -t tool/replication_frames.dart \
//       --dart-define=TOUR=essentials        # or TOUR=full
//
// It prints one line when the tour ends, and quits: the frames drawn, and
// the mean, 99th-percentile and worst time of the UI thread's share (build)
// and the raster thread's, with how many frames took longer in all than a
// 60 Hz display allows. The first second, while the app starts, is left out.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:helixpeek/core/theme/app_theme.dart';
import 'package:helixpeek/features/replication/domain/replication_tour.dart';
import 'package:helixpeek/features/replication/presentation/replication_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final ReplicationTour tour = ReplicationTour.values.byName(
    const String.fromEnvironment('TOUR', defaultValue: 'essentials'),
  );
  final List<FrameTiming> timings = <FrameTiming>[];
  final Stopwatch since = Stopwatch()..start();
  SchedulerBinding.instance.addTimingsCallback((List<FrameTiming> batch) {
    if (since.elapsed > const Duration(seconds: 1)) timings.addAll(batch);
  });
  runApp(
    MaterialApp(
      theme: AppTheme.analysis,
      debugShowCheckedModeBanner: false,
      home: ReplicationScreen(tour: tour),
    ),
  );
  Timer(Duration(seconds: tour.seconds + 3), () {
    String of(List<int> micros) {
      final List<int> sorted = List<int>.of(micros)..sort();
      String ms(int value) => (value / 1000).toStringAsFixed(2);
      final int mean = sorted.reduce((int a, int b) => a + b) ~/ sorted.length;
      return 'mean ${ms(mean)}, 99th '
          '${ms(sorted[(sorted.length * 0.99).floor()])}, '
          'worst ${ms(sorted.last)} ms';
    }

    final int slow = timings
        .where(
          (FrameTiming frame) =>
              frame.buildDuration + frame.rasterDuration >
              const Duration(microseconds: 16667),
        )
        .length;
    // ignore: avoid_print
    print(
      'REPLICATION_FRAMES ${tour.name}: ${timings.length} frames; build '
      '${of(<int>[for (final FrameTiming f in timings) f.buildDuration.inMicroseconds])}; '
      'raster '
      '${of(<int>[for (final FrameTiming f in timings) f.rasterDuration.inMicroseconds])}; '
      '$slow over 16.7 ms',
    );
    exit(0);
  });
}
