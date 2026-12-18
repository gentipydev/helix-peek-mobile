import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/biology/amino_acids.dart';
import '../../core/theme/anatomy_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/nucleotide_colors.dart';
import '../anatomy/anatomy_scene.dart';
import '../anatomy/anatomy_stages.dart';
import '../format.dart';
import 'translation_pick.dart';
import 'translation_timeline.dart';

part 'translation_far.dart';
part 'translation_geometry.dart';
part 'translation_shapes.dart';

/// The colours a translation is drawn in, every one from the theme: the
/// walk's nucleotide and amino palettes, and the scheme's own surfaces.
@immutable
final class TranslationInks {
  const TranslationInks({
    required this.background,
    required this.ink,
    required this.quiet,
    required this.nucleotides,
    required this.anatomy,
  });

  factory TranslationInks.of(BuildContext context) => TranslationInks.from(
    Theme.of(context).colorScheme,
    context.nucleotideColors,
    context.anatomyColors,
  );

  factory TranslationInks.from(
    ColorScheme scheme,
    NucleotideColors nucleotides,
    AnatomyColors anatomy,
  ) => TranslationInks(
    background: scheme.surface,
    ink: scheme.onSurface,
    quiet: scheme.onSurfaceVariant,
    nucleotides: nucleotides,
    anatomy: anatomy,
  );

  final Color background;
  final Color ink;
  final Color quiet;
  final NucleotideColors nucleotides;
  final AnatomyColors anatomy;

  static Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

  /// The two subunits, each a hue of its own, set back towards the ground so
  /// that the mRNA, the tRNAs and the chain stand in front of them.
  Color get largeSubunit => _mix(
    _mix(anatomy.aminoPolar, nucleotides.cytosine, 0.42),
    background,
    0.5,
  );
  Color get smallSubunit => _mix(
    _mix(anatomy.aminoPositive, anatomy.aminoSpecial, 0.3),
    background,
    0.5,
  );

  /// A tRNA: one colour wherever it is, so that one moving through the sites
  /// never changes colour on the way.
  Color get trna =>
      _mix(_mix(anatomy.aminoPositive, anatomy.aminoPolar, 0.5), ink, 0.2);

  Color get releaseFactor =>
      _mix(anatomy.roleStopCodon, anatomy.aminoNegative, 0.65);
  /// Signal recognition particle: a warm colour, so that it stands off the
  /// violet of the signal peptide it holds.
  Color get srp => _mix(anatomy.roleUtr5, nucleotides.unknown, 0.3);
  Color get ejc => _mix(anatomy.roleExon, nucleotides.unknown, 0.35);
  Color get aminopeptidase =>
      _mix(anatomy.aminoCysteine, nucleotides.unknown, 0.55);

  /// A region of the chain in the tint the protein and chains pages draw its
  /// name band in.
  Color region(ChainRegion region) =>
      anatomy.forSlot(
        CellSlot.forRole(switch (region.kind) {
          ChainRegionKind.signalPeptide => RoleKind.signalPeptide,
          ChainRegionKind.mature => RoleKind.maturePeptide,
        }, region.ordinal),
      ) ??
      quiet;

  /// A flat part's walls: one darker step of its colour. Replication's own
  /// steps (`ReplicationInks.sideOf`), which the shared layer cannot import.
  static Color sideOf(Color color) => Color.lerp(color, Colors.black, 0.3)!;

  /// A flat part's seams and edges.
  static Color edgeOf(Color color) => Color.lerp(color, Colors.black, 0.6)!;

  @override
  bool operator ==(Object other) =>
      other is TranslationInks &&
      other.background == background &&
      other.ink == ink &&
      other.quiet == quiet &&
      other.nucleotides == nucleotides &&
      other.anatomy == anatomy;

  @override
  int get hashCode =>
      Object.hash(background, ink, quiet, nucleotides, anatomy);
}

/// One thing the painter drew, as a test reads it: what it is, where its
/// middle is on the canvas, and how strongly it is drawn.
typedef TranslationMark = ({String id, Offset at, double strength});

/// Translation on the ribosome, drawn flat, at two distances.
///
/// Close to, a cutaway of the machinery: the two subunits, the mRNA through
/// them, each tRNA travelling in from the 3′ side, pairing letter to letter
/// with its codon, and travelling out from E, and the chain growing through
/// the tunnel. Its silhouettes are illustrative, not atomic coordinates.
///
/// From further off ([detail] at 0), where the cycle is played too fast to
/// follow: the whole mRNA with the ribosome running along it, and the chain
/// so far as rows of beads that fill. [detail] between the two turns one
/// picture into the other.
///
/// Geometry and motion come from the same state for playback and the chain's
/// flight, and everything drawn is a continuous function of `t`: nothing is
/// there in one frame and gone in the next without travelling off the canvas
/// or shrinking away ([marksAt] is how a test holds that).
class TranslationPainter extends CustomPainter {
  TranslationPainter({
    required this.timeline,
    required this.at,
    required this.inks,
    this.detail,
    this.picked,
    super.repaint,
    this.trailing = 48,
  });

  final TranslationTimeline timeline;
  final double Function() at;
  final TranslationInks inks;

  /// How much of the cutaway is drawn at a `t`, 1 to 0; null for the cutaway
  /// throughout.
  final double Function(double t)? detail;

  /// What the reader tapped, to be marked; null with nothing tapped.
  final TranslationPick? Function()? picked;
  final int trailing;

