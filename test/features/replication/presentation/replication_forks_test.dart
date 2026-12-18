import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:helixpeek/features/replication/domain/genome_replication.dart';
import 'package:helixpeek/features/replication/domain/replication_tour.dart';
import 'package:helixpeek/features/replication/presentation/replication_molecules.dart';
import 'package:helixpeek/features/replication/presentation/replication_scene.dart';
import 'package:helixpeek/features/replication/presentation/replication_staging.dart';
import 'package:helixpeek/features/replication/presentation/replication_topo.dart';

/// The "Two forks" overview shows the whole bubble at once, small: there a
/// protein drawn over another is a blot, and a new strand under one is not
/// seen at all. So through that chapter no protein may cover another, and
/// every new strand must be in sight.
///
/// The scene is a pure function of time, so each tenth of a second is
/// staged and every protein of both forks taken as the outline of its body:
/// a ring as its ellipse, any other as its rounded box, turned as it is
/// drawn. Two bodies that reach more than a unit into each other are a
/// fault. A CMG's two tiers are one protein. While one enzyme hands a strand
/// to the next, each is judged only once it is more than half there.
///
/// The chapter opens on the two helicases parting, which have just passed
/// each other at the origin: they are clear of each other within its first
/// second, and the rule holds from then.
void main() {
  const Size size = Size(376, 562);
  const ReplicationChapter chapter = ReplicationChapter.bubble;
  final double from = chapter.second;
  final double to = ReplicationChapter.values[chapter.index + 1].second;

  test('in the two forks\' overview no protein covers another', () {
    double? clear;
    final Map<String, (double, double, double)> faults =
        <String, (double, double, double)>{};
    for (double s = from; s < to; s += 0.1) {
      final SceneLayout layout = SceneLayout.at(
        ReplicationMoment(s),
        size,
        showLabels: false,
      );
      final List<(String, List<Offset>)> bodies = _bodies(layout);
      bool helicasesApart = true;
      for (int a = 0; a < bodies.length; a++) {
        for (int b = a + 1; b < bodies.length; b++) {
          final (String first, List<Offset> one) = bodies[a];
          final (String second, List<Offset> other) = bodies[b];
          if (_sameProtein(first, second)) continue;
          final double depth = _depth(one, other);
          if (depth <= 1) continue;
          if (first.contains('cmg-') && second.contains('cmg-')) {
            helicasesApart = false;
            if (clear != null) {
              faults['the helicases, again'] = (s, s, depth);
            }
            continue;
          }
          if (clear == null) continue;
          final String pair = '$first on $second';
          final (double since, double _, double deepest) =
              faults[pair] ?? (s, s, 0);
          faults[pair] = (since, s, math.max(deepest, depth));
        }
      }
      if (helicasesApart) clear ??= s;
    }
    expect(
      <String>[
        for (final MapEntry<String, (double, double, double)> fault
            in faults.entries)
          '${fault.key}: ${fault.value.$1.toStringAsFixed(1)}–'
              '${fault.value.$2.toStringAsFixed(1)} s, '
              '${fault.value.$3.toStringAsFixed(1)} deep',
      ],
      isEmpty,
    );
    expect(clear, isNotNull);
    expect(clear! - from, lessThanOrEqualTo(1));
  });

  test('in the two forks\' overview every new strand is in sight', () {
    // A strand threads a clamp's hole and runs along an enzyme's open
    // groove, so only a ring's near rim ever lies over it. A rim is 16
    // units from the hole to its foot: under 9 nucleotides of a strand
    // going straight through, and under 15 of one that crosses it aslant.
    // So no more than that is ever hidden in a row; never more than two
    // rims' worth of a fork's new DNA at once; and, once a fork has made
    // 150 nucleotides, less than a fifth of them.
    double worstRun = 0;
    double worstHidden = 0;
    double worstShare = 0;
    String where = '';
    for (double s = from; s < to; s += 0.1) {
      final SceneLayout layout = SceneLayout.at(
        ReplicationMoment(s),
        size,
        showLabels: false,
      );
      final List<(String, bool Function(Offset))> covers = _covers(layout);
      double made = 0;
      double hidden = 0;
      for (final bool leading in <bool>[true, false]) {
        for (final DaughterPiece piece in layout.g.piecesOn(
          leading: leading,
        )) {
          // The upper fork's half; the lower is the same, turned.
          final double low = math.max(piece.from, GenomeReplication.origin);
          double run = 0;
          for (double i = low; i <= piece.to; i += 0.5) {
            final Offset at = layout.g.daughter(i, leading: leading);
            made += 0.5;
            final String under = <String>[
              for (final (String key, bool Function(Offset) cover) in covers)
                if (cover(at)) key,
            ].join(' and ');
            if (under.isNotEmpty) {
              hidden += 0.5;
              run += 0.5;
              if (run > worstRun) {
                worstRun = run;
                where = '${s.toStringAsFixed(1)} s, under $under';
              }
            } else {
              run = 0;
            }
          }
        }
      }
      worstHidden = math.max(worstHidden, hidden);
      if (made >= 150) {
        worstShare = math.max(worstShare, hidden / made);
      }
    }
    expect(worstRun, lessThan(15), reason: 'hidden in a row, $where');
    expect(worstHidden, lessThan(30), reason: 'hidden at once');
    expect(worstShare, lessThan(0.2), reason: 'share hidden');
    // The chapter does make that much: the bound is not idle.
    expect(worstShare, greaterThan(0));
  });
}

