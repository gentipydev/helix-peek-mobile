import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_typography.dart';
import '../domain/genome_replication.dart';
import '../domain/replication_tour.dart';
import 'replication_camera.dart';
import 'replication_geometry.dart';
import 'replication_inks.dart';
import 'replication_molecules.dart';
import 'replication_proteins.dart';
import 'replication_rings.dart';
import 'replication_staging.dart';
import 'replication_topo.dart';

/// How the scene lies on a canvas at one moment: the camera, the window on
/// the DNA it leaves, and everything staged in it. The painter draws from
/// it, and a tap is read against it.
class SceneLayout {
  SceneLayout._(
    this.moment,
    this.size,
    this.camera,
    this.scale,
    this.crop,
    this.g,
    this.stage,
    this.lower,
  );

  /// The layout of [moment] on a canvas of [size]. [blend] is how far the
  /// camera is between the whole fork (0) and the guided close-ups (1).
  factory SceneLayout.at(
    ReplicationMoment moment,
    Size size, {
    double blend = 1,
    bool showLabels = true,
    bool reducedMotion = false,
  }) {
    final ReplicationCamera camera = ReplicationCamera.at(
      moment,
      blend: blend,
      reducedMotion: reducedMotion,
    );
    final double scale = math.min(size.width / 360, size.height / 600);
    // Let a close-up fill tall phones too. Extend the DNA beyond the viewport
    // instead of showing the ends of the overview's drawing inside the zoom.
    final Rect viewport = Rect.fromCenter(
      center: const Offset(180, 300),
      width: size.width / scale,
      height: size.height / scale,
    );
    final Rect crop = Rect.lerp(
      const Rect.fromLTWH(0, 27, 360, 523),
      viewport,
      ((camera.zoom - 1).abs() / 0.4).clamp(0.0, 1.0),
    )!;
    final ReplicationGeometry g = ReplicationGeometry(
      moment.frame,
      top: camera.centre.dy + (crop.top - 300) / camera.zoom,
      bottom: camera.centre.dy + (crop.bottom - 300) / camera.zoom,
    );
    // Below the origin the lower fork is the upper one turned about it:
    // stage for both halves, draw the upper half, and draw it again turned.
    final double originY = g.yOf(GenomeReplication.origin);
    final bool lower = originY < g.bottom + 30;
    return SceneLayout._(
      moment,
      size,
      camera,
      scale,
      crop,
      g,
      ReplicationStaging(
        moment,
        lower
            ? ReplicationGeometry.like(
                g,
                top: math.min(g.top, originY * 2 - g.bottom),
                bottom: math.max(g.bottom, originY * 2 - g.top),
              )
            : g,
        camera,
        showLabels: showLabels,
        reducedMotion: reducedMotion,
      ),
      lower,
    );
  }

  final ReplicationMoment moment;
  final Size size;
  final ReplicationCamera camera;

  /// Canvas pixels to a design unit, before the camera.
  final double scale;

  /// The window on the scene, in design units.
  final Rect crop;

  /// The upper fork's half, as far as the window shows it.
  final ReplicationGeometry g;
  final ReplicationStaging stage;

  /// Whether the lower fork is in the window too.
  final bool lower;

  double get originY => g.yOf(GenomeReplication.origin);

  /// Where the design's corner lies on the canvas.
  Offset get corner => Offset(
    (size.width - 360 * scale) / 2,
    (size.height - 600 * scale) / 2,
  );

  /// A point of the scene on the canvas.
  Offset onCanvas(Offset scene) => corner + camera.project(scene) * scale;

  /// Every protein in the window, as the upright box its body fills on the
  /// canvas, in the order drawn. The lower fork's are the upper one's turned
  /// about the origin.
  List<ProteinHit> get proteins {
    final double originY = this.originY;
    final double reach = camera.zoom * scale;
    final Rect window = Rect.fromPoints(
      corner + crop.topLeft * scale,
      corner + crop.bottomRight * scale,
    );
    final List<ProteinHit> hits = <ProteinHit>[];
    void add(StagedItem item, ProteinKind kind, Offset half, bool turned) {
      if (item.opacity < 0.5) return;
      final Offset centre = onCanvas(
        turned
            ? Offset(360 - item.centre.dx, originY * 2 - item.centre.dy)
            : item.centre,
      );
      if (!window.contains(centre)) return;
      hits.add(
        ProteinHit(
          kind,
          item.key,
          Rect.fromCenter(
            center: centre,
            width: half.dx * 2 * reach,
            height: half.dy * 2 * reach,
          ),
        ),
      );
    }

    for (final bool turned in <bool>[if (lower) true, false]) {
      for (final StagedItem item in <StagedItem>[
        if (!turned) ...stage.shared,
        ...stage.rings,
        ...stage.items,
      ]) {
        switch (item) {
          case StagedMolecule():
            add(item, item.protein, item.half, turned);
          case StagedRing():
            add(item, item.protein, ringHalf(item.kind), turned);
          case StagedTopo():
            add(
              item,
              ProteinKind.topoisomerase,
              Offset(
                TopoisomeraseShape.size.width / 2,
                TopoisomeraseShape.size.height / 2,
              ),
              turned,
            );
          case StagedDuplexEnd():
          case StagedTrace():
          case StagedBand():
            break;
        }
      }
    }
    return hits;
  }

  /// A ring's outer half-width, and its half-height as seen at its tilt.
  static Offset ringHalf(RingKind kind) => switch (kind) {
    RingKind.pcna => const Offset(27, 16.3),
    RingKind.mcmN => const Offset(30, 17),
    RingKind.mcmC => const Offset(33, 19.2),
    RingKind.orc || RingKind.cdc6 => const Offset(28, 17.8),
    RingKind.rfc => const Offset(18.5, 11.8),
  };

