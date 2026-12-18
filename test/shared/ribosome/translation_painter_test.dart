import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:helixpeek/core/biology/gene_record.dart';
import 'package:helixpeek/core/theme/app_theme.dart';
import 'package:helixpeek/features/gene_lookup/data/models/gene_record_dto.dart';
import 'package:helixpeek/shared/ribosome/caption_generator.dart';
import 'package:helixpeek/shared/ribosome/director.dart';
import 'package:helixpeek/shared/ribosome/translation_painter.dart';
import 'package:helixpeek/shared/ribosome/translation_pick.dart';
import 'package:helixpeek/shared/ribosome/translation_timeline.dart';

GeneRecord _gene(String gene) => GeneRecordDto.fromJson(
  jsonDecode(File('test/fixtures/mock/gene_$gene.json').readAsStringSync())
      as Map<String, dynamic>,
).toEntity();

void main() {
  final GeneRecord insulin = _gene('ins');
  final TranslationTimeline translation = TranslationTimeline(insulin);

  final TranslationInks inks = TranslationInks.from(
    AppTheme.analysis.colorScheme,
    AppTheme.analysis.extension()!,
    AppTheme.analysis.extension()!,
  );
  final TranslationDirector director = TranslationDirector(
    translation,
    captions: CaptionGenerator(translation, insulin),
  );

  group('the painter', () {
    void paintAt(
      TranslationTimeline timeline,
      double t,
      Size size, {
      double Function(double t)? detail,
      TranslationPick? picked,
    }) {
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final Canvas canvas = Canvas(recorder);
      TranslationPainter(
        timeline: timeline,
        at: () => t,
        inks: inks,
        detail: detail,
        picked: () => picked,
      ).paint(canvas, size);
      recorder.endRecording().dispose();
    }

    test('draws every phase boundary of a translation, at two widths', () {
      for (final Size size in <Size>[
        const Size(390, 560),
        const Size(320, 480),
      ]) {
        for (final double t in translation.boundaries) {
          paintAt(translation, t, size);
        }
      }
    });

    test('draws the whole mRNA where the director hurries, and each turn', () {
      for (final Size size in <Size>[
        const Size(362, 520),
        const Size(292, 300),
      ]) {
        for (int i = 0; i <= 400; i++) {
          paintAt(translation, i / 400, size, detail: director.detailAt);
        }
        final (double from, double to) = director.runs.first;
        for (int i = 0; i <= 20; i++) {
          paintAt(
            translation,
            from + (to - from) * i / 20,
            size,
            detail: director.detailAt,
            picked: const ResiduePick(3),
          );
        }
      }
    });

    test('windows a long gene: dystrophin, anywhere along it', () {
      final GeneRecord dmd = _gene('dmd');
      final TranslationTimeline long = TranslationTimeline(dmd);
      final TranslationDirector paced = TranslationDirector(long);
      for (final double t in <double>[0, 0.001, 0.25, 0.5, 0.75, 0.999, 1]) {
        paintAt(long, t, const Size(390, 560));
        paintAt(long, t, const Size(390, 560), detail: paced.detailAt);
      }
    });

    test('describes each moment for a screen reader', () {
      expect(
        TranslationPainter.describe(translation, translation.stateAt(0)),
        'The small subunit is scanning the 5 prime UTR. 0 of 110 residues '
        'made.',
      );
      // Late in the beat that reads codon 2.
      final TranslationState codon2 = translation.stateAt(
        translation.beatStart(translation.beatOfCodon(2) + 0.99),
      );
      expect(
        TranslationPainter.describe(translation, codon2),
        'Codon 2, alanine. 2 of 110 residues made.',
      );
    });

    test('takes every colour from the theme', () {
      // No colour of the painter's own: each is the theme's, or two of the
      // theme's mixed.
      for (final String file in <String>[
        'translation_painter.dart',
        'translation_geometry.dart',
        'translation_shapes.dart',
        'translation_far.dart',
        'translation_flight.dart',
      ]) {
        final String source = File(
          'lib/shared/ribosome/$file',
        ).readAsStringSync();
        expect(
          RegExp(r'Color\(0x|Color\.fromARGB|Color\.fromRGBO').hasMatch(source),
          isFalse,
          reason: file,
        );
      }
    });
  });

  group('a tRNA', () {
    const Size size = Size(362, 520);
    TranslationPainter painter(double Function() at) => TranslationPainter(
      timeline: translation,
      at: at,
      inks: inks,
    );
    Offset markOf(double t, String id) => painter(
      () => t,
    ).marksAt(size, t).firstWhere((TranslationMark m) => m.id == id).at;

    test('comes in from outside the canvas, and waits beside the A site', () {
      // Codon 3's tRNA sets off during codon 2's beat.
      final double beat = translation.beatOfCodon(2).toDouble();
      final double setsOff = translation.beatStart(
        beat + TranslationTimeline.incomingStart + 0.001,
      );
      expect(translation.stateAt(setsOff).incoming!.codon, 3);
      expect(markOf(setsOff, 'trna 3').dx, greaterThan(size.width + 30));
      // By the beat's end it waits, in sight, short of its codon.
      final double waits = translation.beatStart(beat + 0.999);
      final double seated = translation.beatStart(beat + 1.34);
      expect(markOf(waits, 'trna 3').dx, lessThan(size.width + 30));
      expect(
        markOf(waits, 'trna 3').dx,
        greaterThan(markOf(seated, 'trna 3').dx + 90),
      );
      // The same tRNA, the same place, across the beat's end.
      expect(
        (markOf(waits, 'trna 3') -
                markOf(translation.beatStart(beat + 1.001), 'trna 3'))
            .distance,
        lessThan(2),
      );
    });

    test('leaves from E out of the canvas, never fading in place', () {
      // Codon 2's tRNA is emptied, steps off E as codon 3's beat ends, and
      // is out of sight half way through codon 4's.
      final double beat = translation.beatOfCodon(3).toDouble();
      final double onE = translation.beatStart(beat + 0.86);
      expect(translation.stateAt(onE).e!.codon, 2);
      final double leaving = translation.beatStart(beat + 1.25);
      expect(translation.stateAt(leaving).outgoing!.codon, 2);
      expect(
        markOf(leaving, 'trna 2').dx,
        lessThan(markOf(onE, 'trna 2').dx - 40),
      );
      final double gone = translation.beatStart(
        beat + 1 + TranslationTimeline.outgoingEnd - 0.001,
      );
      expect(markOf(gone, 'trna 2').dx, lessThan(-30));
      // Drawn at full strength all the way.
      for (final double t in <double>[onE, leaving, gone]) {
        expect(
          painter(() => t)
              .marksAt(size, t)
              .firstWhere((TranslationMark m) => m.id == 'trna 2')
              .strength,
          1,
        );
      }
    });
  });

  group('a tap', () {
    const Size size = Size(362, 520);
    final double decoding = translation.beatStart(
      translation.beatOfCodon(3) + 0.34,
    );
    final TranslationPainter close = TranslationPainter(
      timeline: translation,
      at: () => decoding,
      inks: inks,
      detail: director.detailAt,
    );

    test('lands on a tRNA, a residue or a codon, and on nothing else', () {
      Offset markOf(String id) => close
          .marksAt(size, decoding)
          .firstWhere((TranslationMark m) => m.id == id)
          .at;
      expect(close.pickAt(size, decoding, markOf('trna 3')), const TrnaPick(3));
      expect(close.pickAt(size, decoding, markOf('trna 2')), const TrnaPick(2));
      // The chain's first residue, held by the P-site tRNA's end.
      expect(
        close.pickAt(size, decoding, markOf('residue 0')),
        isA<ResiduePick>(),
      );
      // The mRNA under the A site is codon 3; far to the left, the 5′ UTR.
      final List<Offset?> chain = TranslationPainter.chainPositions(
        size,
        translation.stateAt(decoding),
      );
      expect(chain.whereType<Offset>(), isNotEmpty);
      final double mrna = markOf('40S').dy - 40;
      expect(
        close.pickAt(size, decoding, Offset(size.width / 2 + 63, mrna)),
        const CodonPick(3),
      );
      expect(
        close.pickAt(size, decoding, Offset(8, mrna + 14)),
        isA<BasePick>(),
      );
      expect(close.pickAt(size, decoding, const Offset(20, 20)), isNull);
    });

    test('from further off lands on a bead made, or a codon of the mRNA', () {
      final double middle = translation.beatStart(translation.beatOfCodon(80));
      expect(director.detailAt(middle), 0);
      TranslationPick? found;
      int residues = 0;
      int codons = 0;
      for (double y = 0; y < size.height; y += 4) {
        for (double x = 0; x < size.width; x += 4) {
          found = close.pickAt(size, middle, Offset(x, y));
          if (found case ResiduePick(:final int residue)) {
            residues++;
            expect(residue, lessThan(79));
          } else if (found is CodonPick) {
            codons++;
          }
        }
      }
      expect(residues, greaterThan(20));
      expect(codons, greaterThan(20));
    });
  });
}