/// For every protein more than half there, whether its body, as drawn over
/// the DNA, covers a point of the scene: a ring's near rim and outer wall,
/// a grooved enzyme's jaws, another protein's whole block. The lower fork's
/// are the upper one's turned about the origin.
List<(String, bool Function(Offset))> _covers(SceneLayout layout) {
  final double originY = layout.g.yOf(GenomeReplication.origin);
  final ReplicationStaging stage = layout.stage;
  final List<(String, bool Function(Offset))> covers =
      <(String, bool Function(Offset))>[];
  void add(StagedItem item, bool Function(Offset local) solid, double angle) {
    if (item.opacity <= 0.5) return;
    final double c = math.cos(angle);
    final double s = math.sin(angle);
    bool upper(Offset p) {
      final Offset d = p - item.centre;
      return solid(Offset(d.dx * c + d.dy * s, -d.dx * s + d.dy * c));
    }

    covers.add((item.key, upper));
    if (layout.lower && !stage.shared.contains(item)) {
      covers.add((
        'lower:${item.key}',
        (Offset p) => upper(Offset(360 - p.dx, originY * 2 - p.dy)),
      ));
    }
  }

  for (final StagedItem item in <StagedItem>[
    ...stage.shared,
    ...stage.rings,
    ...stage.items,
  ]) {
    switch (item) {
      case StagedMolecule(:final ProteinShape shape, :final double scale):
        add(
          item,
          (Offset local) => ReplicationMolecules.covers(shape, local / scale),
          item.angle,
        );
      case StagedRing(:final RingKind kind):
        // The near half: below the middle of the top face, inside the
        // outer wall's foot, and not in the hole.
        final Offset outer = SceneLayout.ringHalf(kind);
        final Offset hole = _hole(kind);
        final double rise = _rise(kind);
        add(item, (Offset local) {
          final Offset onFace = local + Offset(0, rise);
          final bool inside =
              _unit(local, outer) < 1 && onFace.dy > 0;
          return inside && _unit(onFace, hole) >= 1;
        }, item.axis);
      default:
    }
  }
  return covers;
}

double _unit(Offset p, Offset half) =>
    (p.dx / half.dx) * (p.dx / half.dx) + (p.dy / half.dy) * (p.dy / half.dy);

/// A ring's hole on its top face, and how far that face is above its middle.
Offset _hole(RingKind kind) => switch (kind) {
  RingKind.pcna => const Offset(13, 5.5),
  RingKind.mcmN => const Offset(12, 4.8),
  RingKind.mcmC => const Offset(13, 5.2),
  RingKind.orc || RingKind.cdc6 => const Offset(12, 5),
  RingKind.rfc => const Offset(7.5, 3.2),
};

