part of 'translation_painter.dart';

/// An L-shaped tRNA spans the subunit interface. Its acceptor tips converge
/// at the catalytic centre, while its anticodon stays on its own codon.
final class _Trna {
  const _Trna(this.centre, this.bottom, this.acceptor, this.elbow, this.paired);

  /// The middle of its anticodon, and the anticodon's lower edge.
  final double centre;
  final double bottom;
  final Offset acceptor;
  final Offset elbow;

  /// How far its anticodon has paired with its codon, 0 to 1.
  final double paired;

  /// Its body's middle line, from the anticodon up to the acceptor end.
  List<Offset> get spine => <Offset>[
    Offset(centre, bottom - TranslationPainter.anticodonHeight),
    Offset(centre, bottom - 42),
    elbow,
    acceptor.translate(0, 5),
  ];

  Rect get anticodon => Rect.fromLTRB(
    centre - 1.5 * TranslationPainter.pitch,
    bottom - TranslationPainter.anticodonHeight,
    centre + 1.5 * TranslationPainter.pitch,
    bottom,
  );
}

/// Where a tRNA is on its way through the ribosome.
enum _TrnaRole { e, p, a, incoming, outgoing }

final class _Frame {
  _Frame(this.size, this.state)
    : scale = TranslationPainter.viewportScale(size);

  final Size size;
  final TranslationState state;
  final double scale;
  double get width => size.width / scale;
  double get height => math.min(500, size.height / scale);
  Offset get origin => Offset(0, (size.height - height * scale) * 0.5);
  Offset toScreen(Offset p) => p * scale + origin;
  Offset toFrame(Offset p) => (p - origin) / scale;
  double get cx => width / 2;
  double get mrnaY => height - 90;
  double get lift => (1 - state.largeSubunit) * 48;
  double get drop => (1 - state.smallSubunit) * 40;
  static const double p = TranslationPainter.pitch;

  /// How far beside the A site a tRNA waits to come in, and how much higher
  /// than on its codon; and how far a tRNA steps off E before it leaves.
  static const double waitAside = 110;
  static const double waitAbove = 46;
  static const double stepAside = 34;
  static const double stepAbove = 16;

  /// How much further a tRNA travels to be out of sight: past the canvas's
  /// edge, however wide the canvas.
  double get far => math.max(90, width / 2 - 123);

  double xOf(num i) => cx + (i - (state.ribosome + 1)) * p;
  double baseAt(double x) => state.ribosome + 1 + (x - cx) / p;
  double siteCentre(int site) => cx + (site - 1) * 3 * p;
  double baseY(double x) {
    final double outside = ((x - cx).abs() - 104).clamp(0.0, 100.0) / 100;
    return mrnaY + math.sin(outside * math.pi / 2) * 15;
  }

  Rect get largeSubunit => Rect.fromLTWH(cx - 151, mrnaY - 222, 302, 203);
  Rect get smallSubunit => Rect.fromLTWH(cx - 150, mrnaY + 5, 300, 67);
  Offset get ptc => Offset(cx + 12, mrnaY - 123);
  Offset get tunnelExit => Offset(cx - 18, largeSubunit.top + 12);

