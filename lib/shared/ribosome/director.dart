import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../anatomy/anatomy_motion.dart';
import '../motion/animation_timeline.dart';
import 'caption_generator.dart';
import 'translation_timeline.dart';

/// One stretch of a translation's telling: the sentence on screen from
/// [from] to [to].
@immutable
final class NarrationSpan {
  const NarrationSpan({
    required this.from,
    required this.to,
    required this.title,
    this.sentence,
    this.running = false,
  });

  /// Where it begins and ends, as the timeline's `t`.
  final double from;
  final double to;

  /// Its name, for a screen reader: the timeline's own name for the phase it
  /// begins in, or "Elongation" for a [running] stretch.
  final String title;

  /// What is said through it; null where the record has nothing to build a
  /// sentence from.
  final String? sentence;

  /// Whether this is a stretch hurried through, drawn from further off, with
  /// one sentence for all of it.
  final bool running;

  @override
  String toString() => 'NarrationSpan($from to $to, $title: $sentence)';
}

/// How a translation is paced and told on screen, and how long it takes in a
/// cell.
///
/// The director slows where something happens once and hurries through the
/// cycles in between: slow through initiation and the first two cycles, fast
/// through the middle, and slow again for the first residue leaving the
/// tunnel, for the opening of the SRP window and for the stop codon. Every
/// one of those moments is the timeline's own, read off the record.
///
/// Its pace is in seconds, not in shares of a fixed playing time: a slow beat
/// takes [slowBeat], or as long as its sentence takes to read ([readSeconds]),
/// and a hurried stretch of any length takes [runSeconds]. So a protein of
/// 110 residues and one of 3,685 both play in about two minutes at 1×, and
/// neither's slow stretches wait on the other's length.
///
/// A cycle played faster than [followable] cannot be followed, so a hurried
/// stretch is not drawn cycle by cycle: [detailAt] falls from 1, the cutaway,
/// to 0, the whole mRNA with the ribosome running along it, over the first
/// [turn] of a beat of the stretch, and rises again over its last. Both turns
/// are played at the slow pace. A 5′ UTR too long to scan in the cutaway
/// without its letters streaking past ([scanBasesPerSecond]) is scanned from
/// further off the same way, and close to again as the start codon comes.
///
/// The warp is honest only if the real pace is shown beside it, so
/// [cellSeconds] turns any moment into the time a cell would have taken, at
/// [residuesPerSecond].
final class TranslationDirector {
  TranslationDirector(this.timeline, {this.captions});

  final TranslationTimeline timeline;

  /// The words, where there are any: a director with none paces by
  /// [slowBeat] alone and tells nothing.
  final CaptionGenerator? captions;

  /// A typical elongation rate in a human cell.
  static const double residuesPerSecond = 5.6;

  /// Beats of slow playing around each moment worth watching.
  static const int lead = 1;
  static const int hold = 2;

  /// How long a slow beat takes at 1×, in seconds, where no sentence asks for
  /// longer.
  static const double slowBeat = 2.4;

  /// The shortest time one cycle may take and still be followed, in seconds.
  /// The cutaway is never drawn faster: [slowBeat] over the fastest speed the
  /// player offers stays above it.
  static const double followable = 0.5;

  /// The speeds the player offers, slowest first, and the fastest of them.
  static const List<double> speeds = <double>[0.5, 1, 2];
  static const double fastestSpeed = 2;

  /// How fast the cutaway may scan the 5′ UTR at 1×, in bases a second: at
  /// the fastest speed its letters still move well under half their own
  /// width a frame. A longer UTR is scanned no faster close to, and from
  /// further off through its middle: all but its first [scanLead] bases and
  /// its last [scanArrival].
  static const double scanBasesPerSecond = 11;
  static const int scanLead = 12;
  static const int scanArrival = 24;

  /// How long the picture takes to turn to the whole mRNA and back in a long
  /// scan, in seconds at 1×.
  static const double scanTurnSeconds = 1.2;

