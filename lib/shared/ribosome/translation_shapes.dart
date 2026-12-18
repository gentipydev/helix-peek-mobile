part of 'translation_painter.dart';

/// The outlines the machinery is drawn from, each in its own box: the large
/// subunit 300 by 205, the small one 300 by 70. Illustrative silhouettes,
/// not atomic coordinates.
///
/// Everything is drawn flat, as the walk's squares and replication's rings
/// are: a face in one colour, its walls one darker step under it
/// ([TranslationInks.sideOf]), its edges and seams a further step
/// ([TranslationInks.edgeOf]). No gradient, highlight, shadow or texture.
abstract final class _Shapes {
  static const Size largeBox = Size(300, 205);
  static const Size smallBox = Size(300, 70);

  /// How far a subunit's walls hang under its face, and a smaller part's.
  static const double depth = 5;
  static const double partDepth = 3;

  /// The large subunit: a dome, cut open down its middle.
  static final Path large = Path()
    ..moveTo(21, 173)
    ..cubicTo(4, 161, 13, 145, 7, 129)
    ..cubicTo(-5, 112, 15, 101, 11, 85)
    ..cubicTo(1, 66, 27, 66, 28, 47)
    ..cubicTo(27, 31, 56, 33, 64, 20)
    ..cubicTo(69, 6, 91, 15, 103, 8)
    ..cubicTo(114, -3, 134, 6, 149, 3)
    ..cubicTo(167, -4, 175, 12, 193, 9)
    ..cubicTo(215, 3, 223, 25, 241, 23)
    ..cubicTo(263, 20, 257, 43, 277, 49)
    ..cubicTo(296, 53, 280, 76, 294, 88)
    ..cubicTo(310, 103, 291, 121, 298, 135)
    ..cubicTo(305, 153, 290, 155, 288, 175)
    ..cubicTo(286, 196, 263, 190, 248, 198)
    ..cubicTo(220, 210, 194, 196, 169, 201)
    ..cubicTo(143, 210, 123, 196, 96, 201)
    ..cubicTo(73, 207, 65, 188, 46, 193)
    ..cubicTo(24, 201, 29, 180, 21, 173)
    ..close();

  /// The hall the cut opens onto: where the tRNAs stand. It runs on down
  /// past the face's foot, over the walls, to the mRNA.
  static final Path hall = Path()
    ..moveTo(66, 214)
    ..cubicTo(57, 175, 62, 162, 57, 141)
    ..cubicTo(50, 110, 69, 100, 83, 84)
    ..cubicTo(105, 65, 123, 67, 147, 72)
    ..cubicTo(169, 75, 185, 66, 206, 85)
    ..cubicTo(231, 104, 239, 113, 234, 144)
    ..cubicTo(231, 163, 246, 182, 234, 214)
    ..close();

  /// Where the large subunit's domains meet.
  static final Path largeSeams = Path()
    ..moveTo(11, 86)
    ..cubicTo(30, 96, 44, 92, 58, 112)
    ..moveTo(64, 20)
    ..cubicTo(74, 44, 92, 52, 96, 74)
    ..moveTo(241, 23)
    ..cubicTo(228, 46, 232, 66, 214, 88)
    ..moveTo(294, 88)
    ..cubicTo(272, 96, 262, 112, 238, 118)
    ..moveTo(288, 175)
    ..cubicTo(268, 168, 258, 176, 240, 168);

  /// The small subunit: a slab under the mRNA.
  static final Path small = Path()
    ..moveTo(6, 21)
    ..cubicTo(0, 5, 32, -4, 48, 4)
    ..cubicTo(65, -3, 75, 9, 96, 4)
    ..cubicTo(120, -3, 137, 9, 157, 5)
    ..cubicTo(179, 0, 195, 11, 211, 4)
    ..cubicTo(230, -3, 238, 6, 255, 4)
    ..cubicTo(274, 0, 297, 9, 294, 24)
    ..cubicTo(306, 36, 286, 40, 280, 52)
    ..cubicTo(276, 68, 251, 59, 242, 67)
    ..cubicTo(227, 79, 209, 65, 191, 68)
    ..cubicTo(170, 76, 150, 64, 132, 70)
    ..cubicTo(111, 77, 99, 66, 79, 68)
    ..cubicTo(61, 73, 51, 59, 35, 60)
    ..cubicTo(17, 60, 20, 44, 10, 42)
    ..cubicTo(-4, 39, 10, 29, 6, 21)
    ..close();

  static final Path smallSeams = Path()
    ..moveTo(96, 6)
    ..cubicTo(104, 30, 92, 44, 100, 66)
    ..moveTo(211, 6)
    ..cubicTo(202, 28, 216, 44, 206, 66);