  _Trna trna(TrnaSlot slot, [_TrnaRole? as]) {
    final _TrnaRole role =
        as ??
        (identical(slot, state.e)
            ? _TrnaRole.e
            : identical(slot, state.a)
            ? _TrnaRole.a
            : identical(slot, state.incoming)
            ? _TrnaRole.incoming
            : identical(slot, state.outgoing)
            ? _TrnaRole.outgoing
            : _TrnaRole.p);
    final bool scanning = state.phase == TranslationPhase.scanning;
    final bool ending =
        state.phase == TranslationPhase.releaseFactor ||
        state.phase == TranslationPhase.release ||
        state.phase == TranslationPhase.dissociation;
    // Onto its codon, a tRNA moves at a gentler ease than the cycle's own:
    // never more than half again its mean speed.
    final double arrived = role == _TrnaRole.a &&
            state.phase == TranslationPhase.decoding
        ? smooth(state.phaseProgress)
        : slot.presence;
    final double away = 1 - arrived;
    // The last tRNA's presence falls on the cycle's ease, as the subunits
    // part; it leaves on the gentler one.
    final double leaving =
        role == _TrnaRole.p && state.phase == TranslationPhase.dissociation
        ? smooth(state.phaseProgress)
        : away;
    // The state's ribosome is fractional during translocation. The codon
    // centre follows its fixed mRNA triplet through all three sites; a tRNA
    // not yet on its codon, or off it again, keeps to the site it is beside.
    final double relative;
    if (role == _TrnaRole.incoming) {
      relative = 3 * p;
    } else if (role == _TrnaRole.outgoing) {
      relative = -3 * p;
    } else if (scanning || state.phase == TranslationPhase.joining || ending) {
      relative = 0;
    } else {
      final double moving = state.phase == TranslationPhase.translocation
          ? TranslationTimeline.glide(state.phaseProgress)
          : state.phase == TranslationPhase.trnaExit
          ? 1
          : 0;
      relative = (slot.codon - state.codon + 1 - moving) * 3 * p;
    }
    // In from the 3′ side and out to the 5′ side, never fading in place: a
    // tRNA arriving waits beside the A site, and one leaving passes the same
    // distance beyond E, each then crossing the canvas's edge.
    // One coming in eases to where it waits, and from there onto its codon;
    // one going out gathers speed off its codon and keeps it to the edge.
    final (double aside, double above) = switch (role) {
      _TrnaRole.a => (away * waitAside, away * waitAbove),
      _TrnaRole.incoming => (
        waitAside + (1 - smooth(slot.presence)) * far,
        waitAbove + (1 - smooth(slot.presence)) * 34,
      ),
      _TrnaRole.e => (-away * away * stepAside, away * away * stepAbove),
      _TrnaRole.outgoing => (
        -stepAside - away * (waitAside - stepAside + far),
        stepAbove + away * (waitAbove - stepAbove + 34),
      ),
      // The last tRNA, as the subunits part.
      _TrnaRole.p => (
        -leaving * (waitAside + 3 * p + far),
        leaving * 80,
      ),
    };
    final double centre = cx + relative + aside;
    final double scanLift = scanning
        ? 8 * (1 - AnatomyMotion.ease(state.phaseProgress))
        : 0;
    final double bottom = mrnaY - 19 - above - scanLift;
    final double site = relative / (3 * p);
    final double reach = site >= 0 ? 12 - site * 38 : 12;
    final Offset acceptor = Offset(centre + reach, bottom - 104);
    final double elbowX =
        centre - 20 + 38 * AnatomyMotion.ease(site.clamp(0.0, 1.0));
    final double paired = switch (role) {
      _TrnaRole.incoming || _TrnaRole.outgoing => 0,
      _TrnaRole.a || _TrnaRole.e => ((arrived - 0.7) / 0.3).clamp(0.0, 1.0),
      _TrnaRole.p =>
        scanning
            ? ((state.phaseProgress - 0.9) / 0.1).clamp(0.0, 1.0)
            : ((slot.presence - 0.7) / 0.3).clamp(0.0, 1.0),
    };
    return _Trna(
      centre,
      bottom,
      acceptor,
      Offset(elbowX, bottom - 72),
      paired,
    );
  }

  Offset get attachment {
    final TrnaSlot? holder = TranslationPainter._holder(state);
    final Offset from = holder == null ? ptc : trna(holder).acceptor;
    if (state.phase == TranslationPhase.peptideBond && state.a != null) {
      return Offset.lerp(from, trna(state.a!).acceptor, state.chainShift)!;
    }
    return from;
  }

  Path get tunnelPath => Path()
    ..moveTo(ptc.dx, ptc.dy)
    ..cubicTo(
      cx + 6,
      ptc.dy - 30,
      cx - 36,
      tunnelExit.dy + 39,
      tunnelExit.dx,
      tunnelExit.dy,
    );

  Offset inTunnel(double depth) {
    final double packed = depth <= 2
        ? depth * 0.17
        : 0.34 + (depth - 2) / (TranslationTimeline.tunnelCapacity - 2) * 0.66;
    final double u = packed.clamp(0.0, 1.0);
    return _cubic(
      attachment,
      Offset(cx + 8, ptc.dy - 33),
      Offset(cx - 40, tunnelExit.dy + 36),
      tunnelExit,
      u,
    );
  }