  /// How much of a beat the picture takes to turn from the cutaway to the
  /// whole mRNA, or back.
  static const double turn = 0.5;

  /// The fewest beats worth hurrying through: slow stretches closer together
  /// than this are played as one.
  static const int shortestRun = 8;

  /// How long a sentence of [characters] is kept on screen at 1×: a second to
  /// look, and one for every eighteen characters.
  static double readSeconds(int characters) => 1 + characters / 18;

  /// How long a hurried stretch of [beats] takes at 1×: a quarter of a second
  /// a codon, and never under four seconds nor over thirty.
  static double runSeconds(double beats) => (beats * 0.25).clamp(4.0, 30.0);

  /// How much a hurried stretch eases into and out of its speed: at either
  /// end it moves at this share less than its mean, and in its middle at this
  /// share more.
  static const double _swell = 0.8;

  // ------------------------------------------------------------ stretches

  /// The stretches played slowly, in whole beats, in order and apart.
  late final List<(int, int)> _slowBeats = _slow();

  List<(int, int)> _slow() {
    final int beats = timeline.beats;
    (int, int) around(double t, double after) {
      final double at = t * beats;
      return (
        math.max(0, at.floor() - lead),
        math.min(beats, (at + after).ceil()),
      );
    }

    final double? exit = timeline.firstExit;
    final List<(int, int)> stretches = <(int, int)>[
      // Initiation, and the first two cycles.
      (0, math.min(timeline.firstElongationBeat + 2, beats)),
      if (exit != null)
        around(
          exit,
          math.max(
            hold.toDouble(),
            TranslationTimeline.metClipLead +
                TranslationTimeline.metClipBeats +
                0.5,
          ),
        ),
      if (timeline.srpWindow case (final double opens, _))
        around(
          opens,
          math.max(hold.toDouble(), TranslationTimeline.srpBeats + 0.5),
        ),
      // The last cycle, and termination at the stop codon.
      (math.max(0, timeline.firstTerminationBeat - 1), beats),
    ]..sort(((int, int) a, (int, int) b) => a.$1.compareTo(b.$1));
    final List<(int, int)> merged = <(int, int)>[];
    for (final (int from, int to) in stretches) {
      if (merged.isNotEmpty && from - merged.last.$2 < shortestRun) {
        merged.last = (merged.last.$1, math.max(merged.last.$2, to));
      } else {
        merged.add((from, to));
      }
    }
    return merged;
  }

  /// How long a beat of scanning takes close to, in seconds at 1×: the slow
  /// beat, or longer where the UTR is long.
  late final double _scanBeat = math.max(
    slowBeat,
    timeline.cdsStart / TranslationTimeline.scanBeats / scanBasesPerSecond,
  );

  /// The stretches drawn from further off, in beats, in order: each with how
  /// much of a beat the picture takes to turn at either end of it, and how
  /// long what lies between the turns takes.
  late final List<({double from, double to, double turn, double seconds})>
  _runs = _far();

  List<({double from, double to, double turn, double seconds})> _far() {
    final double perBase = TranslationTimeline.scanBeats / timeline.cdsStart;
    final double scanTurn = scanTurnSeconds / _scanBeat;
    final double scanFrom = scanLead * perBase;
    final double scanTo = TranslationTimeline.scanBeats - scanArrival * perBase;
    return <({double from, double to, double turn, double seconds})>[
      // A long 5′ UTR's middle.
      if (_scanBeat > slowBeat && scanTo - scanFrom - 2 * scanTurn >= 0.5)
        (
          from: scanFrom,
          to: scanTo,
          turn: scanTurn,
          seconds: ((scanTo - scanFrom - 2 * scanTurn) / perBase * 0.02).clamp(
            3.0,
            8.0,
          ),
        ),
      // What lies between the slow stretches of elongation.
      for (int i = 1; i < _slowBeats.length; i++)
        (
          from: _slowBeats[i - 1].$2.toDouble(),
          to: _slowBeats[i].$1.toDouble(),
          turn: turn,
          seconds: runSeconds(
            _slowBeats[i].$1 - _slowBeats[i - 1].$2 - 2 * turn,
          ),
        ),
    ];
  }

