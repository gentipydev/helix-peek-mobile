import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'replication_inks.dart';
import 'replication_topo.dart';

/// The outline a protein that is not a ring is drawn with. Each is its own
/// silhouette, so a protein is known by its shape as well as its colour.
enum ProteinShape {
  /// Pol ε and Pol δ: an open hand round the DNA. The template lies along
  /// the long jaw, each new base drops into the open palm ahead of the short
  /// one, and the finished duplex leaves between them.
  polymerase(Size(56, 34), site: 8, depth: 3.5),

  /// Primase–Pol α: two lobes along the template, primase ahead and Pol α
  /// behind it.
  primase(Size(54, 38), site: 9, depth: 3.5),

  /// DNA ligase I: two brackets closed round the nick.
  ligase(Size(52, 30), site: 6, depth: 3.5),

  /// RPA: a short run of three domains along a single strand.
  rpa(Size(15, 24), depth: 3),

  /// FEN1: a block with a bite out of the corner the flap enters.
  fen1(Size(30, 28), depth: 3.5),
  cdt1(Size(20, 18), depth: 3),
  cdc45(Size(24, 22), depth: 3.5),

  /// GINS: four subunits, told apart by their seams.
  gins(Size(22, 20), depth: 3.5);

  const ProteinShape(this.size, {this.site = 0, required this.depth});

  /// The body's width across the DNA and its height along it, in scene
  /// units.
  final Size size;

  /// How far behind the body's middle the 3′ end or the nick it works on
  /// lies, along the DNA: an enzyme that makes a strand stands mostly ahead
  /// of its end, clear of the clamp behind it.
  final double site;

  /// How far its walls show under its face.
  final double depth;

  /// Whether the DNA runs through it, over a floor drawn behind the DNA.
  bool get grooved =>
      this == ProteinShape.polymerase ||
      this == ProteinShape.primase ||
      this == ProteinShape.ligase;
}

/// The proteins that are not rings, drawn flat as the rings are: a face in
/// the protein's colour, its walls one darker step under it
/// ([ReplicationInks.sideOf]), its edges and seams a further step
/// ([ReplicationInks.edgeOf]), with no gradient, highlight, shadow or
/// texture. A protein the DNA runs through is two jaws over a floor in the
/// walls' tone, the floor behind the DNA and the jaws in front, so the
/// strands inside are always in sight. These are illustrative outlines, not atom
/// coordinates or PDB surfaces.
///
/// Shapes are written for a leading-strand enzyme on upright DNA: the
/// template on the left, synthesis upwards. An angle turns the face; the
/// walls always hang down the screen, in the lower fork's turned pass too.
class ReplicationMolecules {
  final TopoisomeraseShape topo = TopoisomeraseShape();

  static final Map<ProteinShape, _Flat> _shapes = <ProteinShape, _Flat>{
    for (final ProteinShape shape in ProteinShape.values) shape: _build(shape),
  };

  static final Paint _fill = Paint();
  static final Paint _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.butt;

  /// Whether [shape]'s body, drawn over the DNA, covers [local], a point in
  /// its own frame: for a grooved protein its jaws, and never its groove.
  static bool covers(ProteinShape shape, Offset local) =>
      _shapes[shape]!.body.contains(local);

  /// The floor of a [ProteinShape.grooved] protein, to be drawn before the
  /// DNA it holds.
  void drawFloor(
    Canvas canvas,
    ProteinShape shape,
    Offset centre,
    Color color, {
    double angle = 0,
    double scale = 1,
    double opacity = 1,
  }) {
    final Path? floor = _shapes[shape]!.floor;
    if (floor == null || opacity <= 0) return;
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.rotate(angle);
    if (scale != 1) canvas.scale(scale);
    // Lower than the jaws' faces, so in the walls' tone, and outlined as
    // every face is.
    canvas.drawPath(
      floor,
      _fill..color = ReplicationInks.sideOf(color).withValues(alpha: opacity),
    );
    canvas.drawPath(
      floor,
      _line
        ..strokeWidth = 0.8
        ..color = ReplicationInks.edgeOf(color).withValues(alpha: opacity),
    );
    canvas.restore();
  }

  /// The body of a protein, or of a grooved one its jaws. [turned] says the
  /// canvas is the lower fork's, turned half way round, so the walls are
  /// hung the other way to fall down the screen.
  void draw(
    Canvas canvas,
    ProteinShape shape,
    Offset centre,
    Color color, {
    double angle = 0,
    double scale = 1,
    double opacity = 1,
    bool turned = false,
  }) {
    if (opacity <= 0) return;
    final _Flat flat = _shapes[shape]!;
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    if (opacity < 1) {
      final double reach = shape.size.longestSide * scale * 0.75 + 6;
      canvas.saveLayer(
        Rect.fromCircle(center: Offset.zero, radius: reach),
        Paint()..color = Colors.black.withValues(alpha: opacity),
      );
    }
    canvas.rotate(angle);
    if (scale != 1) canvas.scale(scale);
    // Down the screen, in the face's own turned frame.
    final double fall = turned ? -shape.depth : shape.depth;
    final Offset down = Offset(math.sin(angle), math.cos(angle)) * fall;
    paintFlat(canvas, flat.body, color, down: down, seams: flat.seams);
    if (opacity < 1) canvas.restore();
    canvas.restore();
  }

