import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:helixpeek/core/biology/gene_record.dart';
import 'package:helixpeek/core/catalog/protein_target.dart';
import 'package:helixpeek/core/theme/app_theme.dart';
import 'package:helixpeek/features/gene_lookup/data/models/gene_record_dto.dart';
import 'package:helixpeek/shared/ribosome/caption_generator.dart';
import 'package:helixpeek/shared/ribosome/director.dart';
import 'package:helixpeek/shared/ribosome/translation_painter.dart';
import 'package:helixpeek/shared/ribosome/translation_player.dart';
import 'package:helixpeek/shared/ribosome/translation_timeline.dart';

import '../../support/test_catalog.dart';

/// Nothing flickers, at any speed the player offers, for any protein in the
/// catalog.
///
/// Each translation is walked frame by frame at 60 frames a second, as the
/// controller plays it: at 1× and at the fastest speed. A frame is read as
/// what the painter says it drew ([TranslationPainter.marksAt]: every tRNA,
/// factor, complex and subunit, every bead of the chain, and from further off
/// the ribosome and the chain's leading edge) and what the player writes
/// under it. From one frame to the next:
///
/// - a thing drawn in both has moved less than a finger's width, and is no
///   more than a little stronger or fainter;
/// - a thing drawn in one and not the other was out of the canvas, or all
///   but gone: nothing appears or vanishes in place;
/// - the mRNA's letters, close to, have moved less than half their own
///   width, so they scroll and never strobe;
/// - the sentence has stood as long as it takes to read, and neither count
///   has changed more often in a second than a number can be read.
///
/// And the cutaway is never drawn at a pace at which one cycle cannot be
/// followed.
void main() {
  GeneRecord recordOf(ProteinTarget target) => GeneRecordDto.fromJson(
    jsonDecode(File(target.mockAsset).readAsStringSync())
        as Map<String, dynamic>,
  ).toEntity();

  final TranslationInks inks = TranslationInks.from(
    AppTheme.analysis.colorScheme,
    AppTheme.analysis.extension()!,
    AppTheme.analysis.extension()!,
  );

  /// The canvas of a 390-point phone, and of a 320-point one.
  const List<Size> canvases = <Size>[Size(362, 520), Size(292, 470)];

  /// How far a thing may move in one frame, in points: at the fastest
  /// speed, under half the spacing of the chain's beads, so a row of them
  /// slides and never strobes; and half that at 1×.
  double reach(double speed) => 4 * speed;

  /// How much stronger or fainter a thing may be from one frame to the next.
  double fade(double speed) => 0.06 * speed;

  /// A thing this faint, or this far out of the canvas, may come or go.
  const double gone = 0.16;
  const double outside = 20;

  test('the catalog has proteins to walk', () {
    expect(TestCatalog.all.length, greaterThan(20));
  });

  for (final ProteinTarget target in TestCatalog.all) {
    test('${target.slug}: nothing flickers at 1× or at the fastest speed', () {
      final GeneRecord record = recordOf(target);
      final TranslationTimeline timeline = TranslationTimeline(
        record,
        chain: target.chain,
      );
      final TranslationDirector director = TranslationDirector(
        timeline,
        captions: CaptionGenerator(timeline, record),
      );
      double t = 0;
      final TranslationPainter painter = TranslationPainter(
        timeline: timeline,
        at: () => t,
        inks: inks,
        detail: director.detailAt,
      );

      // The cutaway only where a cycle can be followed, at every speed.
      for (int i = 0; i <= 4000; i++) {
        final double at = i / 4000;
        if (director.detailAt(at) > 0 &&
            at * timeline.beats >= TranslationTimeline.scanBeats) {
          expect(
            director.secondsPerBeatAt(at) / TranslationDirector.fastestSpeed,
            greaterThanOrEqualTo(TranslationDirector.followable),
            reason: 'the cutaway at t $at',
          );
        }
      }

      for (final double speed in <double>[
        1,
        TranslationDirector.fastestSpeed,
      ]) {
        // The 390-point phone at both speeds; the 320-point one at the
        // fastest, where anything that strobes strobes most.
        for (final Size canvas in speed == 1 ? canvases.take(1) : canvases) {
          final Rect inside = (Offset.zero & canvas).inflate(outside);
          final int frames = (director.seconds * 60 / speed).ceil();
          Map<String, TranslationMark> before = <String, TranslationMark>{};
          double ribosome = 0;
          String? sentence;
          double sentenceSince = 0;
          int made = -1;
          String clock = '';
          final List<double> madeChanges = <double>[];
          final List<double> clockChanges = <double>[];
          for (int frame = 0; frame <= frames; frame++) {
            final double wall = math.min(
              director.seconds,
              frame * speed / 60,
            );
            t = director.curve.tAt(wall / director.seconds);
            final String here =
                '${target.slug} at ${speed}x on $canvas, frame $frame '
                '(${wall.toStringAsFixed(2)} s, t $t)';
            final Map<String, TranslationMark> now =
                <String, TranslationMark>{
                  for (final TranslationMark mark in painter.marksAt(canvas, t))
                    mark.id: mark,
                };
            if (frame > 0) {
              for (final TranslationMark mark in now.values) {
                final TranslationMark? was = before[mark.id];
                if (was == null) {
                  expect(
                    mark.strength <= gone || !inside.contains(mark.at),
                    isTrue,
                    reason: '${mark.id} appeared in place, $here: $mark',
                  );
                  continue;
                }
                expect(
                  (mark.strength - was.strength).abs(),
                  lessThanOrEqualTo(fade(speed)),
                  reason: '${mark.id} blinked, $here',
                );
                // The chain's leading edge, from further off, runs along a
                // row and starts the next: an edge beads are made up to,
                // not a thing that moves.
                if (mark.id != 'far chain' &&
                    math.max(mark.strength, was.strength) > gone) {
                  expect(
                    (mark.at - was.at).distance,
                    lessThanOrEqualTo(reach(speed)),
                    reason: '${mark.id} jumped, $here',
                  );
                }
              }
              for (final TranslationMark was in before.values) {
                if (!now.containsKey(was.id)) {
                  expect(
                    was.strength <= gone || !inside.contains(was.at),
                    isTrue,
                    reason: '${was.id} vanished in place, $here: $was',
                  );
                }
              }
              // Close to, the mRNA's letters scroll under half their width.
              final double detail = director.detailAt(t);
              if (detail > 0.5) {
                expect(
                  (timeline.stateAt(t).ribosome - ribosome).abs() *
                      TranslationPainter.pitch,
                  lessThan(0.5 * TranslationPainter.pitch),
                  reason: 'the mRNA strobed, $here',
                );
              }
            }
            before = now;
            ribosome = timeline.stateAt(t).ribosome;

            // The words: each sentence read through before the next.
            final String? said = director.sentenceAt(t);
            if (said != sentence) {
              if (sentence != null && frame > 0) {
                expect(
                  wall - sentenceSince,
                  greaterThanOrEqualTo(
                    TranslationDirector.readSeconds(sentence.length) - 0.05,
                  ),
                  reason: '"$sentence" went too soon, $here',
                );
              }
              sentence = said;
              sentenceSince = wall;
            }
            // The numbers: neither changing more often in any second
            // than a number can be read, but for the once each catches up
            // where the pace changes.
            final ({int made, String clock}) counted =
                TranslationPlayer.countedAt(director, t, speed);
            final double real = frame / 60;
            if (counted.made != made) {
              made = counted.made;
              madeChanges.add(real);
            }
            if (counted.clock != clock) {
              clock = counted.clock;
              clockChanges.add(real);
            }
            for (final (String name, List<double> changes)
                in <(String, List<double>)>[
                  ('the residue count', madeChanges),
                  ('the cell clock', clockChanges),
                ]) {
              changes.removeWhere((double at) => at <= real - 1);
              expect(
                changes.length,
                lessThanOrEqualTo(TranslationPlayer.changesPerSecond + 2),
                reason: '$name ran, $here',
              );
            }
          }
          expect(made, timeline.protein.length, reason: target.slug);
        }
      }
    });
  }
}
