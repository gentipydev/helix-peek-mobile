import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'replication_molecules.dart';

/// Topoisomerase II lying along the DNA it cuts, after its structure: a
/// dimer whose two monomers meet across the DNA gate. The G-segment runs
/// through the gate; the N-gate, the ATPase domains' cavity, is on the left,
/// and the C-gate on the right. Each monomer's outline is made once; the two
/// are drawn flat, as every protein here is, and apart as the gate opens.
class TopoisomeraseShape {
  /// Design size of the whole dimer.
  static const Size size = Size(84, 64);

  /// How far its walls show under its faces.
  static const double depth = 4;

  // The cut through the DNA gate, just wide enough to show the G-segment
  // inside.
  static final Path _pore = Path()
    ..moveTo(-10, -60)
    ..cubicTo(-12, -30, -10.5, -14, -11.5, 0)
    ..cubicTo(-10.5, 14, -12, 30, -10, 60)
    ..lineTo(10, 60)
    ..cubicTo(12, 30, 10.5, 14, 11.5, 0)
    ..cubicTo(10.5, -14, 12, -30, 10, -60)
    ..close();

  static final Path _upper = _monomer(true);
  static final Path _lower = _monomer(false);
  static final Paint _fill = Paint();

  /// [turned] says the canvas is the lower fork's, turned half way round,
  /// so the walls are hung the other way to fall down the screen.
  void draw(
    Canvas canvas,
    Offset centre, {
    required Color upper,
    required Color lower,
    required Color site,
    double gate = 0,
    double sites = 0,
    double opacity = 1,
    bool turned = false,
  }) {
    if (opacity <= 0) {
      return;
    }
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    final double scale = size.width / 100;
    canvas.scale(scale, size.height / 76);
    if (opacity < 1) {
      canvas.saveLayer(
        const Rect.fromLTWH(-62, -66, 124, 132),
        Paint()..color = Colors.black.withValues(alpha: opacity),
      );
    }
    final Offset down = Offset(0, (turned ? -depth : depth) / scale);
    // The gate opens the two monomers apart across the cut G-segment. The
    // one higher on the screen first: the other's face is over its walls.
    final double apart = 7 * gate;
    for (final bool top in turned ? <bool>[false, true] : <bool>[true, false]) {
      canvas.save();
      canvas.translate(0, top ? -apart : apart);
      ReplicationMolecules.paintFlat(
        canvas,
        top ? _upper : _lower,
        top ? upper : lower,
        down: down,
      );
      // The active-site tyrosine beside the G-segment, which holds the cut
      // end while the gate is open: dark at rest, lit while it works.
      canvas.drawCircle(
        Offset(top ? -8.5 : 8.5, top ? -4 : 4),
        2.2 + 1.2 * sites,
        _fill
          ..color = Color.lerp(
            Color.lerp(site, Colors.black, 0.55)!,
            Color.lerp(site, Colors.white, 0.2)!,
            sites,
          )!,
      );
      canvas.restore();
    }
    if (opacity < 1) {
      canvas.restore();
    }
    canvas.restore();
  }

  /// A lobe of a monomer's outline: a ring of points a little uneven, as a
  /// folded domain is, joined smoothly.
  static Path _lobe(Offset centre, double radius, math.Random random) {
    const int points = 9;
    final List<Offset> edge = <Offset>[
      for (int i = 0; i < points; i++)
        centre +
            Offset(
                  math.cos(i * math.pi * 2 / points),
                  math.sin(i * math.pi * 2 / points),
                ) *
                radius *
                (0.78 + random.nextDouble() * 0.3),
    ];
    final Offset start = (edge.first + edge.last) / 2;
    final Path path = Path()..moveTo(start.dx, start.dy);
    for (int i = 0; i < points; i++) {
      final Offset next = (edge[i] + edge[(i + 1) % points]) / 2;
      path.quadraticBezierTo(edge[i].dx, edge[i].dy, next.dx, next.dy);
    }
    return path..close();
  }

  /// One monomer: the upper (y < 0) or the lower.
  static Path _monomer(bool top) {
    final math.Random random = math.Random(top ? 71 : 73);
    final double s = top ? -1 : 1;
    // N-terminal ATPase domains (left), the core over the DNA gate, and the
    // C-terminal arm that closes the C-gate (right).
    final List<(Offset, double)> parts = <(Offset, double)>[
      (Offset(-38, 11 * s), 12),
      (Offset(-30, 21 * s), 13),
      (Offset(-19, 27 * s), 11),
      (Offset(-7, 30 * s), 12),
      (Offset(7, 30 * s), 12),
      (Offset(-15, 12 * s), 11),
      (Offset(15, 12 * s), 11),
      (Offset(0, 17 * s), 10),
      (Offset(22, 24 * s), 11),
      (Offset(34, 17 * s), 10),
      (Offset(42, 8 * s), 9),
      (Offset(-26, 12 * s), 12),
      (Offset(24, 12 * s), 11),
    ];
    Path shell = Path();
    for (final (Offset at, double radius) in parts) {
      shell = Path.combine(
        PathOperation.union,
        shell,
        _lobe(at, radius, random),
      );
    }
    // Only this monomer's side of the interface, then the N-gate and C-gate
    // cavities the two monomers enclose between them, and the DNA gate.
    shell = Path.combine(
      PathOperation.intersect,
      shell,
      Path()..addRect(
        top
            ? const Rect.fromLTRB(-60, -60, 60, 0.5)
            : const Rect.fromLTRB(-60, -0.5, 60, 60),
      ),
    );
    for (final (Offset at, double radius) in <(Offset, double)>[
      (const Offset(-29, 0), 9.5),
      (const Offset(29, 0), 11),
    ]) {
      shell = Path.combine(
        PathOperation.difference,
        shell,
        Path()..addOval(Rect.fromCircle(center: at, radius: radius)),
      );
    }
    return Path.combine(PathOperation.difference, shell, _pore);
  }
}
