part of 'translation_painter.dart';

/// The translation from further off, laid out for one canvas: the whole
/// mRNA as a track across it, and the whole chain as rows of beads above the
/// track, in reading order as the protein page lays its squares.
///
/// Nothing in it moves but the ribosome along the track and the edge the
/// beads have been made up to: a bead's place is fixed, so however fast the
/// stretch is played there is nothing to strobe.
final class _FarLayout {
  _FarLayout(this.size, TranslationTimeline timeline)
    : bases = timeline.mrna.length,
      residues = timeline.protein.length,
      cdsStart = timeline.cdsStart {
    final double areaWidth = size.width - 2 * margin;
    final double areaHeight = math.max(
      24,
      trackY - _Shapes.largeBox.height * iconScale - 34 - blockTop,
    );
    // The largest bead, to twelve points, at which every residue has a place.
    double side = math
        .sqrt(areaWidth * areaHeight / residues)
        .clamp(2.0, 12.0)
        .floorToDouble();
    while (side > 2 &&
        (residues / (areaWidth / side).floor()).ceil() * side > areaHeight) {
      side -= 1;
    }
    cell = side;
    columns = math.max(1, (areaWidth / cell).floor());
    rows = (residues / columns).ceil();
    blockLeft = (size.width - columns * cell) / 2;
    blockBottom = blockTop + areaHeight;
  }

  final Size size;
  final int bases;
  final int residues;
  final int cdsStart;

  static const double margin = 16;
  static const double blockTop = 14;

  /// The ribosome, drawn at this share of the cutaway's size.
  static const double iconScale = 0.13;

  /// Over how many points of the ribosome's travel a complex it has reached
  /// lifts off the track.
  static const double ejcLeaving = 18;

  late final double cell;
  late final int columns;
  late final int rows;
  late final double blockLeft;
  late final double blockBottom;

  /// The mRNA lies where the cutaway's does, so that it keeps its height as
  /// one picture turns into the other.
  late final double trackY = () {
    final double scale = TranslationPainter.viewportScale(size);
    final double height = math.min(500, size.height / scale);
    return (size.height - height * scale) / 2 + (height - 90) * scale;
  }();
  double get trackLeft => margin + 12;
  double get trackRight => size.width - margin - 12;
  double get perBase => (trackRight - trackLeft) / bases;
  double xOf(num base) => trackLeft + base * perBase;

  /// The rows are stood on the block's foot, so that a short chain sits just
  /// over the ribosome that makes it.
  double get rowsTop => blockBottom - rows * cell;

  Offset beadAt(int residue) => Offset(
    blockLeft + (residue % columns + 0.5) * cell,
    rowsTop + (residue ~/ columns + 0.5) * cell,
  );

  double get beadRadius => math.max(0.9, cell / 2 - math.max(0.6, cell * 0.14));

  /// Where the ribosome is, with its P site [along] the mRNA.
  Offset ribosomeAt(double along) => Offset(xOf(along + 1.5), trackY);

  /// What has been made of the chain, as up to two boxes: the whole rows,
  /// and the row being filled, up to its leading edge.
  List<Rect> madeBoxes(double made) {
    final int whole = (made / columns).floor().clamp(0, rows);
    final double partial = made - whole * columns;
    return <Rect>[
      if (whole > 0)
        Rect.fromLTWH(blockLeft, rowsTop, columns * cell, whole * cell),
      if (partial > 0 && whole < rows)
        Rect.fromLTWH(blockLeft, rowsTop + whole * cell, partial * cell, cell),
    ];
  }

  /// The chain's leading edge: where the bead being made stands.
  Offset edgeAt(double made) {
    final double at = made.clamp(0.0, residues - 1e-6);
    final int row = (at / columns).floor();
    return Offset(
      blockLeft + (at - row * columns) * cell,
      rowsTop + (row + 0.5) * cell,
    );
  }

  TranslationPick? pickAt(Offset point, double made) {
    if (point.dy >= rowsTop &&
        point.dy < blockBottom &&
        point.dx >= blockLeft &&
        point.dx < blockLeft + columns * cell) {
      final int residue =
          ((point.dy - rowsTop) / cell).floor() * columns +
          ((point.dx - blockLeft) / cell).floor();
      return residue < made.floor() ? ResiduePick(residue) : null;
    }
    if ((point.dy - trackY).abs() <= 22 &&
        point.dx >= trackLeft &&
        point.dx <= trackRight) {
      final int base = ((point.dx - trackLeft) / perBase).floor().clamp(
        0,
        bases - 1,
      );
      final int stop = cdsStart + 3 * residues;
      if (base < cdsStart || base >= stop + 3) {
        return BasePick(base);
      }
      return CodonPick((base - cdsStart) ~/ 3 + 1);
    }
    return null;
  }