  /// The stretches hurried through, as `t` ranges, in order: a long scan's
  /// middle, and what lies between the slow stretches of elongation.
  late final List<(double, double)> runs = List<(double, double)>.unmodifiable(
    <(double, double)>[
      for (final ({double from, double to, double turn, double seconds}) run
          in _runs)
        (run.from / timeline.beats, run.to / timeline.beats),
    ],
  );

  /// The stretches played slowly, as `t` ranges, in order: everything but
  /// [runs].
  late final List<(double, double)> slow = List<(double, double)>.unmodifiable(
    <(double, double)>[
      for (int i = 0; i <= runs.length; i++)
        (i == 0 ? 0.0 : runs[i - 1].$2, i == runs.length ? 1.0 : runs[i].$1),
    ],
  );

  bool isSlow(double t) {
    for (final (double from, double to) in slow) {
      if (t >= from && t <= to) {
        return true;
      }
    }
    return false;
  }

  /// How much of the cutaway is drawn at [t]: 1 through the slow stretches,
  /// 0 through a hurried one, turning over [turn] of a beat at either end of
  /// it.
  double detailAt(double t) {
    final double at = t * timeline.beats;
    for (final ({double from, double to, double turn, double seconds}) run
        in _runs) {
      if (at <= run.from || at >= run.to) {
        continue;
      }
      if (at < run.from + run.turn) {
        return 1 - AnatomyMotion.ease((at - run.from) / run.turn);
      }
      if (at > run.to - run.turn) {
        return AnatomyMotion.ease((at - (run.to - run.turn)) / run.turn);
      }
      return 0;
    }
    return 1;
  }

  // ------------------------------------------------------------ narration

  /// What is said, stretch by stretch, from the first moment to the last.
  late final List<NarrationSpan> narration = _narrate();

  List<NarrationSpan> _narrate() {
    final CaptionGenerator? words = captions;
    final int beats = timeline.beats;
    // Where the sentence changes, in beats, and what to: a change to the
    // sentence already said is no change.
    final List<({double at, String? sentence, bool running})> changes =
        <({double at, String? sentence, bool running})>[];
    void say(double at, String? sentence, {bool running = false}) {
      if (changes.isNotEmpty &&
          changes.last.sentence == sentence &&
          changes.last.running == running) {
        return;
      }
      if (changes.isNotEmpty && changes.last.at >= at - 1e-9) {
        changes.removeLast();
      }
      changes.add((at: at, sentence: sentence, running: running));
    }

    String? at(double beat) =>
        words?.captionFor(timeline.stateAt(timeline.beatStart(beat)));

    final double? metAt = switch (timeline.metClipWindow) {
      (final double from, _) => from * beats,
      null => switch (timeline.firstExit) {
        final double exit => exit * beats + TranslationTimeline.metClipLead,
        null => null,
      },
    };

    for (int i = 0; i < _slowBeats.length; i++) {
      final (int from, int to) = _slowBeats[i];
      // The first two cycles and the last are told step by step; a stretch
      // slowed for one moment says that moment's sentence and holds it.
      for (int beat = from; beat < to; beat++) {
        final bool cycle =
            beat >= timeline.firstElongationBeat &&
            beat < timeline.firstTerminationBeat;
        if (!cycle) {
          say(beat.toDouble(), at(beat + 0.5));
          continue;
        }
        final int codon = beat - timeline.firstElongationBeat + 2;
        final String? event = words?.eventAt(codon);
        final bool stepped =
            beat < timeline.firstElongationBeat + 2 ||
            beat == timeline.firstTerminationBeat - 1;
        if (event != null) {
          say(beat.toDouble(), event);
        } else if (stepped) {
          for (final double slice in const <double>[
            0,
            TranslationTimeline.decodingEnd,
            TranslationTimeline.bondEnd,
            TranslationTimeline.translocationEnd,
          ]) {
            say(beat + slice, at(beat + slice + 0.01));
          }
        }
        if (metAt != null && metAt >= beat && metAt < beat + 1) {
          say(metAt, words?.methionine);
        }
      }
      if (i + 1 < _slowBeats.length) {
        final int next = _slowBeats[i + 1].$1;
        say(
          to.toDouble(),
          words?.running(
            to - timeline.firstElongationBeat + 2,
            next - timeline.firstElongationBeat + 1,
            residuesPerSecond,
          ),
          running: true,
        );
      }
    }
    return List<NarrationSpan>.unmodifiable(<NarrationSpan>[
      for (int i = 0; i < changes.length; i++)
        NarrationSpan(
          from: changes[i].at / beats,
          to: i + 1 < changes.length ? changes[i + 1].at / beats : 1,
          title: changes[i].running
              ? 'Elongation'
              : timeline.phaseAt(changes[i].at / beats)?.name ?? '',
          sentence: changes[i].sentence,
          running: changes[i].running,
        ),
    ]);
  }