  static const double pitch = 21;
  static const double tile = 20;
  static const double utrTile = 0.2;
  static const double utrInk = 0.67;
  static const double residueRadius = 8;
  static const double beadRadius = 2.8;

  /// How tall a tRNA's anticodon is drawn, its three letters each over the
  /// codon letter it pairs with.
  static const double anticodonHeight = 17;

  /// How far ahead of the P site the ribosome's leading edge is, in bases,
  /// and how far upstream of its junction an exon junction complex sits.
  static const double leadingEdge = 6.5;
  static const int ejcUpstream = 22;

  /// Over how many bases of the ribosome's advance a complex it has reached
  /// is knocked off, and how far it drifts, up and ahead, as it shrinks to
  /// nothing: gone somewhere, as a cell leaving the walk's page goes.
  static const double ejcLeaving = 9;
  static const Offset ejcDrift = Offset(34, -52);

  /// Over how many of the trail's last places a bead shrinks away.
  static const double trailFade = 6;

  /// Playback and the flight use the same apparent residue size on small
  /// viewports, so a bead does not jump in size at the handoff.
  static double viewportScale(Size size) => size.isEmpty
      ? 1
      : math.min(1.0, math.min(size.width / 340, size.height / 420));

  final Paint _fill = Paint();
  final Paint _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final Map<(String, int, int), ui.Paragraph> _glyphs =
      <(String, int, int), ui.Paragraph>{};
  late final Float32List _beads = Float32List(
    2 * (TranslationTimeline.tunnelCapacity + trailing + 3),
  );
  _FarLayout? _far;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final double t = at();
    final double near = (detail?.call(t) ?? 1).clamp(0.0, 1.0);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (near >= 1) {
      _paintNear(canvas, size, t);
    } else if (near <= 0) {
      _paintFar(canvas, size, t);
    } else {
      // One picture turning into the other: the cutaway falls away as the
      // whole mRNA comes up round the ribosome.
      final _FarLayout far = _farOf(size);
      final Offset icon = far.ribosomeAt(timeline.alongAt(t));
      final _Frame f = _Frame(size, timeline.stateAt(t));
      final Offset centre = f.toScreen(Offset(f.cx, f.mrnaY - 60));
      final Paint veil = Paint();
      canvas.saveLayer(
        Offset.zero & size,
        veil..color = Colors.black.withValues(alpha: 1 - near),
      );
      _scaleAbout(canvas, icon, 1 + 0.5 * near);
      _paintFar(canvas, size, t);
      canvas.restore();
      canvas.saveLayer(
        Offset.zero & size,
        veil..color = Colors.black.withValues(alpha: near),
      );
      _scaleAbout(canvas, centre, 0.7 + 0.3 * near);
      _paintNear(canvas, size, t);
      canvas.restore();
    }
    canvas.restore();
  }

  static void _scaleAbout(Canvas canvas, Offset about, double scale) {
    canvas.translate(about.dx, about.dy);
    canvas.scale(scale);
    canvas.translate(-about.dx, -about.dy);
  }

  void _paintNear(Canvas canvas, Size size, double t) {
    final TranslationState s = timeline.stateAt(t);
    final _Frame f = _Frame(size, s);
    final TranslationPick? pick = picked?.call();
    canvas.save();
    canvas.translate(f.origin.dx, f.origin.dy);
    canvas.scale(f.scale);
    _drawSubunits(canvas, f, s);
    _drawMrna(canvas, f, pick);
    _drawJunctions(canvas, f, s);
    for (final (TrnaSlot? slot, _TrnaRole role) in <(TrnaSlot?, _TrnaRole)>[
      (s.outgoing, _TrnaRole.outgoing),
      (s.e, _TrnaRole.e),
      (s.p, _TrnaRole.p),
      (s.a, _TrnaRole.a),
      (s.incoming, _TrnaRole.incoming),
    ]) {
      if (slot != null) {
        _drawTrna(canvas, f, s, slot, role, pick);
      }
    }
    _drawReleaseFactor(canvas, f, s);
    _drawChain(canvas, f, s, pick);
    _drawLabels(canvas, f, s);
    canvas.restore();
  }

  // ------------------------------------------------------------ the machinery

  void _drawSubunits(Canvas canvas, _Frame f, TranslationState s) {
    if (s.largeSubunit > 0) {
      final Rect box = f.largeSubunit.shift(Offset(0, -f.lift));
      final Color color = inks.largeSubunit;
      _fading(canvas, box.inflate(14), s.largeSubunit, () {
        canvas.save();
        canvas.translate(box.left, box.top);
        canvas.scale(
          box.width / _Shapes.largeBox.width,
          box.height / _Shapes.largeBox.height,
        );
        _flat(
          canvas,
          _Shapes.large,
          color,
          depth: _Shapes.depth,
          seams: _Shapes.largeSeams,
        );
        // The cut face: the hall the tRNAs stand in, a step under the walls.
        final Color hall = TranslationInks.edgeOf(color);
        canvas.drawPath(_Shapes.hall, _fill..color = hall);
        canvas.restore();
        // The exit tunnel, from the catalytic centre to the outside.
        final Path tunnel = f.tunnelPath.shift(Offset(0, -f.lift));
        _line
          ..strokeWidth = 16.6
          ..color = Color.lerp(color, Colors.black, 0.75)!;
        canvas.drawPath(tunnel, _line);
        _line
          ..strokeWidth = 15
          ..color = hall;
        canvas.drawPath(tunnel, _line);
      });
    }
    if (s.smallSubunit > 0) {
      final Rect box = f.smallSubunit.shift(Offset(0, f.drop));
      final Color color = inks.smallSubunit;
      _fading(canvas, box.inflate(24), s.smallSubunit, () {
        // The channel the mRNA lies in, a step under the face.
        final RRect channel = RRect.fromLTRBR(
          box.left + 8,
          box.top - 19,
          box.right - 8,
          box.top + 12,
          const Radius.circular(8),
        );
        canvas.drawRRect(
          channel,
          _fill..color = TranslationInks.sideOf(color),
        );
        canvas.drawRRect(
          channel,
          _line
            ..strokeWidth = 0.8
            ..color = TranslationInks.edgeOf(color),
        );
        canvas.save();
        canvas.translate(box.left, box.top);
        canvas.scale(
          box.width / _Shapes.smallBox.width,
          box.height / _Shapes.smallBox.height,
        );
        _flat(
          canvas,
          _Shapes.small,
          color,
          depth: _Shapes.depth,
          seams: _Shapes.smallSeams,
        );
        canvas.restore();
      });
    }
  }

  /// [draw] at [strength]: as it is at 1, through a layer below that. Only a
  /// subunit joining or parting is ever between the two.
  void _fading(
    Canvas canvas,
    Rect bounds,
    double strength,
    VoidCallback draw,
  ) {
    if (strength >= 0.999) {
      draw();
      return;
    }
    canvas.saveLayer(
      bounds,
      Paint()..color = Colors.black.withValues(alpha: strength),
    );
    draw();
    canvas.restore();
  }

  void _drawMrna(Canvas canvas, _Frame f, TranslationPick? pick) {
    // A continuous sugar-phosphate backbone with a gentle bend outside the
    // decoding groove; the three codons in the groove stay aligned.
    final Path backbone = Path();
    for (double x = 0; x <= f.width + 4; x += 4) {
      final double y = f.baseY(x) + 12;
      if (x == 0) {
        backbone.moveTo(x, y);
      } else {
        backbone.lineTo(x, y);
      }
    }
    _line
      ..strokeWidth = 3
      ..color = Color.lerp(inks.nucleotides.cytosine, inks.background, 0.48)!;
    canvas.drawPath(backbone, _line);
    final int first = math.max(0, f.baseAt(0).floor() - 1);
    final int last = math.min(
      timeline.mrna.length - 1,
      f.baseAt(f.width).ceil() + 1,
    );
    for (int i = first; i <= last; i++) {
      final String base = timeline.rna[i];
      final bool translated =
          i >= timeline.cdsStart && i < timeline.stopCodonStart + 3;
      final bool start = i >= timeline.cdsStart && i < timeline.cdsStart + 3;
      final bool stop =
          i >= timeline.stopCodonStart && i < timeline.stopCodonStart + 3;
      final double x = f.xOf(i);
      final Rect box = Rect.fromCenter(
        center: Offset(x, f.baseY(x)),
        width: tile,
        height: tile,
      );
      _fill.color = start
          ? inks.anatomy.roleStartCodon
          : stop
          ? inks.anatomy.roleStopCodon
          : Color.lerp(
              inks.background,
              inks.anatomy.baseTile,
              translated ? 1 : utrTile,
            )!;
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(4)),
        _fill,
      );
      final Color color = start || stop
          ? inks.ink
          : Color.lerp(
              inks.background,
              inks.nucleotides.forBase(base),
              translated ? 1 : utrInk,
            )!;
      _letter(canvas, base, color, box.center, 12);
    }
    // What was tapped: a codon's three tiles, or one base outside the frame.
    final (int, int)? marked = switch (pick) {
      CodonPick(:final int codon) => (
        timeline.cdsStart + 3 * (codon - 1),
        timeline.cdsStart + 3 * codon - 1,
      ),
      BasePick(:final int base) => (base, base),
      _ => null,
    };
    if (marked case (final int from, final int to)) {
      final double left = f.xOf(from) - tile / 2 - 1.5;
      final double right = f.xOf(to) + tile / 2 + 1.5;
      if (right > 0 && left < f.width) {
        final double y = f.baseY((left + right) / 2);
        _outline(
          canvas,
          RRect.fromLTRBR(
            left,
            y - tile / 2 - 1.5,
            right,
            y + tile / 2 + 1.5,
            const Radius.circular(5),
          ),
        );
      }
    }
  }

  /// The tracer's line round what the reader tapped, as the walk draws it
  /// round a square.
  void _outline(Canvas canvas, RRect shape) {
    canvas.drawRRect(
      shape,
      _line
        ..strokeWidth = 2
        ..color = inks.anatomy.tracer,
    );
  }

  /// How far the complex upstream of [junction] has been knocked off with the
  /// ribosome at [ribosome]: 0 until its leading edge reaches it, 1 once it
  /// is [ejcLeaving] bases on.
  static double ejcLeft(double ribosome, int junction) =>
      ((ribosome + leadingEdge - (junction - ejcUpstream)) / ejcLeaving).clamp(
        0.0,
        1.0,
      );

  void _drawJunctions(Canvas canvas, _Frame f, TranslationState s) {
    final Color color = inks.ejc;
    for (final int junction in timeline.junctions) {
      // An exon junction complex sits some twenty bases upstream of where
      // two exons were joined. The ribosome's leading edge knocks it off, up
      // and ahead, out of the canvas.
      if (junction - ejcUpstream < 0 ||
          junction > timeline.stopCodonStart + 3) {
        continue;
      }
      final double x = f.xOf(junction - ejcUpstream);
      final double gone = _Frame.smooth(ejcLeft(s.ribosome, junction));
      if (gone >= 1 || x < -80 || x > f.width + 40) continue;
      final Offset at =
          Offset(x, f.baseY(x) - tile / 2 - 1) + ejcDrift * gone;
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.scale(1 - gone);
      _flat(canvas, _Shapes.ejc, color);
      canvas.restore();
      _label(
        canvas,
        'EJC',
        inks.quiet.withValues(alpha: 1 - gone),
        at.translate(0, -19),
        8,
      );
    }
  }

  static TrnaSlot? _holder(TranslationState s) {
    for (final TrnaSlot? slot in <TrnaSlot?>[s.p, s.a]) {
      if (slot != null && slot.charged && slot.codon == s.residues) return slot;
    }
    return null;
  }

  static Path _spine(List<Offset> points) {
    final Path path = Path()..moveTo(points.first.dx, points.first.dy);
    for (int i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    return path;
  }

  void _drawTrna(
    Canvas canvas,
    _Frame f,
    TranslationState s,
    TrnaSlot slot,
    _TrnaRole role,
    TranslationPick? pick,
  ) {
    final _Trna shape = f.trna(slot, role);
    if (shape.centre < -60 || shape.centre > f.width + 60) return;
    final int codonStart = timeline.cdsStart + 3 * (slot.codon - 1);
    final Color color = inks.trna;
    // The tertiary L: the anticodon stem up to the elbow, and the acceptor
    // arm out to the end that carries the amino acid.
    _flatLine(canvas, _spine(shape.spine), color, 11);
    // The anticodon, written 3′ to 5′ so that each letter stands over the
    // codon letter it pairs with.
    final RRect foot = RRect.fromRectAndRadius(
      shape.anticodon,
      const Radius.circular(5),
    );
    canvas.drawRRect(foot, _fill..color = TranslationInks.sideOf(color));
    canvas.drawRRect(
      foot,
      _line
        ..strokeWidth = 0.8
        ..color = TranslationInks.edgeOf(color),
    );
    for (int i = 0; i < 3; i++) {
      final double x = shape.centre + (i - 1) * pitch;
      final String base = TranslationTimeline.anticodonBase(
        timeline.mrna[codonStart + i],
      );
      _letter(
        canvas,
        base,
        Color.lerp(inks.nucleotides.forBase(base), inks.ink, 0.3)!,
        Offset(x, shape.bottom - anticodonHeight / 2),
        11,
      );
      if (shape.paired > 0) {
        // The pair's hydrogen bonds: three between G and C, two between A
        // and U, drawn in as the anticodon comes down onto the codon.
        final int bonds = base == 'G' || base == 'C' ? 3 : 2;
        final double top = shape.bottom + 1.5;
        final double foot = f.baseY(x) - tile / 2 - 1.5;
        _line
          ..strokeWidth = 1.4
          ..color = inks.ink.withValues(alpha: 0.85 * shape.paired);
        for (int b = 0; b < bonds; b++) {
          final double bx = x + (b - (bonds - 1) / 2) * 3.6;
          canvas.drawLine(Offset(bx, top), Offset(bx, foot), _line);
        }
      }
    }
    if (pick case TrnaPick(:final int codon) when codon == slot.codon) {
      _outline(canvas, foot.inflate(1.5));
    }
    if (!slot.charged || slot.codon > timeline.protein.length) return;
    if (identical(slot, _holder(s))) {
      // A short ester linkage at the 3′ acceptor tip, kept attached while
      // the chain transfers toward the incoming amino acid.
      final Offset attached = f.chainAt(s.chainShift);
      _line
        ..color = color.withValues(
          alpha:
              1 - (s.phase == TranslationPhase.peptideBond ? s.chainShift : 0),
        )
        ..strokeWidth = 2.2;
      canvas.drawLine(shape.acceptor, attached, _line);
    } else if (slot.codon > s.residues) {
      _residue(
        canvas,
        shape.acceptor,
        residueRadius,
        timeline.protein[slot.codon - 1],
      );
    }
  }

  void _drawReleaseFactor(Canvas canvas, _Frame f, TranslationState s) {
    if (s.releaseFactor <= 0) return;
    // In from the 3′ side, as a tRNA comes, and out the same way.
    final double away = 1 - s.releaseFactor;
    final Offset at = Offset(
      f.siteCentre(2) + away * (_Frame.waitAside + f.far),
      f.mrnaY - 12 - away * 60,
    );
    if (at.dx > f.width + 60) return;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    _flat(canvas, _Shapes.factor, inks.releaseFactor);
    canvas.restore();
    _label(canvas, 'eRF1', inks.ink, at.translate(2, -40), 9);
  }

  // ------------------------------------------------------------ the chain

  /// How much of its size the bead [past] places beyond the tunnel's mouth
  /// is drawn at, with [shown] places of trail: whole, but shrinking away
  /// over the trail's last few.
  static double trailShare(double past, double shown) =>
      ((shown - past) / trailFade).clamp(0.0, 1.0);

  void _drawChain(
    Canvas canvas,
    _Frame f,
    TranslationState s,
    TranslationPick? pick,
  ) {
    if (s.residues == 0) return;
    final double shown = f.shownPast(trailing);
    // The first methionine, once clipped, is not part of the chain.
    final int first = s.metClip >= _metCut ? 1 : 0;
    int drawn = 0;
    int hidden = 0;
    for (int r = s.residues - 1; r >= first; r--) {
      final double depth = s.depthOf(r);
      if (depth > TranslationTimeline.tunnelCapacity + shown) {
        hidden = r + 1 - first;
        break;
      }
      final Offset point = f.chainAt(depth);
      _beads[2 * drawn] = point.dx;
      _beads[2 * drawn + 1] = point.dy;
      drawn++;
    }
    double radiusOf(int i) {
      final double depth = s.depthOf(s.residues - 1 - i);
      return radiusAt(depth) *
          trailShare(depth - TranslationTimeline.tunnelCapacity, shown);
    }

    Offset pointOf(int i) => Offset(_beads[2 * i], _beads[2 * i + 1]);

    _drawSrp(canvas, f, s, shown);
    // Each region's sleeve, behind its beads, in the tint the protein and
    // chains pages name it in: the beads keep their chemistry's colours.
    for (int i = 1; i < drawn; i++) {
      final int r = s.residues - 1 - i;
      final ChainRegion? region = timeline.regionOf(r);
      if (region == null || !identical(region, timeline.regionOf(r + 1))) {
        continue;
      }
      final double width = radiusOf(i) + radiusOf(i - 1) + 5;
      if (width <= 5) continue;
      _line
        ..color = inks.region(region)
        ..strokeWidth = width;
      canvas.drawLine(pointOf(i - 1), pointOf(i), _line);
    }
    _line
      ..color = inks.ink.withValues(alpha: 0.3)
      ..strokeWidth = 2.4;
    for (int i = 1; i < drawn; i++) {
      canvas.drawLine(pointOf(i - 1), pointOf(i), _line);
    }
    for (int i = drawn - 1; i >= 0; i--) {
      final int r = s.residues - 1 - i;
      final double radius = radiusOf(i);
      if (radius <= 0) continue;
      _residue(canvas, pointOf(i), radius, timeline.protein[r]);
      if (pick case ResiduePick(:final int residue) when residue == r) {
        canvas.drawCircle(
          pointOf(i),
          math.max(radius, 5) + 2,
          _line
            ..strokeWidth = 2
            ..color = inks.anatomy.tracer,
        );
      }
    }
    _drawRegionNames(canvas, f, s, drawn, shown);
    _drawMetClip(canvas, f, s, shown);
    if (hidden > 0) {
      final Offset end = f.trail(shown);
      _letter(
        canvas,
        '+${grouped(hidden)}',
        inks.quiet.withValues(alpha: math.min(1, hidden / 3)),
        end.translate(0, -20),
        10,
      );
    }
  }

  /// Each region's name beside the middle of what is out of the tunnel of
  /// it, in its tint: it comes as the region's fourth and fifth residues
  /// leave the tunnel, and goes as its last ones near the trail's end.
  void _drawRegionNames(
    Canvas canvas,
    _Frame f,
    TranslationState s,
    int drawn,
    double shown,
  ) {
    for (final ChainRegion region in timeline.regions) {
      if (region.last >= s.residues && region.first >= s.residues) continue;
      final double firstPast =
          s.depthOf(region.first) - TranslationTimeline.tunnelCapacity;
      final double lastPast =
          s.depthOf(math.min(region.last, s.residues - 1)) -
          TranslationTimeline.tunnelCapacity;
      final double strength = math.min(
        ((firstPast - 3) / 2).clamp(0.0, 1.0),
        ((shown - lastPast - 3) / 2).clamp(0.0, 1.0),
      );
      if (strength <= 0) continue;
      // The drawn beads of this region that are out of the tunnel, as
      // indices back from the newest residue.
      final int nearest = math.max(
        s.residues - 1 - region.last,
        (TranslationTimeline.tunnelCapacity - s.chainShift).ceil(),
      );
      final int furthest = math.min(s.residues - 1 - region.first, drawn - 2);
      final int middle = (nearest + furthest) ~/ 2;
      if (middle < 1 || middle + 1 >= drawn) continue;
      final Offset at = Offset(_beads[2 * middle], _beads[2 * middle + 1]);
      final Offset along =
          Offset(_beads[2 * middle + 2], _beads[2 * middle + 3]) -
          Offset(_beads[2 * middle - 2], _beads[2 * middle - 1]);
      final double length = math.max(1, along.distance);
      // Off the chain on the side away from the ribosome.
      Offset normal = Offset(-along.dy / length, along.dx / length);
      if (normal.dy > 0) normal = -normal;
      // A chip in the region's tint, as the walk's name bands are, its name
      // in whichever of the ground and the ink shows on it.
      final Color tint = inks.region(region);
      _label(
        canvas,
        region.name,
        (tint.computeLuminance() > 0.24 ? inks.background : inks.ink)
            .withValues(alpha: strength),
        at + normal * 24,
        9,
        within: f.width,
        plate: tint.withValues(alpha: strength),
      );
    }
  }

  /// Where signal recognition particle is, how much of its size it is drawn
  /// at and how it is turned; null while there is none to draw.
  (Offset, double, double)? _srpAt(_Frame f, TranslationState s, double shown) {
    if (s.srp <= 0 || timeline.signalPeptideLength == 0) return null;
    final int middle = timeline.signalPeptideLength ~/ 2;
    if (middle >= s.residues) return null;
    final double past =
        s.depthOf(middle) - TranslationTimeline.tunnelCapacity;
    final double share = trailShare(past, shown);
    if (past < 0 || share <= 0) return null;
    final Offset on = f.trail(past);
    final Offset before = f.trail(math.max(0, past - 1));
    final Offset after = f.trail(past + 1);
    final double away = 1 - _Frame.smooth(s.srp);
    // On the chain's side towards the ribosome: its name's chip has the
    // other.
    final Offset along = after - before;
    final double length = math.max(1, along.distance);
    Offset normal = Offset(-along.dy / length, along.dx / length);
    if (normal.dy < 0) normal = -normal;
    return (
      on + Offset(-0.3 * f.width, -(on.dy + 60)) * away,
      share,
      math.atan2(normal.dx, -normal.dy) * (1 - away),
    );
  }

  /// Signal recognition particle on the signal peptide, once all of it is
  /// out of the tunnel: in from above, and then held to the peptide's middle
  /// as the chain moves on.
  void _drawSrp(Canvas canvas, _Frame f, TranslationState s, double shown) {
    final (Offset, double, double)? placed = _srpAt(f, s, shown);
    if (placed == null) return;
    final (Offset at, double share, double angle) = placed;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(share);
    canvas.rotate(angle);
    _flat(canvas, _Shapes.srp, inks.srp);
    canvas.restore();
    _label(
      canvas,
      'SRP',
      inks.quiet.withValues(alpha: share),
      at + Offset(math.sin(angle), -math.cos(angle)) * 50 * share,
      9,
    );
  }

  /// Where in [TranslationState.metClip] methionine aminopeptidase has
  /// reached the first methionine, and where it has cut it free.
  static const double _metReached = 0.4;
  static const double _metCut = 0.55;

  /// Where methionine aminopeptidase's mouth is, and how much of its size
  /// the methionine in it is drawn at; null while there is none to draw.
  (Offset, double)? _metClipAt(_Frame f, TranslationState s, double shown) {
    if (s.metClip <= 0 || s.metClip >= 1 || s.residues < 2) return null;
    // Where the first residue is, or would be had it not been cut.
    final double past = s.depthOf(0) - TranslationTimeline.tunnelCapacity;
    if (past < 0) return null;
    final Offset met = f.trail(math.min(past, shown));
    final Offset outside = Offset(-50, met.dy - 30);
    final Offset mouth = met.translate(-residueRadius - 1, 0);
    final double q = s.metClip;
    final Offset at = q < _metReached
        ? Offset.lerp(outside, mouth, _Frame.smooth(q / _metReached))!
        : q < _metCut
        ? mouth
        : Offset.lerp(
            mouth,
            outside,
            _Frame.smooth((q - _metCut) / (1 - _metCut)),
          )!;
    return (at, trailShare(past, shown));
  }

  /// Methionine aminopeptidase: in from the left to the chain's first
  /// residue, a cut, and out the way it came with the methionine.
  void _drawMetClip(Canvas canvas, _Frame f, TranslationState s, double shown) {
    final (Offset, double)? placed = _metClipAt(f, s, shown);
    if (placed == null) return;
    final (Offset at, double share) = placed;
    if (s.metClip >= _metCut) {
      // Cut free, the methionine leaves in the enzyme's mouth.
      _residue(
        canvas,
        at.translate(residueRadius + 1, 0),
        residueRadius * share,
        timeline.protein[0],
      );
    }
    canvas.save();
    canvas.translate(at.dx, at.dy);
    _flat(canvas, _Shapes.aminopeptidase, inks.aminopeptidase);
    canvas.restore();
    _label(canvas, 'MetAP', inks.quiet, at.translate(-6, -20), 8);
  }

  void _drawLabels(Canvas canvas, _Frame f, TranslationState s) {
    final Color quiet = inks.quiet.withValues(alpha: 0.8);
    _letter(canvas, '5′', quiet, Offset(15, f.mrnaY + 37), 10);
    _letter(canvas, '3′', quiet, Offset(f.width - 15, f.mrnaY + 37), 10);
    _label(canvas, 'mRNA', quiet, Offset(f.cx, f.mrnaY + 80), 10);
    // Each name comes and goes with what it names, never at a stroke.
    if (s.largeSubunit > 0) {
      for (int site = 0; site < 3; site++) {
        _letter(
          canvas,
          const <String>['E', 'P', 'A'][site],
          inks.quiet.withValues(alpha: s.largeSubunit),
          Offset(f.siteCentre(site), f.mrnaY + 33),
          11,
        );
      }
      // Each subunit's name stands just off its silhouette, and travels with
      // it as it arrives and parts.
      _label(
        canvas,
        '60S',
        inks.quiet.withValues(alpha: s.largeSubunit * 0.8),
        f.largeSubunit.topRight.translate(-16, 16 - f.lift),
        9,
      );
    }
    if (s.smallSubunit > 0) {
      _label(
        canvas,
        '40S',
        inks.quiet.withValues(alpha: s.smallSubunit * 0.8),
        f.smallSubunit.bottomRight.translate(-4, 8 + f.drop),
        9,
      );
    }
    if (s.phase == TranslationPhase.scanning) {
      _label(
        canvas,
        'Initiator tRNA',
        quiet.withValues(
          alpha: 0.8 * (1 - ((s.phaseProgress - 0.85) / 0.15).clamp(0.0, 1.0)),
        ),
        Offset(f.cx + 5, f.mrnaY - 150),
        11,
      );
    }
  }

  // ------------------------------------------------------------ what is where

  /// Where each residue of the chain is on a canvas of [size], or null for
  /// one the cutaway has no room to draw.
  static List<Offset?> chainPositions(
    Size size,
    TranslationState s, {
    int trailing = 48,
  }) {
    if (size.isEmpty) return List<Offset?>.filled(s.residues, null);
    final _Frame f = _Frame(size, s);
    final double shown = f.shownPast(trailing);
    return <Offset?>[
      for (int r = 0; r < s.residues; r++)
        if (s.depthOf(r) > TranslationTimeline.tunnelCapacity + shown ||
            (r == 0 && s.metClip >= _metCut))
          null
        else
          f.toScreen(f.chainAt(s.depthOf(r))),
    ];
  }

  static double radiusAt(double depth) {
    // No size pop at the tunnel mouth: beads expand over the final two
    // compressed positions as they emerge into the free chain.
    if (depth >= TranslationTimeline.tunnelCapacity - 2) {
      final double u = ((depth - TranslationTimeline.tunnelCapacity + 2) / 2)
          .clamp(0.0, 1.0);
      return beadRadius + (residueRadius - beadRadius) * u;
    }
    return residueRadius +
        (beadRadius - residueRadius) * ((depth - 1.5).clamp(0.0, 1.0));
  }

  /// What a tap at [point] on a canvas of [size] lands on at [t], drawn at
  /// [detail]: a tRNA, a residue, a codon, or a base outside the coding
  /// sequence; null for anything else, and while one picture turns into the
  /// other.
  TranslationPick? pickAt(Size size, double t, Offset point) {
    final double near = (detail?.call(t) ?? 1).clamp(0.0, 1.0);
    if (size.isEmpty || (near > 0 && near < 1)) return null;
    if (near <= 0) {
      return _farOf(size).pickAt(point, timeline.madeAt(t));
    }
    final TranslationState s = timeline.stateAt(t);
    final _Frame f = _Frame(size, s);
    final Offset at = f.toFrame(point);
    for (final (TrnaSlot? slot, _TrnaRole role) in <(TrnaSlot?, _TrnaRole)>[
      (s.incoming, _TrnaRole.incoming),
      (s.a, _TrnaRole.a),
      (s.p, _TrnaRole.p),
      (s.e, _TrnaRole.e),
      (s.outgoing, _TrnaRole.outgoing),
    ]) {
      if (slot == null) continue;
      final _Trna shape = f.trna(slot, role);
      if (shape.anticodon.inflate(3).contains(at) ||
          _distanceTo(shape.spine, at) <= 11 ||
          (slot.charged &&
              slot.codon > s.residues &&
              slot.codon <= timeline.protein.length &&
              (shape.acceptor - at).distance <= residueRadius + 3)) {
        return TrnaPick(slot.codon);
      }
    }
    // The nearest bead within a finger's reach of the tap.
    final List<Offset?> chain = chainPositions(size, s, trailing: trailing);
    int? nearest;
    double reach = 14 * f.scale;
    for (int r = 0; r < chain.length; r++) {
      final Offset? bead = chain[r];
      if (bead == null) continue;
      final double distance = (bead - point).distance;
      if (distance < reach) {
        reach = distance;
        nearest = r;
      }
    }
    if (nearest != null) {
      return ResiduePick(nearest);
    }
    if ((at.dy - f.baseY(at.dx)).abs() <= tile / 2 + 6) {
      return _baseOrCodon(f.baseAt(at.dx).round() - 1 + 1);
    }
    return null;
  }

  /// The codon mRNA base [base] is in, or the base itself outside the coding
  /// sequence; null off the mRNA's ends.
  TranslationPick? _baseOrCodon(int base) {
    if (base < 0 || base >= timeline.mrna.length) return null;
    if (base < timeline.cdsStart || base >= timeline.stopCodonStart + 3) {
      return BasePick(base);
    }
    return CodonPick((base - timeline.cdsStart) ~/ 3 + 1);
  }

  static double _distanceTo(List<Offset> line, Offset point) {
    double best = double.infinity;
    for (int i = 1; i < line.length; i++) {
      final Offset a = line[i - 1];
      final Offset ab = line[i] - a;
      final double length = ab.distanceSquared;
      final double u = length == 0
          ? 0
          : (((point - a).dx * ab.dx + (point - a).dy * ab.dy) / length).clamp(
              0.0,
              1.0,
            );
      best = math.min(best, (a + ab * u - point).distance);
    }
    return best;
  }

  /// Everything that moves or comes and goes, as drawn on a canvas of [size]
  /// at [t]: each tRNA, factor and complex, the chain's ends and, from
  /// further off, the ribosome and the chain's leading edge. A test walks
  /// these frame by frame: a thing may leave only by crossing the canvas's
  /// edge or by its strength falling smoothly to nothing.
  List<TranslationMark> marksAt(Size size, double t) {
    final double near = (detail?.call(t) ?? 1).clamp(0.0, 1.0);
    final List<TranslationMark> marks = <TranslationMark>[];
    if (near < 1) {
      marks.addAll(_farOf(size).marksAt(timeline, t, 1 - near));
    }
    if (near <= 0) {
      return marks;
    }
    final TranslationState s = timeline.stateAt(t);
    final _Frame f = _Frame(size, s);
    void mark(String id, Offset frame, [double strength = 1]) =>
        marks.add((id: id, at: f.toScreen(frame), strength: strength * near));
    for (final (TrnaSlot? slot, _TrnaRole role) in <(TrnaSlot?, _TrnaRole)>[
      (s.outgoing, _TrnaRole.outgoing),
      (s.e, _TrnaRole.e),
      (s.p, _TrnaRole.p),
      (s.a, _TrnaRole.a),
      (s.incoming, _TrnaRole.incoming),
    ]) {
      if (slot == null) continue;
      final _Trna shape = f.trna(slot, role);
      mark('trna ${slot.codon}', Offset(shape.centre, shape.bottom - 50));
      if (slot.charged &&
          slot.codon > s.residues &&
          slot.codon <= timeline.protein.length) {
        // The residue it brings, before the chain has it.
        mark('residue ${slot.codon - 1}', shape.acceptor);
      }
    }
    if (s.releaseFactor > 0) {
      final double away = 1 - s.releaseFactor;
      mark(
        'release factor',
        Offset(
          f.siteCentre(2) + away * (_Frame.waitAside + f.far),
          f.mrnaY - 12 - away * 60,
        ),
      );
    }
    if (s.largeSubunit > 0) {
      mark('60S', f.largeSubunit.center.translate(0, -f.lift), s.largeSubunit);
    }
    if (s.smallSubunit > 0) {
      mark('40S', f.smallSubunit.center.translate(0, f.drop), s.smallSubunit);
    }
    for (final int junction in timeline.junctions) {
      if (junction - ejcUpstream < 0 ||
          junction > timeline.stopCodonStart + 3) {
        continue;
      }
      final double x = f.xOf(junction - ejcUpstream);
      final double gone = _Frame.smooth(ejcLeft(s.ribosome, junction));
      if (gone >= 1 || x < -80 || x > f.width + 40) continue;
      mark(
        'ejc $junction',
        Offset(x, f.baseY(x) - tile / 2 - 1) + ejcDrift * gone,
        1 - gone,
      );
    }
    final double shown = f.shownPast(trailing);
    for (int r = s.metClip >= _metCut ? 1 : 0; r < s.residues; r++) {
      final double depth = s.depthOf(r);
      if (depth > TranslationTimeline.tunnelCapacity + shown) continue;
      final double share = trailShare(
        depth - TranslationTimeline.tunnelCapacity,
        shown,
      );
      if (share <= 0) continue;
      mark('residue $r', f.chainAt(depth), share);
    }
    if (_metClipAt(f, s, shown) case (final Offset at, final double share)) {
      mark('aminopeptidase', at);
      if (s.metClip >= _metCut) {
        mark('residue 0', at.translate(residueRadius + 1, 0), share);
      }
    }
    if (_srpAt(f, s, shown) case (final Offset at, final double share, _)) {
      mark('srp', at, share);
    }
    return marks;
  }

  // ------------------------------------------------------------ words

  void _letter(
    Canvas canvas,
    String text,
    Color ink,
    Offset centre,
    double size,
  ) => _label(canvas, text, ink, centre, size, mono: true);

  void _label(
    Canvas canvas,
    String text,
    Color ink,
    Offset centre,
    double size, {
    bool mono = false,
    double? within,
    Color? plate,
  }) {
    // Bound the cache through alpha quantisation: arrivals do not allocate
    // a paragraph for every distinct animation tick.
    final Color quantized = ink.withValues(alpha: (ink.a * 24).round() / 24);
    final int style = (size * 2).round() * 2 + (mono ? 1 : 0);
    if (_glyphs.length > 600) {
      _glyphs.clear();
    }
    final ui.Paragraph paragraph = _glyphs.putIfAbsent(
      (text, quantized.toARGB32(), style),
      () {
        final ui.ParagraphBuilder builder =
            ui.ParagraphBuilder(
                ui.ParagraphStyle(
                  textAlign: TextAlign.center,
                  fontFamily: mono
                      ? AppTypography.monoFamily
                      : AppTypography.sansFamily,
                  fontSize: size,
                ),
              )
              ..pushStyle(
                ui.TextStyle(color: quantized, fontWeight: FontWeight.w500),
              )
              ..addText(text);
        return builder.build()
          ..layout(const ui.ParagraphConstraints(width: 160));
      },
    );
    // A name kept [within] the canvas is moved in from an edge it would
    // cross, never cut by it.
    final double half = paragraph.longestLine / 2 + 4;
    final double x = within == null || within < 2 * half
        ? centre.dx
        : centre.dx.clamp(half, within - half);
    if (plate != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x, centre.dy),
            width: paragraph.longestLine + 10,
            height: paragraph.height + 4,
          ),
          const Radius.circular(5),
        ),
        _fill..color = plate,
      );
    }
    canvas.drawParagraph(
      paragraph,
      Offset(x - 80, centre.dy - paragraph.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant TranslationPainter old) =>
      old.timeline != timeline ||
      old.inks != inks ||
      old.trailing != trailing ||
      old.detail != detail ||
      old.picked != picked ||
      old.at() != at();

  static String describe(TranslationTimeline timeline, TranslationState s) {
    final String where = switch (s.phase) {
      TranslationPhase.scanning =>
        'The small subunit is scanning the 5 prime UTR',
      TranslationPhase.joining =>
        'The large subunit is joining at the start codon',
      TranslationPhase.releaseFactor ||
      TranslationPhase.release ||
      TranslationPhase.dissociation => 'Termination at the stop codon',
      _ =>
        'Codon ${s.codon}, ${AminoAcids.nameOf(timeline.protein[s.codon - 1])}',
    };
    return '$where. ${s.residues} of ${timeline.protein.length} residues made.';
  }
}
