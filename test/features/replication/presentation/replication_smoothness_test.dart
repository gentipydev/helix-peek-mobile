import 'package:flutter_test/flutter_test.dart';
import 'package:helixpeek/features/replication/domain/genome_replication.dart';
import 'package:helixpeek/features/replication/domain/replication_tour.dart';
import 'package:helixpeek/features/replication/presentation/replication_camera.dart';
import 'package:helixpeek/features/replication/presentation/replication_geometry.dart';
import 'package:helixpeek/features/replication/presentation/replication_staging.dart';

/// Flicker is a thing that jumps, blinks or kinks from one frame to the next.
/// The scene is a pure function of time, so every frame at 60 fps can be
/// staged and compared with its neighbours without drawing a pixel. Both
/// tours are walked. The essentials tour leaves stretches of the model out,
/// and may only do so behind a dissolve: while the scene is all but gone,
/// what is under it is free to be elsewhere.
void main() {
  for (final ReplicationTour tour in ReplicationTour.values) {
    _walk(tour);
  }
}

const double fps = 60;

void _walk(ReplicationTour tour) {
  final String name = tour.name;

  final int frames = (tour.seconds * fps).round();

  ReplicationMoment momentAt(int frame) => ReplicationMoment(frame / fps, tour);

  /// Whether the scene is behind a dissolve at [frame]: all but gone, as it
  /// is for the frames either side of a cut, where the model jumps unseen.
  bool veiled(int frame) => momentAt(frame).shown < 0.02;

  /// Every keyed thing on the stage, as its screen position and how much of
  /// it shows: its own opacity, through the dissolve where there is one.
  Map<String, (Offset, double)> stageAt(int frame) {
    final ReplicationMoment moment = momentAt(frame);
    final double shown = moment.shown;
    final ReplicationCamera camera = ReplicationCamera.at(moment);
    // No culling to a viewport: a thing leaving the frame is not a pop.
    final ReplicationGeometry g = ReplicationGeometry(
      moment.frame,
      top: -1e4,
      bottom: 1e4,
    );
    final ReplicationStaging stage = ReplicationStaging(moment, g, camera);
    return <String, (Offset, double)>{
      for (final StagedItem item in stage.items)
        'item:${item.key}': (camera.project(item.centre), item.opacity * shown),
      for (final StagedRing ring in stage.rings)
        'ring:${ring.key}': (camera.project(ring.centre), ring.opacity * shown),
      for (final StagedLabel label in stage.labels)
        'label:${label.key}': (label.target ?? label.at, label.opacity * shown),
      for (final StagedArrow arrow in stage.arrows)
        'arrow:${arrow.key}': (arrow.from, arrow.opacity * shown),
      for (final StagedFlap flap in stage.flaps)
        'flap:${flap.key}': (camera.project(flap.base), flap.opacity * shown),
      for (final StagedNick nick in stage.nicks)
        'nick:${nick.key}': (camera.project(nick.centre), nick.opacity * shown),
    };
  }

  test('$name: nothing on the stage jumps, and nothing appears or goes at once', () {
    Map<String, (Offset, double)> twoBack = stageAt(0);
    Map<String, (Offset, double)> oneBack = stageAt(1);
    final List<String> faults = <String>[];
    for (int frame = 2; frame <= frames && faults.length < 12; frame++) {
      final Map<String, (Offset, double)> now = stageAt(frame);
      final String at = '${(frame / fps).toStringAsFixed(3)} s';
      for (final MapEntry<String, (Offset, double)> entry in now.entries) {
        final (Offset p, double opacity) = entry.value;
        final (Offset, double)? previous = oneBack[entry.key];
        if (previous == null) {
          if (opacity > 0.08) {
            faults.add('$at: ${entry.key} appears at opacity $opacity');
          }
          continue;
        }
        if ((opacity - previous.$2).abs() > 0.08) {
          faults.add(
            '$at: ${entry.key} opacity ${previous.$2} → $opacity in a frame',
          );
        }
        final (Offset, double)? earlier = twoBack[entry.key];
        // Across a cut a thing may be somewhere else: nothing of it shows.
        if (earlier != null && !veiled(frame - 1)) {
          final double jerk = (p - previous.$1 * 2 + earlier.$1).distance;
          if (jerk > 1.5) {
            faults.add('$at: ${entry.key} jumps (${jerk.toStringAsFixed(2)})');
          }
        }
      }
      for (final MapEntry<String, (Offset, double)> entry
          in oneBack.entries) {
        if (!now.containsKey(entry.key) && entry.value.$2 > 0.08) {
          faults.add(
            '$at: ${entry.key} vanishes from opacity ${entry.value.$2}',
          );
        }
      }
      twoBack = oneBack;
      oneBack = now;
    }
    expect(faults, isEmpty, reason: faults.join('\n'));
  });

  test('$name: the template bends smoothly where fragments start, end and join', () {
    for (int frame = 0; frame <= frames; frame += 30) {
      final ReplicationMoment moment = momentAt(frame);
      final ReplicationGeometry g = ReplicationGeometry(moment.frame);
      for (final bool leading in <bool>[true, false]) {
        double worst = 0;
        double where = 0;
        final double cut = g.parentalCut(leading: leading);
        final double gap = 1.2 * g.frame.topoCut + 0.15;
        for (
          double i = g.frame.fork - 300;
          i < g.frame.fork + 150;
          i += 0.1
        ) {
          // Topoisomerase II's cut is a deliberate break, not a kink.
          if (g.frame.topoCut > 0 && (i - cut).abs() < gap + 0.1) {
            continue;
          }
          final double step =
              (g.template(i + 0.1, leading: leading) -
                      g.template(i, leading: leading))
                  .distance;
          if (step > worst) {
            worst = step;
            where = i;
          }
        }
        // A 0.1-nt step moves at most 0.18 down and a little across; the
        // old step function jumped 20 design units at a fragment's 5′ end.
        expect(
          worst,
          lessThan(0.8),
          reason:
              '${moment.seconds} s, ${leading ? 'leading' : 'lagging'} '
              'template at $where',
        );
      }
    }
  });

  test('$name: synthesis fronts and the model clock never lurch', () {
    double second(double Function(double) f, double t, double h) =>
        f(t + h) - 2 * f(t) + f(t - h);
    const double h = 1 / fps;
    for (int frame = 1; frame < frames; frame++) {
      if (veiled(frame)) continue;
      final double t = frame / fps;
      double model(double s) => ReplicationMoment(s, tour).frame.seconds;
      expect(second(model, t, h).abs(), lessThan(1e-3), reason: '$t s');
      for (final double Function(ReplicationFrame) front
          in <double Function(ReplicationFrame)>[
            (ReplicationFrame f) => f.fork,
            (ReplicationFrame f) => f.leadingTip,
            (ReplicationFrame f) => f.tipOf(0),
            (ReplicationFrame f) => f.tipOf(1),
            (ReplicationFrame f) => f.replacedBases,
          ]) {
        final double jerk = second(
          (double s) => front(ReplicationMoment(s, tour).frame),
          t,
          h,
        ).abs();
        expect(jerk, lessThan(0.02), reason: '$t s');
      }
    }
  });

  test('$name: the camera moves without a jolt', () {
    ReplicationCamera cameraAt(int frame) =>
        ReplicationCamera.at(momentAt(frame));
    for (int frame = 1; frame < frames; frame++) {
      if (veiled(frame)) continue;
      final ReplicationCamera a = cameraAt(frame - 1);
      final ReplicationCamera b = cameraAt(frame);
      final ReplicationCamera c = cameraAt(frame + 1);
      // A long eased pan accelerates by up to ~0.1 scene units a frame²;
      // a jump or a cut would be many times that.
      expect(
        (a.centre - b.centre * 2 + c.centre).distance,
        lessThan(0.15),
        reason: '${frame / fps} s',
      );
      expect(
        (a.zoom - 2 * b.zoom + c.zoom).abs(),
        lessThan(3e-3),
        reason: '${frame / fps} s',
      );
    }
  });

  test('$name: a new base comes in, and its colour changes gradually', () {
    for (int frame = 0; frame < frames; frame++) {
      if (veiled(frame) || veiled(frame + 1)) continue;
      final ReplicationGeometry a = ReplicationGeometry(momentAt(frame).frame);
      final ReplicationGeometry b = ReplicationGeometry(
        momentAt(frame + 1).frame,
      );
      for (int i = -20; i < 200; i += 5) {
        for (final bool leading in <bool>[true, false]) {
          final double index = i.toDouble();
          expect(
            (b.presence(index, leading: leading) -
                    a.presence(index, leading: leading))
                .abs(),
            lessThan(0.1),
            reason: '${frame / fps} s, base $i',
          );
          // A base on its way in comes steadily, too.
          expect(
            (b.arrival(index, leading: leading) -
                    a.arrival(index, leading: leading))
                .abs(),
            lessThan(0.1),
            reason: '${frame / fps} s, base $i arriving',
          );
          // Colour shows only where a base is: hold what is seen of each.
          double rna(ReplicationGeometry g) =>
              g.presence(index, leading: leading) *
              g.rna(index, leading: leading);
          double dna(ReplicationGeometry g) =>
              g.presence(index, leading: leading) *
              (1 - g.rna(index, leading: leading));
          expect(
            (rna(b) - rna(a)).abs(),
            lessThan(0.1),
            reason: '${frame / fps} s, RNA at base $i',
          );
          expect(
            (dna(b) - dna(a)).abs(),
            lessThan(0.1),
            reason: '${frame / fps} s, DNA at base $i',
          );
        }
      }
    }
  });

  test('$name: the model jumps only behind a dissolve, which is gradual', () {
    for (final TourStop stop in tour.stops) {
      if (!stop.cut) continue;
      expect(ReplicationMoment(stop.second, tour).shown, 0, reason: stop.key);
      // The story picks up later in the model, never earlier.
      expect(
        stop.modelSecond,
        greaterThan(
          ReplicationMoment(stop.second - 1 / fps, tour).frame.seconds,
        ),
        reason: stop.key,
      );
    }
    for (int frame = 1; frame <= frames; frame++) {
      expect(
        (momentAt(frame).shown - momentAt(frame - 1).shown).abs(),
        lessThan(0.08),
        reason: '${frame / fps} s',
      );
    }
    // The full tour never cuts: every frame of it is whole.
    if (tour == ReplicationTour.full) {
      expect(tour.stops.any((TourStop stop) => stop.cut), isFalse);
    }
  });
}
