import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme/anatomy_colors.dart';
import '../../core/theme/app_typography.dart';
import '../anatomy/anatomy_layout.dart';
import '../anatomy/anatomy_motion.dart';
import 'translation_painter.dart';

/// The chain flying from where translation left it into its cells.
///
/// The arithmetic is the walk's own reflow, [AnatomyScene.positionOf], over
/// two sets of points instead of two layouts: a quadratic from start to end
/// bowed sideways by [AnatomyMotion.bow], each residue's clock set off 5′ to
/// 3′ by [AnatomyMotion.staggered] and eased by [AnatomyMotion.ease]. A residue
/// the translation had no room to draw sets off from the end of the trail,
/// and is first drawn as it does.
///
/// Every residue is flat, a disc that squares off into its cell on the way,
/// and the whole chain is one draw: a sheet of that shape at each step from
/// disc to cell, drawn once, and a place and a colour for each residue.
class TranslationFlightPainter extends CustomPainter {
  TranslationFlightPainter({
    required List<Offset?> starts,
    required this.layout,
    required this.letters,
    required this.progress,
    required this.anatomy,
    required this.ground,
    this.startRadius = TranslationPainter.residueRadius,
  }) : _from = _startsOf(starts, letters.length),
       _drawn = <bool>[
         for (int r = 0; r < letters.length; r++)
           r < starts.length && starts[r] != null,
       ],
       _to = _endsOf(layout, letters.length);

  /// How long the flight takes, the chain's first residue to its last.
  static const Duration duration = Duration(milliseconds: 2400);

  /// The smallest a residue is lettered at.
  static const double lettered = 6;

  /// The share of its own flight over which a residue's letter goes as it
  /// sets off, and comes as it lands.
  static const double letterTurn = 0.25;

  final AnatomyLayout layout;
  final String letters;
  final double progress;
  final AnatomyColors anatomy;
  final Color ground;
  final double startRadius;

  final Float32List _from;
  final Float32List _to;

  /// Whether translation's last frame drew each residue.
  final List<bool> _drawn;

  final Paint _sprite = Paint()..filterQuality = FilterQuality.low;
  final Map<(String, int, int), ui.Paragraph> _glyphs =
      <(String, int, int), ui.Paragraph>{};

  /// A residue's shape at each step from a disc to its cell, white, side by
  /// side: drawn once for the app.
  static ui.Image? _sheet;
  static const int _steps = 8;
  static const double _side = 96;

  /// The share of its half-width a residue's corners are rounded by, [local]
  /// of the way into its cell: a disc setting off, the cell's own corner on
  /// landing.
  static double rounding(double local) => 1 - 0.7 * local;