  // A stable phase clock means pause and scrubbing freeze the molecular
  // movement too. It is continuous across cycle boundaries, including the
  // peptide transfer and translocation (which have different durations).
  double get motion {
    final double u = state.phaseProgress;
    return switch (state.phase) {
      TranslationPhase.scanning => 3 * u,
      TranslationPhase.joining => 3 + u,
      TranslationPhase.decoding => state.codon + 2 + u * 0.35,
      TranslationPhase.peptideBond => state.codon + 2.35 + u * 0.2,
      TranslationPhase.translocation => state.codon + 2.55 + u * 0.3,
      TranslationPhase.trnaExit => state.codon + 2.85 + u * 0.15,
      TranslationPhase.releaseFactor => state.codon + 2 + u,
      TranslationPhase.release => state.codon + 3 + u,
      TranslationPhase.dissociation => state.codon + 4 + u,
    };
  }

  /// An ease whose fastest is half again its mean.
  static double smooth(double x) => TranslationTimeline.glide(x);

  static Offset _cubic(Offset a, Offset b, Offset c, Offset d, double u) {
    final double v = 1 - u;
    return a * (v * v * v) +
        b * (3 * v * v * u) +
        c * (3 * v * u * u) +
        d * (u * u * u);
  }

  // The liberated chain floats above the machinery. Sampling by arc length
  // keeps neighbours together around bends instead of stretching the bonds.
  late final List<Offset> _trail = _buildTrail();
  late final List<double> _distances = _trailDistances();
  List<Offset> _buildTrail() {
    final double top = tunnelExit.dy;
    final double room = top - 40;
    final List<Offset> points = <Offset>[];
    final List<Offset> controls = <Offset>[
      tunnelExit,
      Offset(cx - 38, top - room * 0.28),
      Offset(cx - 135, top - room * 0.05),
      Offset(cx - 111, top - room * 0.48),
      Offset(cx - 82, top - room * 0.87),
      Offset(cx + 101, top - room * 0.04),
      Offset(cx + 104, top - room * 0.57),
      Offset(cx + 106, top - room * 1.05),
      Offset(cx + 18, top - room * 0.94),
      Offset(cx - 23, top - room * 0.82),
    ];
    for (int i = 0; i <= 90; i++) {
      final double t = i / 90;
      final int segment = math.min(2, (t * 3).floor());
      final int start = segment * 3;
      final Offset at = _cubic(
        controls[start],
        controls[start + 1],
        controls[start + 2],
        controls[start + 3],
        t * 3 - segment,
      );
      final double freedom = math.sin(math.min(1, t * 3) * math.pi / 2);
      points.add(
        at +
            Offset(
              math.sin(t * 9 + motion * 0.72) * 5 * freedom,
              math.sin(t * 12 - motion * 0.58) * 4 * freedom,
            ),
      );
    }
    return points;
  }

  List<double> _trailDistances() {
    final List<double> distances = <double>[0];
    for (int i = 1; i < _trail.length; i++) {
      distances.add(distances.last + (_trail[i] - _trail[i - 1]).distance);
    }
    return distances;
  }

  /// How many places of trail there is room for, as a smooth number: the
  /// trail's own length sways with the chain, and a whole number of places
  /// would have its last bead come and go with it.
  double shownPast(int trailing) =>
      math.min(trailing.toDouble(), _distances.last / 17);
  Offset chainAt(double depth) => depth < TranslationTimeline.tunnelCapacity
      ? inTunnel(depth)
      : trail(depth - TranslationTimeline.tunnelCapacity);

  Offset trail(double past) {
    final double along = past * 17;
    for (int i = 1; i < _trail.length; i++) {
      if (along <= _distances[i]) {
        return Offset.lerp(
          _trail[i - 1],
          _trail[i],
          (along - _distances[i - 1]) / (_distances[i] - _distances[i - 1]),
        )!;
      }
    }
    return _trail.last;
  }
}