  /// The protein a tap at [position] lands on: the one whose middle is
  /// nearest, among those whose body, or a finger's width round a small
  /// one, holds the tap.
  ProteinHit? proteinAt(Offset position) {
    ProteinHit? best;
    double nearest = double.infinity;
    for (final ProteinHit hit in proteins) {
      final Rect body = hit.bounds;
      final double w = math.max(body.width / 2, minimumReach);
      final double h = math.max(body.height / 2, minimumReach);
      final double x = (position.dx - body.center.dx) / w;
      final double y = (position.dy - body.center.dy) / h;
      final double from = x * x + y * y;
      if (from <= 1 && from <= nearest) {
        nearest = from;
        best = hit;
      }
    }
    return best;
  }

  /// Half the smallest box a tap is read against, in logical pixels.
  static const double minimumReach = 22;
}

/// A protein on the canvas: which it is, and the box its body fills.
@immutable
class ProteinHit {
  const ProteinHit(this.protein, this.key, this.bounds);
  final ProteinKind protein;

  /// Its staging key: the same protein from frame to frame.
  final String key;
  final Rect bounds;
}

class ReplicationScene extends CustomPainter {
  ReplicationScene({
    required this.timeline,
    required this.at,
    required this.molecules,
    required this.inks,
    this.showLabels = true,
    this.followCamera = true,
    this.followBlend,
    this.reducedMotion = false,
    super.repaint,
  });

  final ReplicationTimeline timeline;
  final double Function() at;
  final ReplicationMolecules molecules;
  final ReplicationInks inks;
  final bool showLabels;
  final bool followCamera;

  /// How far the camera is between the whole fork (0) and the guided
  /// close-ups (1) while the reader switches; [followCamera] when absent.
  final double Function()? followBlend;
  final bool reducedMotion;
  final Map<(String, Color, double, FontWeight), TextPainter> _textCache =
      <(String, Color, double, FontWeight), TextPainter>{};

  final Paint _line = Paint()
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;

  /// Square-ended strokes: a base ends flat at its pair's gap.
  final Paint _bar = Paint()
    ..strokeCap = StrokeCap.butt
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;
  final Paint _fill = Paint();

  // The layout last made: a frame painted twice, and a tap on a paused
  // frame, stage nothing again.
  SceneLayout? _layout;
  double _layoutBlend = 1;