  /// A release factor, about its foot on the stop codon: a thick stem with a
  /// shoulder, its tip reaching for the chain's last bond. Nothing like a
  /// tRNA's thin L, and no anticodon.
  static final Path factor = Path()
    ..moveTo(-24, 0)
    ..lineTo(24, 0)
    ..cubicTo(30, -2, 30, -16, 22, -22)
    ..cubicTo(34, -36, 30, -58, 12, -62)
    ..cubicTo(6, -80, -10, -92, -34, -100)
    ..cubicTo(-44, -102, -46, -92, -38, -88)
    ..cubicTo(-22, -80, -14, -70, -12, -58)
    ..cubicTo(-28, -50, -30, -32, -20, -22)
    ..cubicTo(-30, -16, -30, -2, -24, 0)
    ..close();

  /// Signal recognition particle, about the middle of the signal peptide it
  /// holds: a cradle round the peptide, and on one side of it a large lobe
  /// with a rod out to a small one.
  static final Path srp = Path()
    ..addRRect(
      RRect.fromLTRBR(-33, -16, 33, 16, const Radius.circular(16)),
    )
    ..addOval(Rect.fromCircle(center: const Offset(0, -25), radius: 13))
    ..addRRect(
      RRect.fromLTRBR(8, -33, 42, -25, const Radius.circular(4)),
    )
    ..addOval(Rect.fromCircle(center: const Offset(46, -29), radius: 8));

  /// An exon junction complex, about its foot on the mRNA.
  static final Path ejc = Path()
    ..moveTo(-13, 0)
    ..lineTo(-9, -11)
    ..lineTo(9, -11)
    ..lineTo(13, 0)
    ..close();

  /// Methionine aminopeptidase, about its mouth, which opens to the right.
  static final Path aminopeptidase = Path()
    ..moveTo(-2, 0)
    ..lineTo(-10, -7)
    ..arcToPoint(
      const Offset(-10, 7),
      radius: const Radius.circular(11),
      largeArc: true,
      clockwise: false,
    )
    ..close();
}

/// Flat painting, for [TranslationPainter].
extension _FlatPaint on TranslationPainter {
  /// [face] flat: its walls, the face let [depth] down the screen, then the
  /// face, its outline and its [seams].
  void _flat(
    Canvas canvas,
    Path face,
    Color color, {
    double depth = _Shapes.partDepth,
    Path? seams,
    double edge = 0.8,
  }) {
    final Color side = TranslationInks.sideOf(color);
    final Color dark = TranslationInks.edgeOf(color);
    _line
      ..strokeWidth = edge
      ..color = dark;
    canvas.save();
    canvas.translate(0, depth);
    canvas.drawPath(face, _fill..color = side);
    canvas.drawPath(face, _line);
    canvas.translate(0, -depth / 2);
    canvas.drawPath(face, _fill);
    canvas.restore();
    canvas.drawPath(face, _fill..color = color);
    canvas.drawPath(face, _line);
    if (seams != null) {
      canvas.drawPath(seams, _line..strokeWidth = edge * 0.9);
    }
  }

  /// A line of [width] flat: a part whose shape is its middle line.
  void _flatLine(Canvas canvas, Path spine, Color color, double width) {
    final Color side = TranslationInks.sideOf(color);
    final Color dark = TranslationInks.edgeOf(color);
    canvas.save();
    canvas.translate(0, _Shapes.partDepth);
    _line
      ..strokeWidth = width + 1.6
      ..color = dark;
    canvas.drawPath(spine, _line);
    _line
      ..strokeWidth = width
      ..color = side;
    canvas.drawPath(spine, _line);
    canvas.restore();
    _line
      ..strokeWidth = width + 1.6
      ..color = dark;
    canvas.drawPath(spine, _line);
    _line
      ..strokeWidth = width
      ..color = color;
    canvas.drawPath(spine, _line);
  }

  /// A residue: a flat disc in its chemistry's colour, its letter knocked
  /// out in the ground's, as the walk's squares are.
  void _residue(
    Canvas canvas,
    Offset centre,
    double radius,
    String residue, {
    bool lettered = true,
  }) {
    canvas.drawCircle(
      centre,
      radius,
      _fill..color = inks.anatomy.forResidue(residue),
    );
    if (lettered && radius >= TranslationPainter.residueRadius - 0.5) {
      _letter(
        canvas,
        residue,
        inks.background,
        centre.translate(0, 0.5),
        radius * 1.2,
      );
    }
  }
}
