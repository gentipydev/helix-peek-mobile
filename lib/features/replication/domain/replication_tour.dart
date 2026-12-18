import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../shared/motion/animation_timeline.dart';
import 'genome_replication.dart';
import 'monotone_curve.dart';

/// A view of replication, and where the full tour visits it: an origin
/// firing into two forks, then the processes that run together at the upper
/// fork. The first clock is the full tour's playback time; the second is the
/// synthesis model's time, negative before the tour joins the upper fork.
/// Extra time lets each machine be seen. The essentials tour visits a few of
/// these views on a clock of its own ([ReplicationTour.stops]).
enum ReplicationChapter {
  origin('Origin', 0, -60),
  licensing('Pre-replication complex', 8, -52),
  firing('Origin firing', 20, -40),
  bubble('Two forks', 30, -30),
  overview('Replication fork', 44, 0),
  helicase('Helicase', 48, 0.8),
  binding('Strand-binding proteins', 58, 3.2),
  topoisomerase('Topoisomerase', 68, 5.6),
  primase('Primase', 82, 8),
  polymerase('DNA polymerase', 92, 12),
  leading('Leading strand', 106, 24),
  lagging('Lagging strand', 118, 32),
  nextPrimer('Next primer', 136, 50),
  fragments('Okazaki fragments', 148, 62),
  replacement('Replacing primers', 174, 88),
  ligase('DNA ligase', 188, 102),
  result('Final result', 200, 114);

  const ReplicationChapter(this.title, this.second, this.modelSecond);
  final String title;
  final double second;
  final double modelSecond;
}

/// One stop of a tour: a [view] of the model, from playback [second], when
/// the model stands at [modelSecond].
@immutable
class TourStop {
  const TourStop(
    this.key,
    this.title,
    this.view,
    this.second,
    this.modelSecond, {
    this.cut = false,
    this.modelEnd,
  });

  /// The stop's name in keys: its caption's, and its labels'.
  final String key;

  /// What the transport bar and a screen reader call it.
  final String title;

  /// Where the camera looks and which words are on the scene.
  final ReplicationChapter view;
  final double second;
  final double modelSecond;

  /// Whether the model jumps to [modelSecond] here instead of running on to
  /// it: the scene dissolves to the ground, and comes back on this stop.
  final bool cut;

  /// Where the model has got to when the stop ends, where the next stop
  /// does not say: before a cut, and at the end of the tour.
  final double? modelEnd;
}

/// The two lengths of the tour, on one model and one clock.
///
/// Full detail is every chapter, start to end. Essentials is the fork's
/// story in about a minute: excerpts of the same model, played no faster
/// than the full tour plays its fork, so nothing in it moves faster than it
/// was staged to, each stop long enough to read its caption. Where it leaves
/// the model's time out it dissolves across the gap ([TourStop.cut]);
/// nothing on screen ever jumps.
enum ReplicationTour {
  essentials('Essentials', 67),
  full('Full detail', ReplicationTimeline.durationSeconds);

  const ReplicationTour(this.title, this.seconds);
  final String title;

  /// How long the tour plays at 1×.
  final int seconds;

  /// Half of a dissolve across a cut: out to the ground, then back.
  static const double dissolve = 0.5;

  static const List<TourStop> _essentials = <TourStop>[
    TourStop(
      'opening',
      'One DNA becomes two',
      ReplicationChapter.overview,
      0,
      0,
    ),
    TourStop('helicase', 'Helicase', ReplicationChapter.helicase, 8, 2),
    TourStop('primer', 'Primer', ReplicationChapter.primase, 15, 7.6),
    TourStop(
      'polymerase',
      'DNA polymerase',
      ReplicationChapter.leading,
      23,
      15,
    ),
    TourStop(
      'leading',
      'Leading strand',
      ReplicationChapter.leading,
      31.5,
      20.5,
      modelEnd: 25.5,
    ),
    TourStop(
      'lagging',
      'Lagging strand',
      ReplicationChapter.fragments,
      39.5,
      77,
      cut: true,
      modelEnd: 86.5,
    ),
    TourStop(
      'joined',
      'Fragments joined',
      ReplicationChapter.ligase,
      49,
      101.5,
      cut: true,
    ),
    TourStop(
      'result',
      'Two DNA molecules',
      ReplicationChapter.overview,
      57.5,
      110.5,
      modelEnd: 118.5,
    ),
  ];

  static final List<TourStop> _full = List<TourStop>.unmodifiable(<TourStop>[
    for (final ReplicationChapter chapter in ReplicationChapter.values)
      TourStop(
        chapter.name,
        chapter.title,
        chapter,
        chapter.second,
        chapter.modelSecond,
        modelEnd: chapter == ReplicationChapter.values.last ? 120 : null,
      ),
  ]);

  List<TourStop> get stops => switch (this) {
    ReplicationTour.essentials => _essentials,
    ReplicationTour.full => _full,
  };