  /// The stretch of the telling [t] is in.
  NarrationSpan spanAt(double t) {
    int low = 0;
    int high = narration.length - 1;
    while (low < high) {
      final int middle = (low + high + 1) >> 1;
      if (narration[middle].from <= t + 1e-12) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return narration[low];
  }

  /// The sentence on screen at [t]. Standing on a landmark inside a hurried
  /// stretch ([paused] there, as a step lands), it is that moment's own
  /// sentence; played through, the stretch's one sentence holds.
  String? sentenceAt(double t, {bool paused = false}) {
    final NarrationSpan span = spanAt(t);
    if (paused && span.running && landmarkAt(t) != null) {
      return captions?.captionFor(timeline.stateAt(t)) ?? span.sentence;
    }
    return span.sentence;
  }

  // ------------------------------------------------------------ landmarks

  /// The moments the timeline itself names, as `t` and name, in order: the
  /// scrubber's ticks, and where the step buttons go.
  late final List<(double, String)> landmarks = _landmarks();

  List<(double, String)> _landmarks() {
    final List<(double, String)> marks = <(double, String)>[
      (timeline.beatStart(TranslationTimeline.scanBeats), 'Start codon'),
      for (final ({int junction, double t}) passed in timeline.ejcKnockoff)
        (passed.t, 'Exon junction'),
      if (timeline.firstExit case final double exit)
        (exit, 'First residue out'),
      if (timeline.srpWindow case (final double opens, _))
        (opens, 'Signal peptide out'),
      if (timeline.nmdThresholdT case final double decay)
        (decay, 'Last decay codon'),
      (timeline.beatStart(timeline.firstTerminationBeat), 'Stop codon'),
    ];
    return List<(double, String)>.unmodifiable(
      marks..sort(
        ((double, String) a, (double, String) b) => a.$1.compareTo(b.$1),
      ),
    );
  }

  /// The landmark [t] stands on, or null between them.
  String? landmarkAt(double t) {
    for (final (double at, String name) in landmarks) {
      if ((at - t).abs() < 1e-9) {
        return name;
      }
    }
    return null;
  }

  /// The next landmark after [t], or the end.
  double nextLandmark(double t) {
    for (final (double at, _) in landmarks) {
      if (at > t + 1e-9) {
        return at;
      }
    }
    return 1;
  }

  /// The last landmark before [t], or the beginning.
  double previousLandmark(double t) {
    double found = 0;
    for (final (double at, _) in landmarks) {
      if (at >= t - 1e-9) {
        break;
      }
      found = at;
    }
    return found;
  }

  // ------------------------------------------------------------ pace

  /// The pace, leg by leg: each a stretch of beats and the seconds it takes.
  late final List<_Leg> _legs = _pace();

  List<_Leg> _pace() {
    final int beats = timeline.beats;
    // Every beat at which the pace may change: where a sentence begins, the
    // end of scanning, and the ends of each hurried stretch and of its two
    // turns.
    final List<double> edges = <double>[
      0,
      math.min(TranslationTimeline.scanBeats, beats).toDouble(),
      beats.toDouble(),
      for (final NarrationSpan span in narration) span.from * beats,
      for (final ({double from, double to, double turn, double seconds}) run
          in _runs) ...<double>[
        run.from,
        run.from + run.turn,
        run.to - run.turn,
        run.to,
      ],
    ]..sort();
    final List<_Leg> legs = <_Leg>[];
    for (int i = 1; i < edges.length; i++) {
      final double from = edges[i - 1];
      final double to = edges[i];
      if (to - from < 1e-9) {
        continue;
      }
      ({double from, double to, double turn, double seconds})? within;
      for (final ({double from, double to, double turn, double seconds}) run
          in _runs) {
        if (from >= run.from + run.turn - 1e-9 &&
            to <= run.to - run.turn + 1e-9) {
          within = run;
        }
      }
      if (within == null) {
        legs.add(
          _Leg(
            from: from,
            to: to,
            seconds:
                (to - from) *
                (to <= TranslationTimeline.scanBeats + 1e-9
                    ? _scanBeat
                    : slowBeat),
            swell: 0,
          ),
        );
      } else if (legs.isEmpty || legs.last.swell == 0) {
        // One leg for the whole of it, whatever begins inside.
        legs.add(
          _Leg(
            from: within.from + within.turn,
            to: within.to - within.turn,
            seconds: within.seconds,
            swell: _swell,
          ),
        );
      }
    }
    // A sentence stays as long as it takes to read: where its slow legs are
    // shorter than that, each is slowed by the same share.
    for (final NarrationSpan span in narration) {
      final int reading = span.sentence?.length ?? 0;
      if (span.running || reading == 0) {
        continue;
      }
      final List<int> own = <int>[
        for (int i = 0; i < legs.length; i++)
          if (legs[i].swell == 0 &&
              legs[i].from >= span.from * beats - 1e-9 &&
              legs[i].to <= span.to * beats + 1e-9)
            i,
      ];
      double held = 0;
      for (final int i in own) {
        held += legs[i].seconds;
      }
      final double wanted = readSeconds(reading);
      if (held > 0 && held < wanted) {
        for (final int i in own) {
          legs[i] = _Leg(
            from: legs[i].from,
            to: legs[i].to,
            seconds: legs[i].seconds * wanted / held,
            swell: 0,
          );
        }
      }
    }
    // A hurried stretch's one sentence is read through too: where the
    // stretch and the slow beats its sentence runs on through are over
    // sooner, the run itself takes the rest.
    for (final NarrationSpan span in narration) {
      final int reading = span.sentence?.length ?? 0;
      if (!span.running || reading == 0) {
        continue;
      }
      double held = 0;
      int? run;
      for (int i = 0; i < legs.length; i++) {
        if (legs[i].from >= span.from * beats - 1e-9 &&
            legs[i].to <= span.to * beats + 1e-9) {
          held += legs[i].seconds;
          if (legs[i].swell != 0) {
            run = i;
          }
        }
      }
      final double wanted = readSeconds(reading);
      if (run != null && held < wanted) {
        legs[run] = _Leg(
          from: legs[run].from,
          to: legs[run].to,
          seconds: legs[run].seconds + wanted - held,
          swell: _swell,
        );
      }
    }
    double wall = 0;
    for (final _Leg leg in legs) {
      leg.wall = wall;
      wall += leg.seconds;
    }
    return legs;
  }

  /// The playing time in seconds at 1×.
  late final double seconds = _legs.last.wall + _legs.last.seconds;

  /// What a `TimelineController` is given as its beat, so that the whole
  /// plays in [seconds] at 1×.
  late final Duration beat = Duration(
    microseconds: (seconds * 1e6 / timeline.beats).round(),
  );

  /// The speed curve a `TimelineController` plays the timeline with.
  late final SpeedCurve curve = _PacedCurve(_legs, timeline.beats, seconds);

  /// How many seconds into the playing time, at 1×, the timeline reaches [t].
  double secondsAt(double t) => curve.wallAt(t) * seconds;

  /// How many seconds one beat takes at [t], at 1×.
  double secondsPerBeatAt(double t) {
    final double at = t.clamp(0.0, 1.0) * timeline.beats;
    final _Leg leg = _legs[_PacedCurve.legAt(_legs, at)];
    return leg.secondsPerBeat(at);
  }

  /// The stretch of even pace [t] is in: where it begins, as `t`, and the
  /// fewest seconds a beat takes anywhere in it at 1×. A count shown through
  /// it is stepped by what its fastest moment asks, from where it stood as
  /// the stretch began, so that it neither runs nor ever falls.
  ({double from, double fastest}) paceAt(double t) {
    final double at = t.clamp(0.0, 1.0) * timeline.beats;
    final _Leg leg = _legs[_PacedCurve.legAt(_legs, at)];
    return (
      from: leg.from / timeline.beats,
      fastest: leg.seconds / (leg.to - leg.from) / (1 + leg.swell),
    );
  }

  // ------------------------------------------------------------ reduced motion

  /// Every `t` a still frame may sit on under reduced motion, in order: where
  /// each sentence begins, and through a hurried stretch one still about
  /// every five seconds, the first once the picture has turned.
  late final List<double> stills = _stills();

  List<double> _stills() {
    final List<double> marks = <double>[];
    for (final NarrationSpan span in narration) {
      marks.add(span.from);
      if (!span.running) {
        continue;
      }
      for (final ({double from, double to, double turn, double seconds}) run
          in _runs) {
        final double from = run.from / timeline.beats;
        if (from < span.from - 1e-12 || from >= span.to) {
          continue;
        }
        final double a = (run.from + run.turn) / timeline.beats;
        final double b = (run.to - run.turn) / timeline.beats;
        final int parts = math.max(
          1,
          ((secondsAt(b) - secondsAt(a)) / 5).round(),
        );
        for (int i = 0; i < parts; i++) {
          marks.add(a + (b - a) * i / parts);
        }
      }
    }
    return List<double>.unmodifiable(marks..sort());
  }

  /// The moment a still frame shows for the stretch [t] is in: just before
  /// the next still, so that each sentence stands over what it describes
  /// having happened. The end shows the end.
  double settledAt(double t) {
    if (t >= 1 - 1e-12) {
      return 1;
    }
    for (int i = stills.length - 1; i >= 0; i--) {
      if (stills[i] <= t + 1e-12) {
        final double next = i + 1 < stills.length ? stills[i + 1] : 1;
        // A still inside a hurried stretch shows that moment itself.
        return spanAt(stills[i]).running && detailAt(stills[i]) == 0
            ? stills[i]
            : next - 1e-9;
      }
    }
    return 0;
  }

  /// The timeline as a `TimelineController` plays it: the same beats and the
  /// same states, with the telling's stretches as its phases, so that reduced
  /// motion holds one still frame a sentence and not one a quarter of a
  /// codon.
  late final AnimationTimeline<TranslationState> show = _Show(this);

  // ------------------------------------------------------------ a cell's time

  /// How long a cell takes to reach [state]: its residues at
  /// [residuesPerSecond], counted from the first peptide bond. Initiation and
  /// termination are not timed: a cell's pace for those varies too much to
  /// print one number.
  double cellSeconds(TranslationState state) {
    final double bonds =
        state.residues -
        1 +
        (state.phase == TranslationPhase.peptideBond ? state.chainShift : 0);
    return bonds.clamp(0.0, math.max(0, timeline.protein.length - 1)) /
        residuesPerSecond;
  }

  /// The same at [t], as a smooth number: what a hurried stretch counts by.
  double cellSecondsAt(double t) =>
      (timeline.madeAt(t) - 1).clamp(
        0.0,
        math.max(0, timeline.protein.length - 1),
      ) /
      residuesPerSecond;

  /// How long the whole chain takes a cell.
  double get cellTotal =>
      math.max(0, timeline.protein.length - 1) / residuesPerSecond;
}

/// One stretch of beats and the seconds it takes at 1×.
final class _Leg {
  _Leg({
    required this.from,
    required this.to,
    required this.seconds,
    required this.swell,
  });