  /// Paints [face] flat: its walls, the face swept [down], in the side
  /// tone with their foot in the edge tone; the face in [color]; its
  /// outline and [seams] in the edge tone.
  static void paintFlat(
    Canvas canvas,
    Path face,
    Color color, {
    required Offset down,
    Path? seams,
  }) {
    final Color side = ReplicationInks.sideOf(color);
    final Color edge = ReplicationInks.edgeOf(color);
    _line
      ..strokeWidth = 0.8
      ..color = edge;
    canvas.save();
    canvas.translate(down.dx, down.dy);
    canvas.drawPath(face, _fill..color = side);
    canvas.drawPath(face, _line);
    canvas.translate(-down.dx / 2, -down.dy / 2);
    canvas.drawPath(face, _fill);
    canvas.restore();
    canvas.drawPath(face, _fill..color = color);
    canvas.drawPath(face, _line);
    if (seams != null) {
      canvas.drawPath(seams, _line..strokeWidth = 0.7);
    }
  }

  static RRect _block(
    double left,
    double top,
    double right,
    double bottom, {
    double tl = 3,
    double tr = 3,
    double br = 3,
    double bl = 3,
  }) => RRect.fromLTRBAndCorners(
    left,
    top,
    right,
    bottom,
    topLeft: Radius.circular(tl),
    topRight: Radius.circular(tr),
    bottomRight: Radius.circular(br),
    bottomLeft: Radius.circular(bl),
  );

  /// The short jaw of a strand-making enzyme, on the new strand's side and
  /// behind the 3′ end: its top edge slopes away from the palm, which is
  /// left open for the next base.
  static Path _shortJaw(double right, double bottom, double top) => Path()
    ..moveTo(15, top + 7)
    ..lineTo(right - 4, top + 1.4)
    ..quadraticBezierTo(right, top - 0.6, right, top + 4)
    ..lineTo(right, bottom - 8)
    ..quadraticBezierTo(right, bottom, right - 8, bottom)
    ..lineTo(17.5, bottom)
    ..quadraticBezierTo(15, bottom, 15, bottom - 2.5)
    ..close();

  static _Flat _build(ProteinShape shape) {
    final double w = shape.size.width / 2;
    final double h = shape.size.height / 2;
    switch (shape) {
      case ProteinShape.polymerase:
        return _Flat(
          floor: Path()
            ..addRRect(_block(-w, -h, w, h, tl: 8, tr: 8, br: 8, bl: 8)),
          body: Path()
            ..addRRect(_block(-w, -h, -15, h, tl: 8, bl: 8))
            ..addPath(_shortJaw(w, h, 5.5), Offset.zero),
          seams: Path()
            ..moveTo(-w, 0)
            ..lineTo(-15, 0),
        );
      case ProteinShape.primase:
        return _Flat(
          floor: Path()
            ..addRRect(_block(-w, -h, w, h, tl: 10, tr: 10, br: 8, bl: 8)),
          // Primase ahead, narrower; Pol α behind it.
          body: Path()
            ..addRRect(_block(-w + 3, -h, -15, -1.5, tl: 8, bl: 4))
            ..addRRect(_block(-w, 0.5, -15, h, tl: 5, bl: 8))
            ..addPath(_shortJaw(w - 2, h, 6.5), Offset.zero),
        );
      case ProteinShape.ligase:
        return _Flat(
          floor: Path()
            ..addRRect(_block(-w, -h, w, h, tl: h, tr: h, br: h, bl: h)),
          body: Path()
            ..addRRect(_block(-w, -h, -15, h, tl: 11, bl: 11))
            ..addRRect(_block(15, -h, w, h, tr: 11, br: 11)),
          seams: Path()
            ..moveTo(-w, -2)
            ..lineTo(-15, -2)
            ..moveTo(15, 2)
            ..lineTo(w, 2),
        );
      case ProteinShape.rpa:
        return _Flat(
          body: Path()
            ..addRRect(_block(-w, -h, w, h, tl: w, tr: w, br: w, bl: w)),
          seams: Path()
            ..moveTo(-w, -4)
            ..lineTo(w, -4)
            ..moveTo(-w, 4)
            ..lineTo(w, 4),
        );
      case ProteinShape.fen1:
        return _Flat(
          body: Path.combine(
            PathOperation.difference,
            Path()..addRRect(_block(-w, -h, w, h, tl: 7, tr: 7, br: 7, bl: 7)),
            Path()..addOval(Rect.fromCircle(center: Offset(w, -h), radius: 8)),
          ),
        );
      case ProteinShape.cdt1:
        return _Flat(
          body: Path()
            ..addRRect(_block(-w, -h, w, h, tl: 7, tr: 4, br: 7, bl: 4)),
        );
      case ProteinShape.cdc45:
        return _Flat(
          body: Path()
            ..addRRect(_block(-w, -h, w, h, tl: 7, tr: 3, br: 3, bl: 7)),
        );
      case ProteinShape.gins:
        return _Flat(
          body: Path()
            ..addRRect(_block(-w, -h, w, h, tl: 5, tr: 3, br: 3, bl: 5)),
          seams: Path()
            ..moveTo(-w, 0)
            ..lineTo(w, 0)
            ..moveTo(0, -h)
            ..lineTo(0, h),
        );
    }
  }

  /// Nothing is kept per screen any more: the shapes are paths, made once.
  /// Kept so a screen that owns its molecules can still let them go.
  void dispose() {}
}

class _Flat {
  const _Flat({required this.body, this.floor, this.seams});
  final Path body;
  final Path? floor;
  final Path? seams;
}