  /// When stop [index] ends: as the next begins, or with the tour.
  double endOf(int index) =>
      index + 1 < stops.length ? stops[index + 1].second : seconds.toDouble();

  /// The stop on screen at playback [second].
  int stopAt(double second) {
    final List<TourStop> list = stops;
    int index = 0;
    for (int k = 1; k < list.length && second >= list[k].second; k++) {
      index = k;
    }
    return index;
  }

  /// The stops from [index]'s run of one view: the camera holds through it,
  /// and its words stay up.
  (int, int) runOf(int index) {
    final List<TourStop> list = stops;
    int first = index;
    while (first > 0 &&
        !list[first].cut &&
        list[first - 1].view == list[index].view) {
      first--;
    }
    int last = index;
    while (last + 1 < list.length &&
        !list[last + 1].cut &&
        list[last + 1].view == list[index].view) {
      last++;
    }
    return (first, last);
  }

  // Each stretch between cuts is one clock: every stop in it starts exactly
  // on its model second, and between them the model changes speed smoothly
  // instead of lurching at a boundary.
  static final Map<ReplicationTour, List<(double, double, MonotoneCurve)>>
  _clocks = <ReplicationTour, List<(double, double, MonotoneCurve)>>{
    for (final ReplicationTour tour in ReplicationTour.values)
      tour: _clocksOf(tour),
  };

  static List<(double, double, MonotoneCurve)> _clocksOf(ReplicationTour tour) {
    final List<TourStop> list = tour.stops;
    final List<(double, double, MonotoneCurve)> clocks =
        <(double, double, MonotoneCurve)>[];
    int first = 0;
    for (int k = 1; k <= list.length; k++) {
      if (k < list.length && !list[k].cut) {
        continue;
      }
      final double end = tour.endOf(k - 1);
      clocks.add((
        list[first].second,
        end,
        MonotoneCurve(<(double, double)>[
          for (int j = first; j < k; j++) (list[j].second, list[j].modelSecond),
          (end, list[k - 1].modelEnd!),
        ]),
      ));
      first = k;
    }
    return clocks;
  }

  /// The model's time at playback [second].
  double modelAt(double second) {
    final List<(double, double, MonotoneCurve)> clocks = _clocks[this]!;
    for (final (double _, double end, MonotoneCurve clock) in clocks) {
      if (second < end) {
        return clock.at(second);
      }
    }
    return clocks.last.$3.at(second);
  }

  /// How much of the scene shows at playback [second]: 1, but through a
  /// dissolve, and nothing at the cut itself.
  double shownAt(double second) {
    double shown = 1;
    for (final TourStop stop in stops) {
      if (!stop.cut) {
        continue;
      }
      final double from = (second - stop.second).abs() / dissolve;
      if (from < 1) {
        shown = math.min(shown, from * from * (3 - 2 * from));
      }
    }
    return shown;
  }

  /// The playback second at which this tour shows the model at [model], or
  /// the start of the next stretch it shows where it leaves that out: where
  /// a reader changing tours picks the story up.
  double secondAt(double model) {
    final List<(double, double, MonotoneCurve)> clocks = _clocks[this]!;
    for (final (double start, double end, MonotoneCurve clock) in clocks) {
      if (model <= clock.at(start)) {
        return start;
      }
      if (model < clock.at(end)) {
        double low = start;
        double high = end;
        for (int k = 0; k < 40; k++) {
          final double middle = (low + high) / 2;
          if (clock.at(middle) < model) {
            low = middle;
          } else {
            high = middle;
          }
        }
        return (low + high) / 2;
      }
    }
    return seconds.toDouble();
  }
}

@immutable
class ReplicationMoment {
  const ReplicationMoment(this.seconds, [this.tour = ReplicationTour.full]);
  final double seconds;
  final ReplicationTour tour;

  int get stopIndex => tour.stopAt(seconds);
  TourStop get stop => tour.stops[stopIndex];

  /// The view on screen: the stop's.
  ReplicationChapter get chapter => stop.view;

  ReplicationFrame get frame => ReplicationFrame(tour.modelAt(seconds));

  /// How much of the scene shows: less than all of it only as the
  /// essentials tour dissolves across time it leaves out.
  double get shown => tour.shownAt(seconds);

  String get caption => switch (tour) {
    ReplicationTour.essentials => _essential,
    ReplicationTour.full => _detailed,
  };

  // One sentence a stop, in plain words, naming one protein at most.
  String get _essential => switch (stop.key) {
    'opening' =>
      'Before a cell divides it copies its DNA, so that one double helix '
          'becomes two.',
    'helicase' =>
      'Helicase unzips the double helix, separating its two strands.',
    'primer' =>
      'Primase lays down a short RNA primer, the starting point for each '
          'new strand.',
    'polymerase' =>
      'DNA polymerase adds bases one by one, each paired with its partner: '
          'A with T, G with C.',
    'leading' =>
      'This new strand, the leading strand, grows in one continuous run '
          'towards the fork.',
    'lagging' =>
      'The other strand runs the opposite way, so it is built in short '
          'pieces, away from the fork.',
    'joined' =>
      'Each RNA primer is swapped for DNA, and ligase seals the pieces into '
          'one strand.',
    _ =>
      'Two double helices now stand where there was one, each with one old '
          'strand and one new.',
  };