  final double from;
  final double to;
  final double seconds;

  /// 0 for an even pace; otherwise how far the speed swells in the middle
  /// and falls away at the ends, about the same mean.
  final double swell;

  /// When it begins, in seconds at 1×.
  double wall = 0;

  /// How far through its beats it is, [w] of the way through its seconds.
  double along(double w) =>
      swell == 0 ? w : w - swell * math.sin(2 * math.pi * w) / (2 * math.pi);

  /// How far through its seconds it is, [x] of the way through its beats.
  double elapsed(double x) {
    if (swell == 0) {
      return x;
    }
    double low = 0;
    double high = 1;
    for (int i = 0; i < 40; i++) {
      final double middle = (low + high) / 2;
      if (along(middle) < x) {
        low = middle;
      } else {
        high = middle;
      }
    }
    return (low + high) / 2;
  }

  double secondsPerBeat(double beat) {
    final double mean = seconds / (to - from);
    if (swell == 0) {
      return mean;
    }
    final double w = elapsed(((beat - from) / (to - from)).clamp(0.0, 1.0));
    return mean / (1 - swell * math.cos(2 * math.pi * w));
  }
}

/// The director's pace as the controller reads it: exact at every leg's
/// ends, so a sentence begins when its leg does.
final class _PacedCurve extends SpeedCurve {
  const _PacedCurve(this._legs, this._beats, this._seconds);

