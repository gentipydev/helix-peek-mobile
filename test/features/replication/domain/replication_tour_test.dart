import 'package:flutter_test/flutter_test.dart';
import 'package:helixpeek/features/replication/domain/genome_replication.dart';
import 'package:helixpeek/features/replication/domain/replication_tour.dart';

/// The two tours: one model, one clock, two lengths. The essentials tour is
/// the fork's story in about a minute, in plain captions; the full tour is
/// every chapter as it always was.
void main() {
  const ReplicationTour essentials = ReplicationTour.essentials;
  const ReplicationTour full = ReplicationTour.full;

  test('the full tour is every chapter, on its own clock, as before', () {
    expect(full.seconds, 212);
    expect(ReplicationTimeline.durationSeconds, 212);
    expect(full.stops.length, ReplicationChapter.values.length);
    for (final ReplicationChapter chapter in ReplicationChapter.values) {
      final TourStop stop = full.stops[chapter.index];
      expect(stop.view, chapter);
      expect(stop.title, chapter.title);
      expect(stop.second, chapter.second);
      expect(stop.cut, isFalse, reason: 'the full tour never cuts');
      // A moment with no tour named is the full tour's.
      final ReplicationMoment moment = ReplicationMoment(chapter.second);
      expect(moment.tour, full);
      expect(moment.chapter, chapter);
      expect(moment.frame.seconds, closeTo(chapter.modelSecond, 1e-9));
      expect(moment.shown, 1);
    }
    expect(const ReplicationMoment(212).frame.seconds, closeTo(120, 1e-9));
    expect(const ReplicationTimeline().tour, full);
    expect(const ReplicationTimeline().beats, 212);
  });

  test('the essentials tour tells the fork\'s story in about a minute', () {
    expect(essentials.seconds, inInclusiveRange(60, 75));
    expect(const ReplicationTimeline(essentials).beats, essentials.seconds);
    // One DNA becomes two; helicase; a primer; the leading strand; the
    // lagging strand in fragments; the fragments joined; two duplexes.
    expect(
      <String>[for (final TourStop stop in essentials.stops) stop.key],
      <String>[
        'opening',
        'helicase',
        'primer',
        'polymerase',
        'leading',
        'lagging',
        'joined',
        'result',
      ],
    );
    expect(essentials.stops.first.second, 0);
    for (int k = 1; k < essentials.stops.length; k++) {
      expect(
        essentials.stops[k].second,
        greaterThan(essentials.stops[k - 1].second),
      );
    }
    // Each long enough to read its caption: two seconds, and one for every
    // fourteen characters, as the app paces a caption elsewhere.
    for (int k = 0; k < essentials.stops.length; k++) {
      final TourStop stop = essentials.stops[k];
      final String caption = ReplicationMoment(stop.second, essentials).caption;
      expect(
        essentials.endOf(k) - stop.second,
        greaterThanOrEqualTo(2 + caption.length / 14),
        reason: '${stop.key}: "$caption"',
      );
    }
  });

  test('both tours run on the same model, which never runs backwards', () {
    for (final ReplicationTour tour in ReplicationTour.values) {
      double last = double.negativeInfinity;
      double fastest = 0;
      for (int frame = 0; frame <= tour.seconds * 60; frame++) {
        final ReplicationMoment moment = ReplicationMoment(frame / 60, tour);
        final double model = moment.frame.seconds;
        expect(model, greaterThanOrEqualTo(last), reason: '${frame / 60} s');
        if (frame > 0 && moment.shown > 0.02) {
          fastest = fastest > (model - last) * 60
              ? fastest
              : (model - last) * 60;
        }
        last = model;
      }
      // The essentials tour is the full one's model, abridged: within its
      // span, and nowhere played faster than the full tour plays its fork.
      if (tour == essentials) {
        expect(
          const ReplicationMoment(0, essentials).frame.seconds,
          greaterThanOrEqualTo(const ReplicationMoment(0).frame.seconds),
        );
        expect(last, lessThanOrEqualTo(120));
        expect(fastest, lessThan(1.5));
      }
    }
    // It ends on two finished duplexes: the nick sealed, the clamp gone.
    final ReplicationFrame end = ReplicationMoment(
      essentials.seconds.toDouble(),
      essentials,
    ).frame;
    expect(end.sealed, isTrue);
    expect(end.laggingAt(89), DaughterBase.dna);
    expect(end.laggingAt(90), DaughterBase.dna);
  });

  test('a stop begins on its model second, and a cut is whole on arrival', () {
    for (int k = 0; k < essentials.stops.length; k++) {
      final TourStop stop = essentials.stops[k];
      expect(
        ReplicationMoment(stop.second, essentials).frame.seconds,
        closeTo(stop.modelSecond, 1e-9),
        reason: stop.key,
      );
      expect(ReplicationMoment(stop.second, essentials).stop, stop);
      if (stop.cut) {
        // Nothing shows at the cut; all of it a dissolve later, and before.
        expect(ReplicationMoment(stop.second, essentials).shown, 0);
        for (final double beside in <double>[
          -ReplicationTour.dissolve,
          ReplicationTour.dissolve,
        ]) {
          expect(
            ReplicationMoment(stop.second + beside, essentials).shown,
            closeTo(1, 1e-9),
            reason: stop.key,
          );
        }
      }
    }
  });

  test('stops that share a view are one run of it', () {
    final int polymerase = essentials.stops.indexWhere(
      (TourStop stop) => stop.key == 'polymerase',
    );
    expect(essentials.runOf(polymerase), (polymerase, polymerase + 1));
    expect(essentials.runOf(polymerase + 1), (polymerase, polymerase + 1));
    // The opening and the ending share a view, and are not neighbours.
    expect(essentials.runOf(0), (0, 0));
    for (int k = 0; k < full.stops.length; k++) {
      expect(full.runOf(k), (k, k));
    }
  });

  test('a reader changing tours keeps their place in the model', () {
    for (final TourStop stop in essentials.stops) {
      // Into the full tour: the very moment.
      for (final double into in <double>[0, 2.5]) {
        final double model = ReplicationMoment(
          stop.second + into,
          essentials,
        ).frame.seconds;
        expect(
          ReplicationMoment(full.secondAt(model)).frame.seconds,
          closeTo(model, 1e-6),
          reason: stop.key,
        );
      }
    }
    // Into the essentials tour: the moment where it shows it, and the next
    // thing it shows where it leaves the moment out.
    expect(essentials.secondAt(-40), 0, reason: 'before the fork');
    expect(
      ReplicationMoment(essentials.secondAt(10), essentials).frame.seconds,
      closeTo(10, 1e-6),
    );
    final TourStop lagging = essentials.stops.firstWhere(
      (TourStop stop) => stop.key == 'lagging',
    );
    expect(essentials.secondAt(50), lagging.second, reason: 'left out');
    expect(essentials.secondAt(119.5), essentials.seconds);
  });

  test('an essentials caption is one plain sentence, naming one protein at '
      'most', () {
    const List<String> proteins = <String>[
      'helicase',
      'primase',
      'polymerase',
      'ligase',
      'topoisomerase',
      'CMG',
      'MCM',
      'RPA',
      'PCNA',
      'RFC',
      'FEN1',
      'Pol ',
      'ORC',
      'Cdc',
      'Cdt1',
      'GINS',
      'clamp',
    ];
    final Set<String> captions = <String>{};
    for (double s = 0; s <= essentials.seconds; s += 0.25) {
      captions.add(ReplicationMoment(s, essentials).caption);
    }
    // One for each stop, and no more: a stop says one thing.
    expect(captions.length, essentials.stops.length);
    for (final String caption in captions) {
      expect(caption.endsWith('.'), isTrue, reason: caption);
      expect('.'.allMatches(caption).length, 1, reason: caption);
      expect(caption.contains(RegExp('[;!?(]')), isFalse, reason: caption);
      expect(caption.length, lessThanOrEqualTo(92), reason: caption);
      final int named = proteins
          .where(
            (String protein) =>
                caption.toLowerCase().contains(protein.toLowerCase()),
          )
          .length;
      expect(named, lessThanOrEqualTo(1), reason: caption);
      // Written out, never in the field's shorthand.
      for (final String shorthand in <String>['5′', '3′', 'ssDNA', ' nt']) {
        expect(caption.contains(shorthand), isFalse, reason: caption);
      }
    }
    // The opening says what replication is before any protein is named.
    final String opening = const ReplicationMoment(0, essentials).caption;
    expect(
      proteins.any(
        (String protein) =>
            opening.toLowerCase().contains(protein.toLowerCase()),
      ),
      isFalse,
    );
    expect(opening, contains('copies its DNA'));
    expect(
      ReplicationMoment(essentials.seconds.toDouble(), essentials).caption,
      contains('one old strand and one new'),
    );
  });

  test('the full tour keeps its captions', () {
    expect(
      const ReplicationMoment(0).caption,
      'A/T-rich DNA opens first: an A·T pair has two hydrogen bonds, a G·C '
      'pair three.',
    );
    expect(
      const ReplicationMoment(51).caption,
      'CMG, powered by ATP, separates the parental strands; the DNA ahead '
      'winds tighter.',
    );
    expect(
      const ReplicationMoment(190).caption,
      'DNA ligase seals the remaining nick in the new backbone.',
    );
    expect(
      const ReplicationMoment(212).caption,
      'Each duplex has one old and one new strand. Both forks move on, away '
      'from the origin.',
    );
  });
}