  String get _detailed => switch (chapter) {
    ReplicationChapter.origin =>
      'A/T-rich DNA opens first: an A·T pair has two hydrogen bonds, a G·C '
          'pair three.',
    ReplicationChapter.licensing =>
      frame.seconds < -47.5
          ? 'In G1, ORC and Cdc6 bind the origin; Cdt1 brings MCM2–7 rings.'
          : 'Two MCM2–7 rings close round the DNA head to head: the '
                'pre-replication complex.',
    ReplicationChapter.firing =>
      frame.seconds < -36
          ? 'In S phase, kinases add Cdc45 and GINS to each MCM ring, making '
                'two CMG helicases.'
          : 'The A/T-rich DNA melts first. Each CMG closes round one strand, '
                'and they pass each other.',
    ReplicationChapter.bubble =>
      frame.seconds < -16
          ? 'Two forks leave the origin in opposite directions: replication '
                'is bidirectional.'
          : 'Each fork’s leading strand starts at the origin, and its lagging '
                'strand ends there.',
    ReplicationChapter.overview =>
      'One fork, two new strands. Follow the machinery at work.',
    ReplicationChapter.helicase =>
      'CMG, powered by ATP, separates the parental strands; the DNA ahead '
          'winds tighter.',
    ReplicationChapter.binding =>
      'RPA, the human SSB, stops single strands reannealing and shields them '
          'from nucleases.',
    ReplicationChapter.topoisomerase =>
      frame.seconds < 6
          ? 'Unwinding overwinds the DNA ahead: it is wound tighter and tighter.'
          : frame.seconds < 7
          ? 'Topoisomerase II cuts both strands, holds the cut ends, and '
                'passes another duplex through.'
          : 'It rejoins the ends it holds, and the DNA ahead relaxes.',
    ReplicationChapter.primase || ReplicationChapter.nextPrimer =>
      frame.seconds - (chapter == ReplicationChapter.primase ? 8 : 50) < 4
          ? 'Primase makes a short RNA primer: DNA polymerases can only '
                'extend an existing 3′ end.'
          : 'Pol α adds DNA to the RNA primer, then hands it on.',
    ReplicationChapter.polymerase =>
      frame.seconds < ReplicationFrame.primerDoneAt(0)
          ? 'Pol α adds DNA to the RNA primer, then hands it on.'
          : frame.seconds < ReplicationFrame.handoffAt(0)
          ? 'RFC opens the PCNA ring and closes it round the primer end; '
                'Pol δ takes over.'
          : 'PCNA holds Pol δ on the DNA as the fragment grows.',
    ReplicationChapter.leading =>
      'Pol ε copies continuously towards the fork, adding at the 3′ end.',
    ReplicationChapter.lagging =>
      frame.seconds < 46
          ? 'Pol δ builds a short fragment away from the fork, still 5′ → 3′.'
          : 'Pol δ reaches the previous fragment’s RNA primer.',
    ReplicationChapter.fragments =>
      'The next Okazaki fragment grows back towards the earlier primer.',
    ReplicationChapter.replacement =>
      'Pol δ displaces the RNA primer into a flap; FEN1 cuts the flap away.',
    ReplicationChapter.ligase =>
      'DNA ligase seals the remaining nick in the new backbone.',
    ReplicationChapter.result =>
      'Each duplex has one old and one new strand. Both forks move on, away '
          'from the origin.',
  };

  String get description => '${stop.title}. $caption';

  @override
  bool operator ==(Object other) =>
      other is ReplicationMoment &&
      other.seconds == seconds &&
      other.tour == tour;

  @override
  int get hashCode => Object.hash(seconds, tour);
}

class ReplicationTimeline extends AnimationTimeline<ReplicationMoment> {
  const ReplicationTimeline([this.tour = ReplicationTour.full]);

  final ReplicationTour tour;

  /// The full tour's length.
  static const int durationSeconds = 212;

  @override
  int get beats => tour.seconds;

  @override
  List<PhaseMark> get phases => _phases[tour]!;
  static final Map<ReplicationTour, List<PhaseMark>> _phases =
      <ReplicationTour, List<PhaseMark>>{
        for (final ReplicationTour tour in ReplicationTour.values)
          tour: List<PhaseMark>.unmodifiable(
            tour.stops.map(
              (TourStop stop) => PhaseMark(
                name: stop.title,
                t: stop.second / tour.seconds,
                captionKey: stop.key,
              ),
            ),
          ),
      };

  @override
  ReplicationMoment stateAt(double t) =>
      ReplicationMoment(t.clamp(0.0, 1.0) * tour.seconds, tour);

  @override
  bool operator ==(Object other) =>
      other is ReplicationTimeline && other.tour == tour;

  @override
  int get hashCode => tour.hashCode;
}
