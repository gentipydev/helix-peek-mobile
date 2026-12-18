import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:helixpeek/core/biology/gene_record.dart';
import 'package:helixpeek/core/catalog/protein_target.dart';
import 'package:helixpeek/features/gene_lookup/data/models/gene_record_dto.dart';
import 'package:helixpeek/shared/motion/animation_timeline.dart';
import 'package:helixpeek/shared/ribosome/caption_generator.dart';
import 'package:helixpeek/shared/ribosome/director.dart';
import 'package:helixpeek/shared/ribosome/translation_pick.dart';
import 'package:helixpeek/shared/ribosome/translation_timeline.dart';

import '../../support/test_catalog.dart';

GeneRecord _gene(String gene) => GeneRecordDto.fromJson(
  jsonDecode(File('test/fixtures/mock/gene_$gene.json').readAsStringSync())
      as Map<String, dynamic>,
).toEntity();

/// Every caption a translation shows: one per phase, and one per sampled
/// moment inside each beat.
List<String> _captions(TranslationTimeline timeline, CaptionGenerator words) {
  final Set<String> seen = <String>{};
  final List<double> ts = <double>[
    ...timeline.boundaries,
    for (int b = 0; b < timeline.beats; b++)
      for (final double u in <double>[0.1, 0.45, 0.7, 0.9])
        timeline.beatStart(b + u),
  ];
  for (final double t in ts) {
    final String? caption = words.captionFor(timeline.stateAt(t));
    if (caption != null) {
      seen.add(caption);
    }
  }
  return seen.toList();
}

/// A name no caption may carry: every catalog protein's display name, and
/// its gene symbol as a word, except where the symbol is itself a codon (GCG
/// is glucagon's gene and alanine's codon).
bool _names(String caption) {
  for (final ProteinTarget target in TestCatalog.all) {
    if (caption.toLowerCase().contains(target.display.toLowerCase())) {
      return true;
    }
    final String gene = target.gene;
    if (!RegExp(r'^[ACGT]+$').hasMatch(gene) &&
        RegExp('\\b${RegExp.escape(gene)}\\b').hasMatch(caption)) {
      return true;
    }
  }
  return false;
}