  List<TranslationMark> marksAt(
    TranslationTimeline timeline,
    double t,
    double strength,
  ) {
    final double along = timeline.alongAt(t);
    final Offset ribosome = ribosomeAt(along);
    return <TranslationMark>[
      (id: 'far ribosome', at: ribosome, strength: strength),
      (id: 'far chain', at: edgeAt(timeline.madeAt(t)), strength: strength),
      for (final int junction in timeline.junctions)
        if (junction - TranslationPainter.ejcUpstream >= 0 &&
            junction <= timeline.stopCodonStart + 3)
          if (ejcLeft(ribosome.dx, junction) case final double gone
              when gone < 1)
            (
              id: 'far ejc $junction',
              at: Offset(
                xOf(junction - TranslationPainter.ejcUpstream),
                trackY - 9 - 16 * _Frame.smooth(gone),
              ),
              strength: strength * (1 - _Frame.smooth(gone)),
            ),
    ];
  }

  /// How far the complex upstream of [junction] has lifted off, with the
  /// ribosome drawn at [ribosomeX].
  double ejcLeft(double ribosomeX, int junction) {
    final double leading =
        ribosomeX + _Shapes.largeBox.width * iconScale / 2 - 2;
    return ((leading - xOf(junction - TranslationPainter.ejcUpstream)) /
            ejcLeaving)
        .clamp(0.0, 1.0);
  }

  /// Every bead of the chain, by its chemistry's colour: built once, and
  /// drawn through whatever has been made.
  late final Map<AminoAcidProperty, Path> _beads = <AminoAcidProperty, Path>{};

  /// Every bead, for the places still to be made.
  late final Path _places = Path();

  /// Each region's sleeve: a band behind its beads, row by row.
  late final List<(ChainRegion, Path)> _sleeves = <(ChainRegion, Path)>[];
  bool _built = false;

  void build(TranslationTimeline timeline) {
    if (_built) return;
    _built = true;
    final double radius = beadRadius;
    for (int r = 0; r < residues; r++) {
      final Rect bead = Rect.fromCircle(center: beadAt(r), radius: radius);
      _places.addOval(bead);
      _beads
          .putIfAbsent(AminoAcids.propertyOf(timeline.protein[r]), Path.new)
          .addOval(bead);
    }
    for (final ChainRegion region in timeline.regions) {
      final Path sleeve = Path();
      for (
        int row = region.first ~/ columns;
        row <= region.last ~/ columns;
        row++
      ) {
        final int from = math.max(region.first, row * columns) % columns;
        final int to = math.min(region.last, row * columns + columns - 1) %
            columns;
        sleeve.addRRect(
          RRect.fromLTRBR(
            blockLeft + from * cell,
            rowsTop + row * cell,
            blockLeft + (to + 1) * cell,
            rowsTop + (row + 1) * cell,
            Radius.circular(cell / 2),
          ),
        );
      }
      _sleeves.add((region, sleeve));
    }
  }
}

extension _FarPaint on TranslationPainter {
  _FarLayout _farOf(Size size) {
    final _FarLayout? held = _far;
    if (held != null && held.size == size) {
      return held;
    }
    return _far = _FarLayout(size, timeline);
  }