  static ui.Image _sheetOf() {
    final ui.Image? held = _sheet;
    if (held != null) {
      return held;
    }
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    final Paint white = Paint()..color = Colors.white;
    for (int step = 0; step < _steps; step++) {
      // A hair inside its box, so that no step bleeds into the next.
      final Rect box = Rect.fromLTWH(step * _side, 0, _side, _side).deflate(1);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          box,
          Radius.circular(box.width / 2 * rounding(step / (_steps - 1))),
        ),
        white,
      );
    }
    final ui.Picture picture = recorder.endRecording();
    final ui.Image sheet = picture.toImageSync(
      (_steps * _side).round(),
      _side.round(),
    );
    picture.dispose();
    return _sheet = sheet;
  }

  static Float32List _startsOf(List<Offset?> starts, int count) {
    final Float32List points = Float32List(2 * count);
    // Walk back from the C terminus, which is always drawn, so a hidden
    // residue takes the position of the drawn one nearest it along the chain:
    // the end of the trail.
    Offset held = Offset.zero;
    for (int r = count - 1; r >= 0; r--) {
      final Offset? start = r < starts.length ? starts[r] : null;
      if (start != null) {
        held = start;
      }
      points[2 * r] = held.dx;
      points[2 * r + 1] = held.dy;
    }
    return points;
  }

  static Float32List _endsOf(AnatomyLayout layout, int count) {
    final Float32List points = Float32List(2 * count);
    for (int i = 0; i < count; i++) {
      final Offset end = layout.centreOf(i);
      points[2 * i] = end.dx;
      points[2 * i + 1] = end.dy;
    }
    return points;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final int count = letters.length;
    final double side = layout.side;
    final bool cellsLettered = side / 2 >= lettered;
    final Float32List transforms = Float32List(4 * count);
    final Float32List sources = Float32List(4 * count);
    final Int32List colours = Int32List(count);
    final List<(int, Offset, double, double)> named =
        <(int, Offset, double, double)>[];
    int shown = 0;
    for (int i = 0; i < count; i++) {
      final double u = count > 1 ? i / (count - 1) : 0;
      final double local = flightProgress(progress, u);
      // A residue translation had no room for waits under the end of the
      // trail, and is drawn from the moment it sets off.
      if (local <= 0 && !_drawn[i]) {
        continue;
      }
      final Offset at = flightPosition(
        Offset(_from[2 * i], _from[2 * i + 1]),
        Offset(_to[2 * i], _to[2 * i + 1]),
        local,
      );
      if (at.dy < -side || at.dy > size.height + side) {
        continue;
      }
      final double radius = startRadius + (side / 2 - startRadius) * local;
      final double scale = 2 * radius / (_side - 2);
      final int step = (local * (_steps - 1)).round();
      transforms[4 * shown] = scale;
      transforms[4 * shown + 1] = 0;
      transforms[4 * shown + 2] = at.dx - scale * _side / 2;
      transforms[4 * shown + 3] = at.dy - scale * _side / 2;
      sources[4 * shown] = step * _side;
      sources[4 * shown + 1] = 0;
      sources[4 * shown + 2] = (step + 1) * _side;
      sources[4 * shown + 3] = _side;
      colours[shown] = anatomy.forResidue(letters[i]).toARGB32();
      shown++;
      // A letter is read on a residue at rest, not on one in flight: it
      // goes as its residue sets off, and comes as it lands in a cell large
      // enough to carry one.
      final double strength = math.max(
        _drawn[i] ? 1 - local / letterTurn : 0.0,
        cellsLettered ? (local - (1 - letterTurn)) / letterTurn : 0.0,
      );
      if (strength > 0 && radius >= lettered - 1.5) {
        named.add((
          i,
          at,
          radius,
          strength * ((radius - (lettered - 1.5)) / 1.5).clamp(0.0, 1.0),
        ));
      }
    }
    if (shown == 0) {
      return;
    }
    canvas.drawRawAtlas(
      _sheetOf(),
      Float32List.sublistView(transforms, 0, 4 * shown),
      Float32List.sublistView(sources, 0, 4 * shown),
      Int32List.sublistView(colours, 0, shown),
      BlendMode.modulate,
      null,
      _sprite,
    );
    for (final (int i, Offset at, double radius, double share) in named) {
      final int strength = (share.clamp(0.0, 1.0) * 8).round();
      if (strength == 0) {
        continue;
      }
      final String residue = letters[i];
      final ui.Paragraph glyph = _glyphs.putIfAbsent(
        (residue, radius.round(), strength),
        () =>
            (ui.ParagraphBuilder(
                    ui.ParagraphStyle(
                      textAlign: TextAlign.center,
                      fontFamily: AppTypography.monoFamily,
                      fontSize: radius.round() * 1.2,
                    ),
                  )
                  ..pushStyle(
                    ui.TextStyle(
                      color: ground.withValues(alpha: strength / 8),
                    ),
                  )
                  ..addText(residue))
                .build()
              ..layout(const ui.ParagraphConstraints(width: 64)),
      );
      canvas.drawParagraph(glyph, Offset(at.dx - 32, at.dy - glyph.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant TranslationFlightPainter old) =>
      old.progress != progress ||
      old.layout != layout ||
      old.letters != letters ||
      old.anatomy != anatomy ||
      old.startRadius != startRadius;
}

/// How far residue [u] of the chain (0 at the N terminus, 1 at the C) has
/// flown at [t]: the walk's stagger, 5′ first, and its ease.
double flightProgress(double t, double u) =>
    AnatomyMotion.ease(AnatomyMotion.staggered(t, u));

/// Where a residue [local] of the way from [from] to [to] is: the walk's own
/// reflow path, a quadratic bowed sideways by [AnatomyMotion.bow].
Offset flightPosition(Offset from, Offset to, double local) {
  final Offset delta = to - from;
  final Offset control =
      (from + to) / 2 + Offset(-delta.dy, delta.dx) * AnatomyMotion.bow;
  final double inverse = 1 - local;
  return from * (inverse * inverse) +
      control * (2 * inverse * local) +
      to * (local * local);
}