  /// The scene's layout at this instant on a canvas of [size].
  SceneLayout layoutFor(Size size) {
    final ReplicationMoment moment = timeline.stateAt(at());
    final double blend = followBlend?.call() ?? (followCamera ? 1 : 0);
    final SceneLayout? last = _layout;
    if (last != null &&
        last.moment == moment &&
        last.size == size &&
        _layoutBlend == blend) {
      return last;
    }
    _layoutBlend = blend;
    return _layout = SceneLayout.at(
      moment,
      size,
      blend: blend,
      showLabels: showLabels,
      reducedMotion: reducedMotion,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final SceneLayout layout = layoutFor(size);
    final ReplicationCamera camera = layout.camera;
    final ReplicationGeometry g = layout.g;
    final ReplicationStaging stage = layout.stage;
    final double scale = layout.scale;
    final double originY = layout.originY;
    _zoom = camera.zoom;
    // Letters come with the close-ups: only where one is large enough on
    // this canvas to be read.
    _lettered = lettering(camera.zoom, scale);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(
      (size.width - 360 * scale) / 2,
      (size.height - 600 * scale) / 2,
    );
    canvas.scale(scale);

    canvas.save();
    canvas.clipRect(layout.crop);
    canvas.translate(180, 300);
    canvas.scale(camera.zoom);
    canvas.translate(-camera.centre.dx, -camera.centre.dy);
    for (final StagedItem item in stage.shared) {
      if (item is StagedBand) _band(canvas, item);
    }
    if (layout.lower) {
      canvas.save();
      canvas.translate(180, originY);
      canvas.rotate(math.pi);
      canvas.translate(-180, -originY);
      _turned = true;
      _half(
        canvas,
        ReplicationGeometry.like(
          g,
          top: originY * 2 - g.bottom,
          bottom: originY * 2 - g.top,
        ),
        stage,
      );
      _turned = false;
      canvas.restore();
    }
    _half(canvas, g, stage, origin: true);
    canvas.restore();
    // Words live in screen space, so magnifying an enzyme does not magnify
    // its name.
    for (final StagedArrow arrow in stage.arrows) {
      _arrow(
        canvas,
        arrow.from,
        arrow.to,
        inks[arrow.ink].withValues(alpha: arrow.opacity),
      );
    }
    for (final StagedLabel label in stage.labels) {
      _label(canvas, label);
    }
    canvas.restore();
    // Across a cut the whole scene, words and all, dissolves to the ground
    // and back.
    final double shown = layout.moment.shown;
    if (shown < 1) {
      canvas.drawRect(
        Offset.zero & size,
        _fill..color = inks.ground.withValues(alpha: 1 - shown),
      );
    }
  }

  /// The height, in logical pixels, a base's letter must have to be drawn
  /// in full; half a pixel under it there is none.
  static const double readableLetter = 7;

  /// How fully the bases are lettered, 0 to 1, where the camera magnifies
  /// [zoom] times on a canvas of [scale] pixels to a design unit: in full
  /// where a letter is at least [readableLetter] high, and not at all half
  /// a pixel under that.
  static double lettering(double zoom, double scale) =>
      ReplicationGeometry.ease(
        (_glyph * zoom * scale - readableLetter) * 2 + 1,
      );

  /// The letters of the pair at [index] on one template: the template's
  /// base and the new strand's. The leading template is the sequence as
  /// written and the lagging one its complement, and each new strand is the
  /// complement of its template; where the new base is RNA its T is a U.
  static ({String template, String partner}) basesAt(
    int index, {
    required bool leading,
    bool rna = false,
  }) {
    final String written = GenomeReplication.templateAt(index);
    final String paired = GenomeReplication.complement(written);
    final String template = leading ? written : paired;
    return (
      template: template,
      partner: GenomeReplication.complement(template, rna: rna),
    );
  }

  /// Whether this pass draws the lower fork, turned about the origin. Its
  /// rings are still seen a little from above, and its other proteins' walls
  /// still hang down the screen.
  bool _turned = false;

  /// The camera's zoom while a frame is painted.
  double _zoom = 1;

  /// How fully the bases are lettered while a frame is painted, 0 to 1.
  double _lettered = 0;

  /// One fork's half of the scene. Rings go round the DNA: their far halves
  /// first, their near halves over it and over the enzymes they carry. The
  /// upper pass also draws what belongs to the [origin] itself.
  void _half(
    Canvas canvas,
    ReplicationGeometry g,
    ReplicationStaging stage, {
    bool origin = false,
  }) {
    final List<StagedRing> rings = <StagedRing>[
      if (origin)
        for (final StagedItem item in stage.shared)
          if (item is StagedRing) item,
      ...stage.rings,
    ];
    _rings(canvas, rings, near: false);
    // An enzyme the DNA runs through has its floor behind the DNA, as a
    // ring has its far half.
    for (final StagedItem item in stage.items) {
      if (item is StagedMolecule && item.shape.grooved) {
        molecules.drawFloor(
          canvas,
          item.shape,
          item.centre,
          _tinted(inks[item.ink], item.tint),
          angle: item.angle,
          scale: item.scale,
          opacity: item.opacity,
        );
      }
    }
    _parent(canvas, g);
    _daughter(canvas, g, leading: true);
    _daughter(canvas, g, leading: false);
    _stage(canvas, g, stage);
    _rings(canvas, rings, near: true);
    _traces(canvas, g, stage);
    for (final StagedFlap flap in stage.flaps) {
      _flap(canvas, flap);
    }
    for (final StagedNick nick in stage.nicks) {
      _nick(canvas, nick);
    }
  }

  static Color _tinted(Color color, double tint) => tint == 0
      ? color
      : Color.lerp(color, tint > 0 ? Colors.white : Colors.black, tint.abs())!;

  /// The origin's A/T-rich stretch, softly lit behind the duplex.
  void _band(Canvas canvas, StagedBand band) {
    if (band.opacity <= 0) return;
    final double half = band.length / 2 * ReplicationGeometry.pitch;
    final RRect shape = RRect.fromRectAndRadius(
      Rect.fromCenter(center: band.centre, width: 46, height: half * 2 + 20),
      const Radius.circular(23),
    );
    canvas.drawRRect(
      shape,
      _fill..color = inks.quiet.withValues(alpha: 0.1 * band.opacity),
    );
    canvas.drawRRect(
      shape,
      _line
        ..strokeWidth = 0.8
        ..color = inks.quiet.withValues(alpha: 0.25 * band.opacity),
    );
  }

  void _parent(Canvas canvas, ReplicationGeometry g) {
    final double fork = g.frame.fork;
    final double top = fork + (g.forkY - g.top) / ReplicationGeometry.pitch + 2;
    // Each half-turn is one smooth tube, ending where the strands pass from
    // front to back: every multiple of π in the helix's phase, which comes
    // round sooner where the DNA is overwound. Both strands are one colour;
    // a front half-turn is drawn last, over a band of the ground, so where it
    // crosses the other strand the crossing shows as a clean gap.
    final double cut = g.frame.topoCut;
    final List<({double from, double to, bool leading, bool front})> turns =
        <({double from, double to, bool leading, bool front})>[];
    for (final bool leading in <bool>[false, true]) {
      // Topoisomerase II's cut, while it holds a strand open.
      final double at = g.parentalCut(leading: leading);
      final List<(double, double)> spans = cut > 0
          ? <(double, double)>[(fork, at - 1.2 * cut), (at + 1.2 * cut, top)]
          : <(double, double)>[(fork, top)];
      for (final (double from, double to) in spans) {
        double start = from;
        while (start < to - 1e-6) {
          final int half = (g.parentalPhase(start) / math.pi + 1e-9).floor();
          final double end = math.min(
            to,
            g.parentalIndexAt((half + 1) * math.pi),
          );
          if (end > start) {
            turns.add((
              from: start,
              to: end,
              leading: leading,
              front: leading == half.isEven,
            ));
          }
          start = math.max(end, start + 1e-3);
        }
      }
    }
    for (final bool front in <bool>[false, true]) {
      for (final ({double from, double to, bool leading, bool front}) turn
          in turns) {
        if (turn.front != front) continue;
        Offset strand(double i) => g.template(i, leading: turn.leading);
        if (front) {
          // The band stops short of the half-turn's ends, where it meets the
          // strand's own back half-turns.
          final double margin = math.min(1.5, (turn.to - turn.from) / 4);
          _halo(canvas, _trace(turn.from + margin, turn.to - margin, strand));
        }
        _backbonePath(canvas, _trace(turn.from, turn.to, strand), inks.parental);
      }
    }
    final double origin = g.frame.originShown;
    // Before the origin fires the fork is the origin itself, whose pair is
    // still whole: its bonds break only as the origin starts to melt.
    final double melting = ReplicationFrame.eased(
      g.frame.seconds,
      -37.5,
      -36,
    );
    for (double i = (fork / 5).ceil() * 5; i <= top; i += 5) {
      // Base pairs at the cut part as the gate opens.
      final double near = (i - g.frame.topoIndex).abs();
      final String base = GenomeReplication.templateAt(i.round());
      _rung(
        canvas,
        g.template(i, leading: true),
        g.template(i, leading: false),
        inks.parental,
        inks.parental,
        aLetter: base,
        bLetter: GenomeReplication.complement(base),
        bonds: GenomeReplication.hydrogenBonds(i.round()),
        opacity: 1 - cut * (1 - ReplicationGeometry.ease((near - 2) / 2)),
        // The helicase breaks each pair's bonds as the fork reaches it.
        bonded: ReplicationGeometry.ease((i - fork) / 2 + 2 * (1 - melting)),
        bondsShown: origin,
      );
    }
  }

  void _daughter(
    Canvas canvas,
    ReplicationGeometry g, {
    required bool leading,
  }) {
    final ReplicationFrame f = g.frame;
    // Below the origin is the lower fork's, drawn by its own turned pass.
    final double first = math.max(
      g.firstVisible - 2,
      GenomeReplication.origin,
    );
    final double fork = f.fork;
    _backbonePath(
      canvas,
      _trace(first, fork, (double i) => g.template(i, leading: leading)),
      inks.parental,
    );

    // The new strand: each piece between its exact ends, with a break where
    // two pieces are not yet joined. RNA is drawn over DNA where they meet.
    Offset newStrand(double i) => g.daughter(i, leading: leading);
    final List<DaughterPiece> pieces = g.piecesOn(leading: leading);
    final List<PieceJunction> joins = f.junctions(leading: leading);
    final List<(double, double)> rna = <(double, double)>[];
    for (int k = 0; k < pieces.length; k++) {
      final DaughterPiece piece = pieces[k];
      double low = math.max(piece.from, first);
      double high = math.min(piece.to, fork);
      if (k > 0 && k - 1 < joins.length) {
        low = math.max(low, _breakEdge(joins[k - 1], upper: true));
      }
      if (k < joins.length) {
        high = math.min(high, _breakEdge(joins[k], upper: false));
      }
      if (high <= low) continue;
      final double rnaLow = piece.hasRna ? math.max(low, piece.rnaFrom) : high;
      final double rnaHigh = piece.hasRna ? math.min(high, piece.rnaTo) : low;
      if (rnaHigh > rnaLow) {
        rna.add((rnaLow, rnaHigh));
        if (rnaLow > low) {
          _backbonePath(canvas, _trace(low, rnaLow, newStrand), inks.newDna);
        }
        if (high > rnaHigh) {
          _backbonePath(canvas, _trace(rnaHigh, high, newStrand), inks.newDna);
        }
      } else {
        _backbonePath(canvas, _trace(low, high, newStrand), inks.newDna);
      }
    }
    for (final (double low, double high) in rna) {
      _backbonePath(canvas, _trace(low, high, newStrand), inks.rna);
    }

    // The way this strand grows on the canvas: a base on its way in comes
    // from ahead of the end it joins.
    final Offset ahead = Offset(0, leading ? -1 : 1);
    for (int i = (first / 5).floor() * 5; i < fork; i += 5) {
      final double index = i.toDouble();
      final Offset template = g.template(index, leading: leading);
      final double grown = g.presence(index, leading: leading);
      final ({String template, String partner}) bases = basesAt(
        i,
        leading: leading,
      );
      final String templateBase = bases.template;
      // A base on its way in is drawn only where bases are lettered.
      final double arriving = _lettered > 0
          ? g.arrival(index, leading: leading)
          : 1;
      if (grown <= 0 && (_lettered <= 0 || arriving <= 0)) {
        // A bare template base reaches towards its future partner. Near the
        // fork it still spans the parental pair's half, and shortens away
        // from it smoothly to the stub a new pair starts from.
        final double reach =
            _stubNow +
            (12 - _bondGap - _stubNow) *
                (1 - ReplicationGeometry.ease((fork - index) / 4));
        final Offset direction = Offset(leading ? 1 : -1, 0);
        _rod(canvas, template, template + direction * reach, inks.parental);
        _letter(
          canvas,
          template + direction * _tileAt,
          templateBase,
          inks.parental,
          _lettered,
        );
        _sphere(canvas, template, 2, inks.parental);
      } else {
        final double rna = g.rna(index, leading: leading);
        _rung(
          canvas,
          template,
          g.daughter(index, leading: leading),
          inks.parental,
          Color.lerp(inks.newDna, inks.rna, rna)!,
          aLetter: templateBase,
          bLetter: bases.partner,
          bRna: rna,
          bonds: GenomeReplication.hydrogenBonds(i),
          grown: grown,
          arrival: arriving,
          ahead: ahead,
        );
      }
    }
  }

  /// Where a strand stops short of a junction: the whole gap while the next
  /// piece is still coming, then a nick that ligase closes.
  static double _breakEdge(PieceJunction join, {required bool upper}) {
    final double width = math.max(join.gap, 1.2 * (1 - join.sealed));
    final double centre = (join.lower + join.upper) / 2;
    return upper ? centre + width / 2 : centre - width / 2;
  }

  /// A base pair from [a] to [b], each base in its strand's colour and cut
  /// square at a gap in the middle, where the pair's hydrogen bonds show as
  /// thin lines: [bonds] of them, two for A·T and three for G·C. A new
  /// base ([grown] below 1) grows out from its backbone towards the middle,
  /// and its bonds form as it docks. [bonded] breaks them, as the helicase
  /// does at the fork. At the origin ([bondsShown]) the gap widens, so the
  /// bonds are drawn larger and are easy to count.
  ///
  /// Where bases are lettered ([_lettered]), each wears its letter on a
  /// tile of its colour, [aLetter] and [bLetter], an RNA base's T written U
  /// ([bRna]); and the new base is seen before it pairs: whole, on its way
  /// in from ahead of the strand's end ([arrival] from 0 to 1, along
  /// [ahead]), fading in as it comes, and docked as [grown] leaves 0.
  void _rung(
    Canvas canvas,
    Offset a,
    Offset b,
    Color aColor,
    Color bColor, {
    required int bonds,
    String? aLetter,
    String? bLetter,
    double bRna = 0,
    double grown = 1,
    double arrival = 1,
    Offset ahead = Offset.zero,
    double opacity = 1,
    double bonded = 1,
    double bondsShown = 0,
  }) {
    final double distance = (b - a).distance;
    // Where two strands cross in projection, a rung has no length to show.
    final double shown =
        opacity * ReplicationGeometry.ease((distance - 2) / 4);
    if (shown <= 0) return;
    final Offset direction = (b - a) / distance;
    final double gap = _bondGap + _originGap * bondsShown;
    final double half = math.max(0, distance / 2 - gap);
    final double stub = math.min(_stubNow, half);
    // A tile needs its base's whole length: a rung seen nearly end-on has
    // no room for one.
    final double room =
        _lettered * ReplicationGeometry.ease((half - _tileAt - 2.4) / 1.2);
    final double reach = stub + (half - stub) * grown;
    _rod(canvas, a, a + direction * reach, aColor, opacity: shown);
    if (aLetter != null) {
      _letter(
        canvas,
        a + direction * _tileAt,
        aLetter,
        aColor,
        shown *
            _lettered *
            ReplicationGeometry.ease((reach - _tileAt - 2.4) / 1.2),
      );
    }
    if (grown > 0 || (arrival > 0 && room > 0)) {
      // On its way in the base is whole and off its place; without letters
      // it only grows from its backbone, as it always did.
      final double coming = (1 - arrival) * room;
      final Offset from = b + (direction * 24 + ahead * 14) * coming;
      final double faded =
          1 - room + room * ReplicationGeometry.ease(arrival / 0.35);
      final double length = half * (grown + (1 - grown) * room);
      _rod(
        canvas,
        from,
        from - direction * length,
        bColor,
        opacity: shown * faded,
      );
      if (bLetter != null && room > 0) {
        final Offset at = from - direction * _tileAt;
        final double there = shown * room * faded;
        if (bLetter == 'T' && bRna > 0) {
          _letter(canvas, at, 'T', bColor, there * (1 - bRna));
          _letter(canvas, at, 'U', bColor, there * bRna, tile: bRna >= 1);
        } else {
          _letter(canvas, at, bLetter, bColor, there);
        }
      }
    }
    if (grown > 0) {
      // The bonds form as the new base docks. Too small to read in the
      // whole fork, they come with the close-ups; at the origin they always
      // show.
      _bonds(
        canvas,
        (a + b) / 2,
        direction,
        math.min(gap, distance / 2),
        bonds,
        shown *
            bonded *
            ReplicationGeometry.ease((grown - 0.6) / 0.4) *
            math.max(
              bondsShown,
              ReplicationGeometry.ease((_zoom - 1.3) / 0.5),
            ),
      );
      _sphere(canvas, b, 2.2, bColor, opacity: grown * shown);
    }
    _sphere(canvas, a, 2 + 0.2 * grown, aColor, opacity: shown);
  }

  /// Half the gap between a pair's two bases, and how much wider it opens
  /// at the origin, where the bonds are counted.
  static const double _bondGap = 1;
  static const double _originGap = 1.6;

  /// A new pair's template base before its partner arrives.
  static const double _stub = 7;

  /// The same, long enough to carry its letter where bases are lettered.
  double get _stubNow => _stub + 2.2 * _lettered;

  /// A lettered base's tile: its side, how far its middle is from its
  /// backbone, and its letter's height, in scene units.
  static const double _tile = 5.6;
  static const double _tileAt = 5.8;
  static const double _glyph = 4.4;

  /// The four DNA letters and RNA's U, each a few strokes in a box
  /// [_glyph] high about its middle: drawn as paths, so a letter is as
  /// sharp at every zoom and costs no text layout.
  static final Map<String, Path> _letters = <String, Path>{
    'A': Path()
      ..moveTo(-0.36, 0.5)
      ..lineTo(0, -0.5)
      ..lineTo(0.36, 0.5)
      ..moveTo(-0.21, 0.16)
      ..lineTo(0.21, 0.16),
    'T': Path()
      ..moveTo(-0.36, -0.5)
      ..lineTo(0.36, -0.5)
      ..moveTo(0, -0.5)
      ..lineTo(0, 0.5),
    'U': Path()
      ..moveTo(-0.33, -0.5)
      ..lineTo(-0.33, 0.17)
      ..arcToPoint(
        const Offset(0.33, 0.17),
        radius: const Radius.circular(0.33),
        clockwise: false,
      )
      ..lineTo(0.33, -0.5),
    'C': Path()
      ..addArc(
        const Rect.fromLTRB(-0.36, -0.5, 0.4, 0.5),
        -math.pi / 4,
        -math.pi * 1.5,
      ),
    'G': Path()
      ..addArc(
        const Rect.fromLTRB(-0.38, -0.5, 0.38, 0.5),
        -math.pi / 4,
        -math.pi * 1.75,
      )
      ..lineTo(0.06, 0),
  }.map(
    (String letter, Path unit) => MapEntry<String, Path>(
      letter,
      unit.transform(
        (Matrix4.identity()..scaleByDouble(_glyph, _glyph, 1, 1)).storage,
      ),
    ),
  );

  /// A base's [letter] on a tile of its strand's [color] about [at], the
  /// letter in the ground's colour and upright in the lower fork's turned
  /// pass too. [tile] is off for a letter drawn over another's tile.
  void _letter(
    Canvas canvas,
    Offset at,
    String letter,
    Color color,
    double opacity, {
    bool tile = true,
  }) {
    if (opacity <= 0) return;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    if (_turned) canvas.rotate(math.pi);
    if (tile) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: _tile, height: _tile),
          const Radius.circular(1.3),
        ),
        _fill..color = color.withValues(alpha: opacity),
      );
    }
    canvas.drawPath(
      _letters[letter]!,
      _line
        ..strokeWidth = 0.78
        ..color = inks.ground.withValues(alpha: opacity),
    );
    canvas.restore();
  }

  /// The hydrogen bonds across a pair's gap: [count] thin lines from one
  /// base to the other, side by side about [middle], as long as the gap
  /// ([halfGap] either side), so a widening gap lengthens them smoothly.
  void _bonds(
    Canvas canvas,
    Offset middle,
    Offset direction,
    double halfGap,
    int count,
    double opacity,
  ) {
    if (opacity <= 0) return;
    final Offset across = Offset(-direction.dy, direction.dx);
    final Offset reach = direction * math.max(0, halfGap - 0.1);
    _bar
      ..strokeWidth = 0.45
      ..color = inks.ink.withValues(alpha: 0.8 * opacity);
    for (int k = 0; k < count; k++) {
      final Offset lane = middle + across * ((k - (count - 1) / 2) * 0.95);
      canvas.drawLine(lane - reach, lane + reach, _bar);
    }
  }

  void _stage(Canvas canvas, ReplicationGeometry g, ReplicationStaging stage) {
    for (final StagedItem item in stage.items) {
      switch (item) {
        case StagedMolecule():
          molecules.draw(
            canvas,
            item.shape,
            item.centre,
            _tinted(inks[item.ink], item.tint),
            angle: item.angle,
            scale: item.scale,
            opacity: item.opacity,
            turned: _turned,
          );
        case StagedTopo():
          molecules.topo.draw(
            canvas,
            item.centre,
            upper: Color.lerp(inks.topoisomerase, Colors.white, 0.12)!,
            lower: Color.lerp(inks.topoisomerase, Colors.black, 0.1)!,
            site: inks.activeSite,
            gate: item.gate,
            sites: item.sites,
            opacity: item.opacity,
            turned: _turned,
          );
        case StagedDuplexEnd():
          _duplexEnd(canvas, item.centre, item.turn, item.opacity);
        case StagedRing():
        case StagedTrace():
        case StagedBand():
          break;
      }
    }
  }

  /// A duplex seen end-on: its backbones as a ring, the two strands as beads
  /// half a turn apart, a base pair between them.
  void _duplexEnd(Canvas canvas, Offset centre, double turn, double opacity) {
    if (opacity <= 0) return;
    canvas.drawCircle(
      centre,
      11,
      _fill
        ..color = Color.lerp(
          inks.parental,
          inks.ground,
          0.7,
        )!.withValues(alpha: opacity),
    );
    final Offset spoke = Offset(math.cos(turn), math.sin(turn)) * 9;
    _rod(canvas, centre - spoke, centre + spoke, inks.parental, opacity: opacity);
    canvas.drawCircle(
      centre,
      11,
      _line
        ..strokeWidth = 2.9
        ..color = inks.parental.withValues(alpha: opacity),
    );
    _sphere(canvas, centre - spoke, 2.4, inks.parental, opacity: opacity);
    _sphere(canvas, centre + spoke, 2.4, inks.parental, opacity: opacity);
  }

  /// Templates that pass outside a protein, drawn again over it.
  void _traces(Canvas canvas, ReplicationGeometry g, ReplicationStaging stage) {
    for (final StagedItem item in stage.items) {
      if (item is StagedTrace) {
        final double from = math.max(
          g.frame.fork + item.from,
          GenomeReplication.origin,
        );
        final double to = g.frame.fork + item.to;
        if (to <= from) continue;
        _backbonePath(
          canvas,
          _trace(
            from,
            to,
            (double i) => g.template(i, leading: item.leading),
          ),
          inks.parental,
        );
      }
    }
  }

  ProteinRing _ring(StagedRing ring) {
    switch (ring.kind) {
      case RingKind.pcna:
        // Three subunits of two domains each, told apart by their seams, and
        // the hole a little wider than the duplex it holds at a tilt.
        return ProteinRing(
          centre: ring.centre,
          radius: 20,
          thickness: 7,
          height: 10,
          angles: ringAngles(
            count: 6,
            groups: 3,
            rotation: ring.rotation,
            open: ring.open,
          ),
          extents: ringExtents(count: 6, groups: 3, open: ring.open),
          colors: List<Color>.filled(6, inks.clamp),
          opacity: ring.opacity,
        );
      case RingKind.mcmN:
      case RingKind.mcmC:
        final bool motor = ring.kind == RingKind.mcmC;
        return ProteinRing(
          centre: ring.centre,
          radius: motor ? 23 : 21,
          thickness: motor ? 10 : 9,
          height: motor ? 12 : 10,
          tilt: 0.4,
          round: 10,
          angles: ringAngles(count: 6, open: ring.open),
          extents: ringExtents(count: 6, seam: 0.018, open: ring.open),
          // MCM2–7: six subunits, told apart by their seams.
          colors: List<Color>.filled(6, inks.helicase),
          glow: motor
              ? <double>[
                  for (int j = 0; j < 6; j++)
                    0.9 *
                        ring.firing *
                        math
                            .pow(
                              math.max(
                                0,
                                math.cos(
                                  ring.atp * math.pi * 2 - j * math.pi / 3,
                                ),
                              ),
                              6,
                            )
                            .toDouble(),
                ]
              : const <double>[],
          opacity: ring.opacity,
        );
      case RingKind.orc:
      case RingKind.cdc6:
        // ORC1–5 wrap the DNA as an open crescent; Cdc6 closes the gap.
        final List<double> angles = ringAngles(
          count: 6,
          rotation: math.pi / 2,
        );
        final List<(double, double)> extents = ringExtents(count: 6);
        final bool orc = ring.kind == RingKind.orc;
        return ProteinRing(
          centre: ring.centre,
          radius: 20,
          thickness: 8,
          height: 12,
          angles: orc ? angles.sublist(0, 5) : <double>[angles[5]],
          extents: orc ? extents.sublist(0, 5) : <(double, double)>[extents[5]],
          colors: orc
              ? List<Color>.filled(5, inks.orc)
              : <Color>[inks.cdc6],
          opacity: ring.opacity,
        );
      case RingKind.rfc:
        return ProteinRing(
          centre: ring.centre,
          radius: 13,
          thickness: 5.5,
          height: 8,
          angles: ringAngles(
            count: 5,
            rotation: ring.rotation,
            open: ring.open,
          ),
          extents: ringExtents(count: 5, open: ring.open),
          colors: List<Color>.filled(5, inks.rfc),
          opacity: ring.opacity,
        );
    }
  }

  void _rings(Canvas canvas, List<StagedRing> rings, {required bool near}) {
    // The lowest on the screen first: a ring stacked on another along the
    // DNA, as MCM2–7's tiers and RFC on PCNA are, covers its top face. The
    // turned pass mirrors heights.
    final List<(int, StagedRing)> ordered = <(int, StagedRing)>[
      for (int k = 0; k < rings.length; k++) (k, rings[k]),
    ]..sort(((int, StagedRing) p, (int, StagedRing) q) {
        final int byHeight = _turned
            ? p.$2.centre.dy.compareTo(q.$2.centre.dy)
            : q.$2.centre.dy.compareTo(p.$2.centre.dy);
        return byHeight != 0 ? byHeight : p.$1.compareTo(q.$1);
      });
    for (final (int _, StagedRing ring) in ordered) {
      if (ring.opacity <= 0) continue;
      // Rings are seen a little from above in both forks' halves: in the
      // lower fork's pass each is turned back upright about its centre.
      final double turn = ring.axis + (_turned ? math.pi : 0);
      final bool turned = turn.abs() > 1e-4;
      if (turned) {
        canvas.save();
        canvas.translate(ring.centre.dx, ring.centre.dy);
        canvas.rotate(turn);
        canvas.translate(-ring.centre.dx, -ring.centre.dy);
      }
      _ring(ring).draw(canvas, near: near);
      if (turned) canvas.restore();
    }
  }

  /// Displaced RNA peels away from the template towards FEN1 as a short,
  /// loose single strand.
  void _flap(Canvas canvas, StagedFlap flap) {
    if (flap.length <= 0 || flap.opacity <= 0) return;
    final Offset toward = flap.towards - flap.base;
    final double reach = toward.distance;
    if (reach < 0.01) return;
    final Offset along = toward / reach;
    final Offset across = Offset(-along.dy, along.dx);
    final double length = math.min(reach * 0.8, flap.length * 3.2);
    final Offset tip = flap.base + along * length + across * length * 0.18;
    final Offset bend =
        flap.base + along * length * 0.45 - across * length * 0.22;
    _backbonePath(
      canvas,
      Path()
        ..moveTo(flap.base.dx, flap.base.dy)
        ..quadraticBezierTo(bend.dx, bend.dy, tip.dx, tip.dy),
      inks.rna,
      opacity: flap.opacity,
    );
    _sphere(canvas, tip, 1.9, inks.rna, opacity: flap.opacity);
  }

  void _nick(Canvas canvas, StagedNick nick) {
    canvas.drawCircle(
      nick.centre,
      7 + 5 * nick.sealed,
      _line
        ..strokeWidth = 1.2 + 0.3 * nick.sealed
        ..color = Color.lerp(
          inks.quiet,
          inks.newDna,
          nick.sealed,
        )!.withValues(alpha: nick.opacity * (1 - 0.4 * nick.sealed)),
    );
  }

  Color _labelColor(SceneInk ink) => switch (ink) {
    SceneInk.ink ||
    SceneInk.quiet ||
    SceneInk.newDna ||
    SceneInk.rna => inks[ink],
    // Proteins are muted; their names are lifted towards the text colour so
    // they stay legible on the dark ground.
    _ => Color.lerp(inks[ink], inks.ink, 0.35)!,
  };

  void _label(Canvas canvas, StagedLabel label) {
    final Color color = _labelColor(label.ink);
    final TextPainter name = _painter(label.text, color, label.size);
    final String? noteText = label.note;
    final TextPainter? note = noteText == null
        ? null
        : _painter(
            noteText,
            inks.quiet,
            StagedLabel.noteSize,
            weight: FontWeight.w400,
          );
    final Rect block = label.block(name.size, note?.size);
    final Offset? target = label.target;
    if (target != null) {
      // The line leaves the words on the side facing what they name, so it
      // never crosses them, and slides round them as the target moves.
      final Offset from = StagedLabel.exit(block, target);
      canvas.drawLine(
        from,
        target,
        _line
          ..strokeWidth = 0.9
          ..color = color.withValues(alpha: 0.6 * label.opacity),
      );
      // Its end, ringed with the ground so it reads on a protein too.
      canvas.drawCircle(
        target,
        2.4,
        _fill..color = inks.ground.withValues(alpha: label.opacity),
      );
      canvas.drawCircle(
        target,
        1.6,
        _fill..color = color.withValues(alpha: label.opacity),
      );
    }
    double left(TextPainter words) =>
        label.centred ? block.center.dx - words.width / 2 : block.left;
    _words(canvas, name, Offset(left(name), block.top), label.opacity);
    if (note != null) {
      _words(
        canvas,
        note,
        Offset(left(note), block.top + name.height),
        label.opacity,
      );
    }
  }

  /// Words laid out once, in the scene's font, and kept.
  TextPainter _painter(
    String text,
    Color color,
    double size, {
    FontWeight weight = FontWeight.w500,
  }) => _textCache.putIfAbsent(
    (text, color, size, weight),
    () => TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: AppTypography.sansFamily,
          fontFamilyFallback: const <String>[
            'Roboto',
            'Helvetica Neue',
            'Arial',
          ],
          fontSize: size,
          fontWeight: weight,
          color: color,
          height: 1.15,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(),
  );

  void _words(
    Canvas canvas,
    TextPainter painter,
    Offset origin,
    double opacity,
  ) {
    if (opacity >= 1) {
      painter.paint(canvas, origin);
      return;
    }
    canvas.saveLayer(
      (origin & painter.size).inflate(2),
      Paint()..color = Colors.black.withValues(alpha: opacity),
    );
    painter.paint(canvas, origin);
    canvas.restore();
  }

  static const double _lattice = 0.5;

  /// A path through [pointAt] from [start] to [end], sampled at fixed
  /// positions on the DNA (every half nucleotide) plus the exact ends. The
  /// samples move with the molecule, never with the camera, so a strand's
  /// outline cannot shimmer as the view pans or a strand grows.
  static Path _trace(
    double start,
    double end,
    Offset Function(double) pointAt,
  ) {
    final Offset startPoint = pointAt(start);
    final Path path = Path()..moveTo(startPoint.dx, startPoint.dy);
    for (
      double i = (start / _lattice).floorToDouble() * _lattice + _lattice;
      i < end;
      i += _lattice
    ) {
      final Offset p = pointAt(i);
      path.lineTo(p.dx, p.dy);
    }
    final Offset endPoint = pointAt(end);
    path.lineTo(endPoint.dx, endPoint.dy);
    return path;
  }

  /// A strand's backbone: one flat stroke in its colour.
  void _backbonePath(
    Canvas canvas,
    Path path,
    Color color, {
    double opacity = 1,
  }) {
    canvas.drawPath(
      path,
      _line
        ..strokeWidth = 2.9
        ..color = color.withValues(alpha: opacity),
    );
  }

  /// A band of the ground under a backbone about to cross in front of the
  /// other strand, so the crossing shows as a gap.
  void _halo(Canvas canvas, Path path) {
    canvas.drawPath(
      path,
      _bar
        ..strokeWidth = 2.9 + 2.2
        ..color = inks.ground,
    );
  }

  /// A base, as a flat bar cut square at both ends: its backbone's bead
  /// covers one, and the other meets its partner's gap.
  void _rod(
    Canvas canvas,
    Offset a,
    Offset b,
    Color color, {
    double width = 2.8,
    double opacity = 1,
  }) {
    canvas.drawLine(
      a,
      b,
      _bar
        ..strokeWidth = width
        ..color = color.withValues(alpha: opacity),
    );
  }

  /// A backbone bead: a flat disc in its strand's colour.
  void _sphere(
    Canvas canvas,
    Offset at,
    double radius,
    Color color, {
    double opacity = 1,
  }) {
    if (opacity <= 0) return;
    canvas.drawCircle(
      at,
      radius,
      _fill..color = color.withValues(alpha: opacity),
    );
  }

  void _arrow(Canvas canvas, Offset from, Offset to, Color color) {
    if (color.a <= 0) return;
    final Offset direction = (to - from) / (to - from).distance;
    final Offset normal = Offset(-direction.dy, direction.dx);
    canvas.drawLine(
      from,
      to,
      _line
        ..strokeWidth = 1.5
        ..color = color,
    );
    canvas.drawPath(
      Path()
        ..moveTo(
          (to - direction * 4 + normal * 3).dx,
          (to - direction * 4 + normal * 3).dy,
        )
        ..lineTo(to.dx, to.dy)
        ..lineTo(
          (to - direction * 4 - normal * 3).dx,
          (to - direction * 4 - normal * 3).dy,
        ),
      _line,
    );
  }

  @override
  bool shouldRepaint(covariant ReplicationScene oldDelegate) =>
      oldDelegate.inks != inks ||
      oldDelegate.showLabels != showLabels ||
      oldDelegate.followCamera != followCamera ||
      oldDelegate.followBlend != followBlend ||
      oldDelegate.reducedMotion != reducedMotion ||
      oldDelegate.molecules != molecules ||
      oldDelegate.timeline != timeline ||
      oldDelegate.at != at;
}