  void _paintFar(Canvas canvas, Size size, double t) {
    final _FarLayout far = _farOf(size)..build(timeline);
    final TranslationPick? pick = picked?.call();
    final double made = timeline.madeAt(t);
    final double along = timeline.alongAt(t);
    final Offset ribosome = far.ribosomeAt(along);
    final TranslationState s = timeline.stateAt(t);

    // The chain so far: every place it will fill, faint, and what has been
    // made of it in its chemistry's colours over its regions' sleeves.
    canvas.drawPath(
      far._places,
      _fill..color = Color.lerp(inks.background, inks.anatomy.baseTile, 0.9)!,
    );
    canvas.save();
    final Path made_ = Path();
    for (final Rect box in far.madeBoxes(made)) {
      made_.addRect(box);
    }
    canvas.clipPath(made_, doAntiAlias: false);
    for (final (ChainRegion region, Path sleeve) in far._sleeves) {
      canvas.drawPath(sleeve, _fill..color = inks.region(region));
    }
    far._beads.forEach((AminoAcidProperty property, Path beads) {
      canvas.drawPath(beads, _fill..color = inks.anatomy.forProperty(property));
    });
    if (s.metClip >= TranslationPainter._metCut) {
      // The first methionine, clipped: its place is empty again.
      canvas.drawCircle(
        far.beadAt(0),
        far.beadRadius,
        _fill..color = Color.lerp(inks.background, inks.anatomy.baseTile, 0.9)!,
      );
    }
    canvas.restore();
    if (pick case ResiduePick(:final int residue)) {
      canvas.drawCircle(
        far.beadAt(residue),
        far.beadRadius + 2,
        _line
          ..strokeWidth = 2
          ..color = inks.anatomy.tracer,
      );
    }

    // The mRNA, cap to tail: its untranslated ends thin, its coding sequence
    // thick, between the start codon and the stop.
    final double y = far.trackY;
    final double start = far.xOf(timeline.cdsStart);
    final double stop = far.xOf(timeline.stopCodonStart);
    void bar(double from, double to, double height, Color color) =>
        canvas.drawRRect(
          RRect.fromLTRBR(
            from,
            y - height / 2,
            to,
            y + height / 2,
            Radius.circular(height / 2),
          ),
          _fill..color = color,
        );
    bar(far.trackLeft, start, 4, inks.anatomy.roleUtr5);
    bar(stop, far.trackRight, 4, inks.anatomy.roleUtr3);
    bar(start, stop, 8, inks.anatomy.roleCds);
    bar(start, start + math.max(2, 3 * far.perBase), 12, inks.anatomy.roleStartCodon);
    bar(
      stop,
      stop + math.max(2, 3 * far.perBase),
      12,
      inks.anatomy.roleStopCodon,
    );
    canvas.drawCircle(
      Offset(far.trackLeft - 5, y),
      3,
      _fill..color = inks.quiet,
    );
    // Each exon junction's complex, until the ribosome reaches it.
    for (final int junction in timeline.junctions) {
      if (junction - TranslationPainter.ejcUpstream < 0 ||
          junction > timeline.stopCodonStart + 3) {
        continue;
      }
      final double gone = _Frame.smooth(far.ejcLeft(ribosome.dx, junction));
      if (gone >= 1) continue;
      final double x = far.xOf(junction - TranslationPainter.ejcUpstream);
      canvas.drawRRect(
        RRect.fromLTRBR(
          x - 1.5,
          y - 12 - 16 * gone,
          x + 1.5,
          y - 6 - 16 * gone,
          const Radius.circular(1),
        ),
        _fill..color = inks.ejc.withValues(alpha: 1 - gone),
      );
    }
    switch (pick) {
      case CodonPick(:final int codon):
        _farTick(canvas, far, timeline.cdsStart + 3 * (codon - 1) + 1.5);
      case BasePick(:final int base):
        _farTick(canvas, far, base + 0.5);
      case _:
        break;
    }

    // The ribosome, running along it, and a line up to the chain it makes:
    // the small subunit alone until the large one has joined.
    canvas.drawLine(
      ribosome.translate(
        0,
        -_Shapes.largeBox.height * _FarLayout.iconScale - 6,
      ),
      Offset(ribosome.dx, far.blockBottom + 6),
      _line
        ..strokeWidth = 1
        ..color = inks.quiet.withValues(alpha: 0.5 * s.largeSubunit),
    );
    _drawIcon(canvas, ribosome, s.largeSubunit);

    final Color quiet = inks.quiet.withValues(alpha: 0.8);
    _letter(canvas, '5′', quiet, Offset(far.trackLeft - 5, y + 22), 10);
    _letter(canvas, '3′', quiet, Offset(far.trackRight, y + 22), 10);
    _label(canvas, 'mRNA', quiet, Offset(size.width / 2, y + 38), 10);
  }

  void _farTick(Canvas canvas, _FarLayout far, double base) {
    final double x = far.xOf(base);
    canvas.drawLine(
      Offset(x, far.trackY - 9),
      Offset(x, far.trackY + 9),
      _line
        ..strokeWidth = 2
        ..color = inks.anatomy.tracer,
    );
  }

  /// The two subunits as the cutaway draws them, small, about the mRNA at
  /// [at]: the large one over it and the small one under.
  void _drawIcon(Canvas canvas, Offset at, double large) {
    const double k = _FarLayout.iconScale;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(k);
    if (large > 0) {
      _fading(
        canvas,
        Rect.fromLTWH(
          -_Shapes.largeBox.width / 2 - 20,
          -_Shapes.largeBox.height - 40,
          _Shapes.largeBox.width + 40,
          _Shapes.largeBox.height + 80,
        ),
        large,
        () {
          canvas.save();
          canvas.translate(
            -_Shapes.largeBox.width / 2,
            -_Shapes.largeBox.height - 20,
          );
          _flat(
            canvas,
            _Shapes.large,
            inks.largeSubunit,
            depth: _Shapes.depth * 3,
            edge: 0.8 / k,
          );
          canvas.restore();
        },
      );
    }
    canvas.translate(-_Shapes.smallBox.width / 2, 24);
    _flat(
      canvas,
      _Shapes.small,
      inks.smallSubunit,
      depth: _Shapes.depth * 3,
      edge: 0.8 / k,
    );
    canvas.restore();
  }
}
