import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:helixpeek/core/theme/app_theme.dart';
import 'package:helixpeek/features/replication/domain/genome_replication.dart';
import 'package:helixpeek/features/replication/domain/replication_tour.dart';
import 'package:helixpeek/features/replication/presentation/replication_camera.dart';
import 'package:helixpeek/features/replication/presentation/replication_geometry.dart';
import 'package:helixpeek/features/replication/presentation/replication_inks.dart';
import 'package:helixpeek/features/replication/presentation/replication_molecules.dart';
import 'package:helixpeek/features/replication/presentation/replication_proteins.dart';
import 'package:helixpeek/features/replication/presentation/replication_scene.dart';

/// Base pairing, as the polymerase close-ups show it: every base wears its
/// letter where a letter is large enough to read, each new base is the
/// complement of its template's, and it is seen arriving before it pairs.
/// And what a reader may tap: every protein on the scene answers for itself.
void main() {
  // The scene's canvas on a 390-wide phone, on a 320-wide one as tall, and
  // on the shortest phone: 320 by 568, where the scene is 348 high and
  // drawn at little over half size.
  const Size tall = Size(362, 620);
  const Size narrow = Size(292, 620);
  const Size short = Size(292, 348);
  double scaleOf(Size size) => math.min(size.width / 360, size.height / 600);

  test('a new base is the complement of its template\'s, U for T in RNA', () {
    for (int index = -160; index <= 260; index++) {
      final String written = GenomeReplication.templateAt(index);
      for (final bool leading in <bool>[true, false]) {
        final ({String template, String partner}) dna =
            ReplicationScene.basesAt(index, leading: leading);
        // The leading template is the sequence as written, and the lagging
        // one its partner in the parental duplex.
        expect(
          dna.template,
          leading ? written : GenomeReplication.complement(written),
        );
        expect(dna.partner, GenomeReplication.complement(dna.template));
        expect(<String>{
          dna.template,
          dna.partner,
        }, anyOf(<String>{'A', 'T'}, <String>{'G', 'C'}));
        final ({String template, String partner}) rna =
            ReplicationScene.basesAt(index, leading: leading, rna: true);
        expect(rna.template, dna.template);
        expect(rna.partner, dna.partner == 'T' ? 'U' : dna.partner);
      }
    }
  });

  test('bases are lettered in the polymerase close-ups, and nowhere a '
      'letter would be too small to read', () {
    const Set<ReplicationChapter> polymerase = <ReplicationChapter>{
      ReplicationChapter.polymerase,
      ReplicationChapter.leading,
      ReplicationChapter.lagging,
      ReplicationChapter.fragments,
    };
    for (final ReplicationTour tour in ReplicationTour.values) {
      int closeUps = 0;
      for (double s = 0; s <= tour.seconds; s += 0.5) {
        final ReplicationMoment moment = ReplicationMoment(s, tour);
        final double zoom = ReplicationCamera.at(moment).zoom;
        for (final Size size in <Size>[tall, narrow, short]) {
          final double lettered = ReplicationScene.lettering(
            zoom,
            scaleOf(size),
          );
          // A letter is 4.4 design units high.
          final double height = 4.4 * zoom * scaleOf(size);
          if (height < ReplicationScene.readableLetter - 0.5) {
            expect(lettered, 0, reason: '$s s on $size');
          }
          if (height >= ReplicationScene.readableLetter) {
            expect(lettered, 1, reason: '$s s on $size');
          }
          // Settled on a polymerase, the letters are there in full on a
          // phone of either width. On the shortest phone a letter would be
          // under six pixels high in these views, so none is drawn: there
          // they come only with the closest views, of the flap and the
          // nick.
          if (polymerase.contains(moment.chapter) &&
              zoom >= 2.14 &&
              size != short) {
            expect(lettered, 1, reason: '${tour.name} $s s on $size');
            closeUps++;
          }
          if (size == short && zoom <= 2.3) {
            expect(lettered, 0, reason: '${tour.name} $s s on $size');
          }
          // On the whole fork, and the whole bubble, there are none.
          if (zoom <= 1.05) {
            expect(lettered, 0, reason: '${tour.name} $s s on $size');
          }
        }
      }
      expect(closeUps, greaterThan(40), reason: tour.name);
    }
  });

  test('each new base is seen on its way in before it pairs', () {
    // The leading strand under Pol ε, and a lagging fragment under Pol δ,
    // through the essentials tour's two polymerase stops.
    for (final (String key, bool leading) in <(String, bool)>[
      ('polymerase', true),
      ('lagging', false),
    ]) {
      const ReplicationTour tour = ReplicationTour.essentials;
      final int stop = tour.stops.indexWhere((TourStop s) => s.key == key);
      final Map<int, double> midFlight = <int, double>{};
      final Set<int> paired = <int>{};
      for (
        double s = tour.stops[stop].second;
        s < tour.endOf(stop) - ReplicationTour.dissolve;
        s += 1 / 60
      ) {
        final ReplicationGeometry g = ReplicationGeometry(
          ReplicationMoment(s, tour).frame,
        );
        for (int i = -100; i < 240; i += 5) {
          final double index = i.toDouble();
          final double present = g.presence(index, leading: leading);
          final double arrival = g.arrival(index, leading: leading);
          if (present <= 0 && arrival > 0) {
            midFlight[i] = math.max(midFlight[i] ?? 0, arrival);
          }
          if (present > 0 && !paired.contains(i)) {
            paired.add(i);
            // Docked by the time it starts to pair.
            expect(arrival, 1, reason: '$key base $i at $s s');
          }
          expect(arrival, inInclusiveRange(0, 1));
        }
      }
      // Bases that paired during the stop, not before it began: each was
      // seen coming, most of the way in.
      final Iterable<int> watched = midFlight.keys.where(paired.contains);
      expect(watched.length, greaterThanOrEqualTo(2), reason: key);
      for (final int i in watched) {
        expect(midFlight[i], greaterThan(0.9), reason: '$key base $i');
      }
    }
  });

  testWidgets('a base wears its letter on a tile where it can be read, and '
      'is a plain bar where it cannot', (WidgetTester tester) async {
    late ReplicationInks inks;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.analysis,
        home: Builder(
          builder: (BuildContext context) {
            inks = ReplicationInks.of(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    const Color marker = Color(0xFFFF00FF);
    final ReplicationInks marked = ReplicationInks(
      ground: inks.ground,
      ink: inks.ink,
      quiet: inks.quiet,
      parental: marker,
      newDna: inks.newDna,
      rna: inks.rna,
      helicase: inks.helicase,
      polymerase: inks.polymerase,
      primase: inks.primase,
      rpa: inks.rpa,
      clamp: inks.clamp,
      rfc: inks.rfc,
      nuclease: inks.nuclease,
      ligase: inks.ligase,
      topoisomerase: inks.topoisomerase,
      activeSite: inks.activeSite,
      orc: inks.orc,
      cdc6: inks.cdc6,
      cdt1: inks.cdt1,
    );
    final ReplicationMolecules molecules = ReplicationMolecules();
    addTearDown(molecules.dispose);
    // Pol ε's close-up, well into the full tour's leading-strand chapter.
    const ReplicationMoment moment = ReplicationMoment(112);
    // A bare template base well ahead of Pol ε and behind the CMG.
    final double tip = moment.frame.leadingTip;
    final int base = ((tip + 13) / 5).round() * 5;
    await tester.runAsync(() async {
      // A phone's canvas, and one so small no letter could be read on it.
      for (final (Size size, bool lettered) in <(Size, bool)>[
        (tall, true),
        (const Size(160, 270), false),
      ]) {
        const double ratio = 3;
        final ui.PictureRecorder recorder = ui.PictureRecorder();
        final Canvas canvas = Canvas(recorder)..scale(ratio);
        ReplicationScene(
          timeline: const ReplicationTimeline(),
          at: () => moment.seconds / ReplicationTimeline.durationSeconds,
          molecules: molecules,
          inks: marked,
          showLabels: false,
        ).paint(canvas, size);
        final ui.Picture picture = recorder.endRecording();
        final ui.Image image = await picture.toImage(
          (size.width * ratio).round(),
          (size.height * ratio).round(),
        );
        picture.dispose();
        final Uint8List pixels = (await image.toByteData())!.buffer
            .asUint8List();
        final int width = image.width;
        image.dispose();

        final SceneLayout layout = SceneLayout.at(moment, size);
        expect(
          ReplicationScene.lettering(layout.camera.zoom, layout.scale),
          lettered ? 1 : 0,
        );
        // Where the base's tile is: its middle 5.8 units from its backbone,
        // towards its partner, 5.6 square.
        final Offset middle =
            layout.onCanvas(
              layout.g.template(base.toDouble(), leading: true) +
                  const Offset(5.8, 0),
            ) *
            ratio;
        final double half =
            2.8 * layout.camera.zoom * layout.scale * ratio * 0.9;
        int inTile = 0;
        int worn = 0;
        for (int y = (middle.dy - half).ceil(); y < middle.dy + half; y++) {
          for (int x = (middle.dx - half).ceil(); x < middle.dx + half; x++) {
            final int i = (y * width + x) * 4;
            inTile++;
            if (pixels[i] > 200 && pixels[i + 1] < 60 && pixels[i + 2] > 200) {
              worn++;
            }
          }
        }
        final double share = worn / inTile;
        if (lettered) {
          // The tile, less its letter's strokes.
          expect(share, inInclusiveRange(0.62, 0.95), reason: 'tile');
        } else {
          // Only the base's bar, half as high as a tile.
          expect(share, lessThan(0.6), reason: 'bar');
        }
      }
    });
  });

  test('every protein on the scene answers a tap on it, in both tours', () {
    for (final ReplicationTour tour in ReplicationTour.values) {
      final Set<ProteinKind> seen = <ProteinKind>{};
      for (double s = 0; s <= tour.seconds; s += 0.5) {
        for (final Size size in <Size>[tall, short]) {
          final SceneLayout layout = SceneLayout.at(
            ReplicationMoment(s, tour),
            size,
          );
          final List<ProteinHit> proteins = layout.proteins;
          for (final ProteinHit hit in proteins) {
            seen.add(hit.protein);
            final ProteinHit? found = layout.proteinAt(hit.bounds.center);
            expect(found, isNotNull, reason: '${hit.key} at $s s');
            // Itself, or one whose middle is nearer still: another ring of
            // a stack, or a neighbour within a finger's width.
            if (found!.key != hit.key) {
              expect(
                (found.bounds.center - hit.bounds.center).distance,
                lessThan(2 * SceneLayout.minimumReach),
                reason: '${hit.key} read as ${found.key} at $s s',
              );
            }
          }
          // Off every protein, a tap finds none: the corners of the canvas
          // far from any.
          for (final Offset corner in <Offset>[
            Offset.zero,
            Offset(size.width, 0),
            Offset(0, size.height),
            Offset(size.width, size.height),
          ]) {
            final bool clear = proteins.every(
              (ProteinHit hit) => !hit.bounds
                  .inflate(SceneLayout.minimumReach)
                  .contains(corner),
            );
            if (clear) {
              expect(layout.proteinAt(corner), isNull, reason: '$s s');
            }
          }
        }
      }
      // The full tour shows every protein there is a line for; the
      // essentials tour, the ones its story is about.
      if (tour == ReplicationTour.full) {
        expect(seen, ProteinKind.values.toSet());
      } else {
        expect(
          seen,
          containsAll(<ProteinKind>[
            ProteinKind.helicase,
            ProteinKind.primase,
            ProteinKind.polEpsilon,
            ProteinKind.polDelta,
            ProteinKind.pcna,
            ProteinKind.ligase,
          ]),
        );
      }
    }
  });

  test('a protein is told in one line', () {
    for (final ProteinKind protein in ProteinKind.values) {
      expect(protein.title, isNotEmpty);
      expect(protein.role.endsWith('.'), isTrue, reason: protein.name);
      expect('.'.allMatches(protein.role).length, 1, reason: protein.name);
      expect(protein.role.length, lessThanOrEqualTo(80), reason: protein.name);
    }
  });
}