  final List<_Leg> _legs;
  final int _beats;
  final double _seconds;

  /// The leg [beat] falls in.
  static int legAt(List<_Leg> legs, double beat) {
    int low = 0;
    int high = legs.length - 1;
    while (low < high) {
      final int middle = (low + high + 1) >> 1;
      if (legs[middle].from <= beat) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return low;
  }

  @override
  double tAt(double wall) {
    final double at = wall.clamp(0.0, 1.0) * _seconds;
    int low = 0;
    int high = _legs.length - 1;
    while (low < high) {
      final int middle = (low + high + 1) >> 1;
      if (_legs[middle].wall <= at) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    final _Leg leg = _legs[low];
    final double w = ((at - leg.wall) / leg.seconds).clamp(0.0, 1.0);
    return ((leg.from + (leg.to - leg.from) * leg.along(w)) / _beats).clamp(
      0.0,
      1.0,
    );
  }

  @override
  double wallAt(double t) {
    final double beat = t.clamp(0.0, 1.0) * _beats;
    final _Leg leg = _legs[legAt(_legs, beat)];
    final double x = ((beat - leg.from) / (leg.to - leg.from)).clamp(0.0, 1.0);
    return ((leg.wall + leg.seconds * leg.elapsed(x)) / _seconds).clamp(
      0.0,
      1.0,
    );
  }
}

/// The translation with the director's stretches as its phases.
final class _Show extends AnimationTimeline<TranslationState> {
  _Show(this._director);

  final TranslationDirector _director;

  @override
  int get beats => _director.timeline.beats;

  @override
  late final List<PhaseMark> phases = List<PhaseMark>.unmodifiable(<PhaseMark>[
    for (final double t in _director.stills)
      PhaseMark(
        name: _director.spanAt(t).title,
        t: t,
        captionKey: _director.spanAt(t).running ? 'running' : 'told',
      ),
  ]);

  @override
  TranslationState stateAt(double t) => _director.timeline.stateAt(t);
}