double _rise(RingKind kind) => switch (kind) {
  RingKind.pcna || RingKind.mcmN => 5,
  RingKind.mcmC || RingKind.orc || RingKind.cdc6 => 6,
  RingKind.rfc => 4,
};

/// Whether two keys name parts of one protein: a CMG's tiers, in one fork.
bool _sameProtein(String a, String b) =>
    a.contains('cmg-') &&
    b.contains('cmg-') &&
    a.startsWith('lower:') == b.startsWith('lower:');

/// Every protein more than half there, as the outline of its body in the
/// scene's own units; the lower fork's are the upper one's turned about the
/// origin.
List<(String, List<Offset>)> _bodies(SceneLayout layout) {
  final double originY = layout.g.yOf(GenomeReplication.origin);
  final ReplicationStaging stage = layout.stage;
  final List<(String, List<Offset>)> bodies = <(String, List<Offset>)>[];
  void add(StagedItem item, Offset half, double angle, {bool box = false}) {
    if (item.opacity <= 0.5) return;
    final List<Offset> outline = _outline(item.centre, half, angle, box: box);
    bodies.add((item.key, outline));
    if (layout.lower && !stage.shared.contains(item)) {
      bodies.add((
        'lower:${item.key}',
        <Offset>[
          for (final Offset p in outline)
            Offset(360 - p.dx, originY * 2 - p.dy),
        ],
      ));
    }
  }

  for (final StagedItem item in <StagedItem>[
    ...stage.shared,
    ...stage.rings,
    ...stage.items,
  ]) {
    switch (item) {
      case StagedMolecule(:final Size size, :final double angle):
        add(item, Offset(size.width / 2, size.height / 2), angle, box: true);
      case StagedRing(:final RingKind kind, :final double axis):
        add(item, SceneLayout.ringHalf(kind), axis);
      case StagedTopo():
        add(
          item,
          Offset(
            TopoisomeraseShape.size.width / 2,
            TopoisomeraseShape.size.height / 2,
          ),
          0,
        );
      default:
    }
  }
  return bodies;
}

/// An ellipse, or a box with rounded corners, with semi-axes [half] about
/// [centre], turned by [angle], as a convex polygon.
List<Offset> _outline(
  Offset centre,
  Offset half,
  double angle, {
  required bool box,
}) {
  final double c = math.cos(angle);
  final double s = math.sin(angle);
  // A superellipse of degree 2 is the ellipse; of degree 5, the box a flat
  // protein's rounded corners leave.
  final double power = box ? 2 / 5 : 1;
  return <Offset>[
    for (int k = 0; k < 32; k++)
      () {
        final double t = k * math.pi / 16;
        final double x =
            half.dx * math.cos(t).sign * math.pow(math.cos(t).abs(), power);
        final double y =
            half.dy * math.sin(t).sign * math.pow(math.sin(t).abs(), power);
        return centre + Offset(x * c - y * s, x * s + y * c);
      }(),
  ];
}

/// How far two convex polygons reach into each other: the least overlap
/// along any edge's normal, and 0 where an edge separates them.
double _depth(List<Offset> a, List<Offset> b) {
  double least = double.infinity;
  for (final List<Offset> polygon in <List<Offset>>[a, b]) {
    for (int k = 0; k < polygon.length; k++) {
      final Offset edge = polygon[(k + 1) % polygon.length] - polygon[k];
      final double length = edge.distance;
      if (length < 1e-9) continue;
      final Offset normal = Offset(-edge.dy, edge.dx) / length;
      double minA = double.infinity;
      double maxA = -double.infinity;
      double minB = double.infinity;
      double maxB = -double.infinity;
      for (final Offset p in a) {
        final double d = p.dx * normal.dx + p.dy * normal.dy;
        minA = math.min(minA, d);
        maxA = math.max(maxA, d);
      }
      for (final Offset p in b) {
        final double d = p.dx * normal.dx + p.dy * normal.dy;
        minB = math.min(minB, d);
        maxB = math.max(maxB, d);
      }
      final double overlap = math.min(maxA, maxB) - math.max(minA, minB);
      if (overlap <= 0) return 0;
      least = math.min(least, overlap);
    }
  }
  return least;
}