void main() {
  final Map<String, GeneRecord> records = <String, GeneRecord>{
    'insulin': _gene('ins'),
    'p53': _gene('tp53'),
    'relaxin 2': _gene('rln2'),
  };

  group('captions', () {
    records.forEach((String name, GeneRecord record) {
      test('$name: built from the record, and naming no protein', () {
        final TranslationTimeline timeline = TranslationTimeline(record);
        final List<String> captions = _captions(
          timeline,
          CaptionGenerator(timeline, record),
        );
        expect(captions.length, greaterThan(10));
        for (final String caption in captions) {
          expect(_names(caption), isFalse, reason: caption);
          expect(caption, endsWith('.'), reason: caption);
        }
      });
    });

    test('insulin’s say what its record says', () {
      final GeneRecord record = records['insulin']!;
      final TranslationTimeline timeline = TranslationTimeline(record);
      final CaptionGenerator words = CaptionGenerator(timeline, record);
      final List<String> captions = _captions(timeline, words);

      expect(
        words.captionFor(timeline.stateAt(0)),
        'The small subunit scans the 5′ UTR, 59 bases, from the cap to the '
        'start codon.',
      );
      final String minus3 = timeline.mrna[timeline.cdsStart - 3];
      final String plus4 = timeline.mrna[timeline.cdsStart + 3];
      expect(
        words.captionFor(timeline.stateAt(timeline.beatStart(3.5))),
        'The large subunit joins at the start codon. Around it, the Kozak '
        'context reads $minus3 at −3 and $plus4 at +4.',
      );
      expect(captions, contains('Residue 24 ends the signal peptide.'));
      expect(
        captions,
        contains(
          'All 24 residues of the signal peptide are out of the tunnel: '
          'signal recognition particle can bind them now.',
        ),
      );
      expect(
        captions.where(
          (String c) => c.contains('knocks off its exon junction'),
        ),
        hasLength(1),
        reason: 'the 5′ UTR junction is passed while scanning, not decoding',
      );
      expect(
        captions,
        contains(
          'The stop codon UAG reaches the A site. No tRNA reads it; a release '
          'factor does.',
        ),
      );
      expect(
        captions.where((String c) => c.contains('mature chain')),
        isNotEmpty,
      );
      // The first methionine's fate is said once, when its residue is out
      // of the tunnel, and not again as the subunits part.
      expect(
        words.methionine,
        'Residue 2 is alanine, small enough for methionine aminopeptidase to '
        'clip the first methionine off.',
      );
      expect(
        words.captionFor(timeline.stateAt(1)),
        'The two subunits part and let go of the mRNA.',
      );
      expect(
        words.eventAt(timeline.nmdThresholdCodon!),
        'A stop codon here, at codon 44, or before it would sit more than 55 '
        'bases upstream of the last exon junction: nonsense-mediated decay '
        'would destroy the mRNA.',
      );
    });

    test('one sentence holds through a stretch hurried through', () {
      final GeneRecord record = records['insulin']!;
      final TranslationTimeline timeline = TranslationTimeline(record);
      final CaptionGenerator words = CaptionGenerator(timeline, record);
      expect(
        words.running(4, 34, TranslationDirector.residuesPerSecond),
        'Codons 4 to 34 are read the same way, a residue for each: about 5.6 '
        'a second in a cell.',
      );
      // Insulin's second junction is passed as codon 64 is read.
      expect(
        words.running(62, 109, TranslationDirector.residuesPerSecond),
        endsWith(
          'The ribosome passes one exon junction and knocks off its complex.',
        ),
      );
    });

    test('what a reader taps is named from the record', () {
      final GeneRecord record = records['insulin']!;
      final TranslationTimeline timeline = TranslationTimeline(record);
      final CaptionGenerator words = CaptionGenerator(timeline, record);
      final TranslationState decoding = timeline.stateAt(
        timeline.beatStart(timeline.beatOfCodon(3) + 0.3),
      );
      expect(
        words.nameOf(const ResiduePick(0), decoding),
        'Met1 · methionine · signal peptide',
      );
      expect(
        words.nameOf(const ResiduePick(24), decoding),
        'Phe25 · phenylalanine · insulin B chain',
      );
      // Between the B chain and the C-peptide: in no region.
      expect(words.nameOf(const ResiduePick(54), decoding), 'Arg55 · arginine');
      expect(
        words.nameOf(const CodonPick(1), decoding),
        'Codon 1 · AUG · start codon, Met1',
      );
      expect(
        words.nameOf(const CodonPick(3), decoding),
        'Codon 3 · CUG · Leu3',
      );
      expect(
        words.nameOf(const CodonPick(111), decoding),
        'Stop codon · UAG · read by a release factor',
      );
      // The tRNA coming in brings its residue; the one in P holds the chain;
      // once the chain has moved on, a tRNA is empty.
      expect(
        words.nameOf(const TrnaPick(3), decoding),
        'tRNA · anticodon 3′-GAC-5′ on codon 3, CUG · brings Leu3',
      );
      expect(
        words.nameOf(const TrnaPick(2), decoding),
        'tRNA · anticodon 3′-CGG-5′ on codon 2, GCC · holds the chain, 2 '
        'residues',
      );
      expect(
        words.nameOf(
          const TrnaPick(2),
          timeline.stateAt(timeline.beatStart(timeline.beatOfCodon(3) + 0.9)),
        ),
        'tRNA · anticodon 3′-CGG-5′ on codon 2, GCC · empty, its Ala2 given '
        'to the chain',
      );
      expect(
        words.nameOf(const BasePick(11), decoding),
        '5′ UTR · base 12 of 59 · ${timeline.rna[11]}',
      );
      expect(
        words.nameOf(BasePick(timeline.stopCodonStart + 3), decoding),
        '3′ UTR · base 1 of 73 · ${timeline.rna[timeline.stopCodonStart + 3]}',
      );
    });

    test('p53 has no signal peptide, and keeps its methionine', () {
      final GeneRecord record = records['p53']!;
      final TranslationTimeline timeline = TranslationTimeline(record);
      final CaptionGenerator words = CaptionGenerator(timeline, record);
      final List<String> captions = _captions(timeline, words);
      expect(
        captions.where((String c) => c.contains('signal peptide')),
        isEmpty,
      );
      expect(
        words.methionine,
        'Residue 2 is glutamate, so the first methionine stays.',
      );
    });

    test('a caption that cannot be built is null, not invented', () {
      final GeneRecord record = records['insulin']!;
      // An mRNA that starts on its start codon: no 5′ UTR to scan, and no
      // base at −3 for the Kozak context.
      final TranslationTimeline bare = TranslationTimeline.raw(
        mrna: 'ATGGCCTTTTAAGG',
        cdsStart: 0,
        protein: 'MAF',
      );
      final CaptionGenerator words = CaptionGenerator(bare, record);
      expect(words.captionFor(bare.stateAt(0)), isNull);
      expect(
        words.captionFor(bare.stateAt(bare.beatStart(3.5))),
        'The large subunit joins at the start codon, with G at +4.',
      );
    });
  });

  group('the director', () {
    final GeneRecord record = records['insulin']!;
    final TranslationTimeline timeline = TranslationTimeline(record);
    final TranslationDirector director = TranslationDirector(
      timeline,
      captions: CaptionGenerator(timeline, record),
    );

    test('plays initiation, the first cycles and the stop codon slowly', () {
      expect(director.isSlow(0), isTrue);
      expect(
        director.isSlow(timeline.beatStart(timeline.beatOfCodon(3))),
        isTrue,
      );
      expect(
        director.isSlow(timeline.beatStart(timeline.firstTerminationBeat)),
        isTrue,
      );
      expect(director.isSlow(1), isTrue);
    });

    test('slows for the first residue out and the SRP window opening', () {
      expect(director.isSlow(timeline.firstExit!), isTrue);
      expect(director.isSlow(timeline.srpWindow!.$1), isTrue);
      // And for as long as methionine aminopeptidase is at work.
      final (double from, double to) = timeline.metClipWindow!;
      expect(director.isSlow(from), isTrue);
      expect(director.isSlow(to), isTrue);
    });

    test('hurries through the cycles in between, in seconds of its own', () {
      final double middle = timeline.beatStart(timeline.beatOfCodon(80));
      expect(director.isSlow(middle), isFalse);
      // Ten codons of a hurried stretch take far less than ten slow beats.
      final double from = timeline.beatStart(timeline.beatOfCodon(75));
      final double to = timeline.beatStart(timeline.beatOfCodon(85));
      expect(
        director.secondsAt(to) - director.secondsAt(from),
        lessThan(10 * TranslationDirector.slowBeat / 4),
      );
      // A slow beat takes its seconds whatever the protein's length.
      expect(
        director.secondsAt(timeline.beatStart(1)) - director.secondsAt(0),
        closeTo(TranslationDirector.slowBeat, 1e-9),
      );
    });

    test('draws the cutaway slowly, and the whole mRNA where it hurries', () {
      expect(director.detailAt(0), 1);
      expect(director.detailAt(1), 1);
      expect(director.detailAt(timeline.firstExit!), 1);
      expect(
        director.detailAt(timeline.beatStart(timeline.beatOfCodon(80))),
        0,
      );
      // It turns over half a beat at either end of a hurried stretch, never
      // at a stroke.
      final (double from, double to) = director.runs.first;
      expect(director.detailAt(from), 1);
      expect(director.detailAt(to), 1);
      double last = 1;
      for (int i = 0; i <= 200; i++) {
        final double t =
            from + (TranslationDirector.turn / timeline.beats) * i / 200;
        final double now = director.detailAt(t);
        expect(now, lessThanOrEqualTo(last));
        expect(last - now, lessThan(0.02));
        last = now;
      }
      expect(last, closeTo(0, 1e-6));
    });

    test('keeps each sentence as long as it takes to read', () {
      for (final NarrationSpan span in director.narration) {
        final String? sentence = span.sentence;
        if (sentence == null) {
          continue;
        }
        expect(
          director.secondsAt(span.to) - director.secondsAt(span.from),
          greaterThanOrEqualTo(
            TranslationDirector.readSeconds(sentence.length) - 1e-6,
          ),
          reason: sentence,
        );
      }
      // Step by step through the first cycle, then one sentence for the run.
      expect(
        director.sentenceAt(timeline.beatStart(timeline.beatOfCodon(2) + 0.4)),
        'The chain moves onto alanine, and is 2 residues long.',
      );
      expect(
        director.sentenceAt(timeline.beatStart(timeline.beatOfCodon(20))),
        'Codons 4 to 34 are read the same way, a residue for each: about 5.6 '
        'a second in a cell.',
      );
      // The first methionine's fate has a moment of its own, after the
      // first residue is out.
      expect(
        director.sentenceAt(timeline.metClipWindow!.$1),
        CaptionGenerator(timeline, record).methionine,
      );
    });

    test('names its landmarks in order, the decay codon among them', () {
      expect(
        director.landmarks.map(((double, String) mark) => mark.$2),
        <String>[
          'Exon junction',
          'Start codon',
          'First residue out',
          'Last decay codon',
          'Signal peptide out',
          'Exon junction',
          'Stop codon',
        ],
      );
      for (int i = 1; i < director.landmarks.length; i++) {
        expect(
          director.landmarks[i].$1,
          greaterThan(director.landmarks[i - 1].$1),
        );
      }
      final double decay = timeline.nmdThresholdT!;
      expect(decay, timeline.beatStart(timeline.beatOfCodon(44)));
      expect(director.landmarkAt(decay), 'Last decay codon');
      // Stepped onto, inside a hurried stretch, a landmark says its own
      // sentence; played through, the stretch's one sentence holds.
      expect(director.spanAt(decay).running, isTrue);
      expect(director.sentenceAt(decay), startsWith('Codons 41 to 57'));
      expect(
        director.sentenceAt(decay, paused: true),
        startsWith('A stop codon here, at codon 44'),
      );
      // The step buttons go from one to the next, and to either end.
      expect(director.nextLandmark(0), director.landmarks.first.$1);
      expect(director.nextLandmark(decay), timeline.srpWindow!.$1);
      expect(director.previousLandmark(decay), timeline.firstExit);
      expect(director.nextLandmark(director.landmarks.last.$1), 1);
      expect(director.previousLandmark(director.landmarks.first.$1), 0);
    });

    test('holds one still a sentence under reduced motion', () {
      final List<double> stills = director.stills;
      expect(stills.first, 0);
      expect(
        director.show.phases.map((PhaseMark mark) => mark.t),
        stills,
      );
      // Far fewer than the timeline's own four phases a codon.
      expect(stills.length, lessThan(timeline.phases.length ~/ 8));
      // Each still shows its sentence's motion played out: the first cycle's
      // decoding still has the tRNA on its codon.
      final double decoding = timeline.beatStart(timeline.beatOfCodon(2));
      expect(stills, contains(decoding));
      final TranslationState settled = timeline.stateAt(
        director.settledAt(decoding + 1e-6),
      );
      expect(settled.phase, TranslationPhase.decoding);
      expect(settled.a!.presence, closeTo(1, 1e-3));
      expect(director.settledAt(1), 1);
    });

    test('keeps a cell’s own time, 5.6 residues a second', () {
      expect(director.cellSeconds(timeline.stateAt(0)), 0);
      expect(director.cellTotal, closeTo(109 / 5.6, 1e-9));
      expect(director.cellSeconds(timeline.stateAt(1)), director.cellTotal);
      final TranslationState mid = timeline.stateAt(
        timeline.beatStart(timeline.beatOfCodon(57) + 0.9),
      );
      expect(director.cellSeconds(mid), closeTo(56 / 5.6, 1e-9));
      expect(
        director.cellSecondsAt(timeline.beatStart(timeline.beatOfCodon(57))),
        closeTo(55 / 5.6, 1e-9),
      );
    });
  });

  group('a long protein', () {
    final GeneRecord record = _gene('dmd');
    final TranslationTimeline timeline = TranslationTimeline(record);
    final TranslationDirector director = TranslationDirector(
      timeline,
      captions: CaptionGenerator(timeline, record),
    );
    final GeneRecord short = records['insulin']!;
    final TranslationTimeline shortTimeline = TranslationTimeline(short);
    final TranslationDirector shortDirector = TranslationDirector(
      shortTimeline,
      captions: CaptionGenerator(shortTimeline, short),
    );

    test('plays in about the time a short one does', () {
      expect(timeline.protein.length, greaterThan(3000));
      expect(director.seconds, lessThan(1.5 * shortDirector.seconds));
      expect(director.seconds, lessThan(180));
      // The controller's beat makes the whole play in those seconds.
      expect(
        director.beat.inMicroseconds * timeline.beats / 1e6,
        closeTo(director.seconds, 0.01),
      );
    });

    test('scans a long 5′ UTR from further off, and arrives close to', () {
      // Insulin's 59 bases are scanned in the cutaway throughout.
      final double scanEnd = shortTimeline.beatStart(
        TranslationTimeline.scanBeats,
      );
      for (int i = 0; i <= 100; i++) {
        expect(shortDirector.detailAt(scanEnd * i / 100), 1);
      }
      // Dystrophin's 244 are not: their middle is drawn from further off.
      final double middle = timeline.beatStart(1.5);
      expect(director.detailAt(middle), 0);
      expect(director.detailAt(0), 1);
      expect(
        director.detailAt(timeline.beatStart(TranslationTimeline.scanBeats)),
        1,
      );
    });
  });
}
