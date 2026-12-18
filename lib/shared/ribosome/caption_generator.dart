import '../../core/biology/amino_acids.dart';
import '../../core/biology/gene_record.dart';
import '../../core/biology/nmd.dart';
import '../format.dart';
import 'translation_pick.dart';
import 'translation_timeline.dart';

/// One sentence for each moment of a translation, built from the record.
///
/// Every sentence is made of the record's own numbers and letters: the 5′
/// UTR's length, the start codon's context at −3 and +4, where the signal
/// peptide ends, where the exons meet, where each mature chain begins and
/// ends, and the stop codon. Nothing here names a gene or a protein, and
/// nothing branches on one. Where a sentence cannot be built from the record
/// (a 5′ UTR too short to have a −3), [captionFor] returns null and nothing is
/// drawn.
///
/// [captionFor] is the sentence of one moment. Which sentence is on screen,
/// and for how long, is the director's: it holds one through a stretch played
/// too fast to say a sentence a step ([running]), and gives the first
/// methionine's fate a moment of its own ([methionine]). [nameOf] names what
/// a reader tapped.
final class CaptionGenerator {
  CaptionGenerator(this.timeline, GeneRecord record)
    : _chains = <(int, int)>[
        for (final (int, int)? range in TranslationTimeline.matureRanges(
          record,
          timeline.protein.length,
        ))
          ?range,
      ];

  final TranslationTimeline timeline;

  /// The mature chains, as residue ranges (1-based, inclusive), in order.
  final List<(int, int)> _chains;

  /// The sentence for [state], or null where none can be built.
  String? captionFor(TranslationState state) => switch (state.phase) {
    TranslationPhase.scanning => _scanning(),
    TranslationPhase.joining => _joining(),
    TranslationPhase.releaseFactor => _stopCodon(),
    TranslationPhase.release =>
      'The chain, ${grouped(timeline.protein.length)} residues, is cut '
          'free of the last tRNA and leaves the tunnel.',
    TranslationPhase.dissociation =>
      'The two subunits part and let go of the mRNA.',
    _ => eventAt(state.codon) ?? _cycle(state),
  };

  /// What the first methionine comes to, said once its residue is out of the
  /// tunnel: clipped where residue 2 is small, kept otherwise. Null for a
  /// chain of one residue.
  String? get methionine {
    if (timeline.protein.length < 2) {
      return null;
    }
    final String second = AminoAcids.nameOf(timeline.protein[1]).toLowerCase();
    return timeline.initiatorMetClipped
        ? 'Residue 2 is $second, small enough for methionine aminopeptidase '
              'to clip the first methionine off.'
        : 'Residue 2 is $second, so the first methionine stays.';
  }

  /// One sentence for codons [from] to [to], read at [perSecond] residues a
  /// second in a cell: what is said through a stretch played too fast to say
  /// a sentence for each step.
  String running(int from, int to, double perSecond) {
    int junctions = 0;
    for (final ({int junction, double t}) passed in timeline.ejcKnockoff) {
      final int codon = (passed.junction - timeline.cdsStart) ~/ 3 + 1;
      if (passed.junction >= timeline.cdsStart &&
          codon >= from &&
          codon <= to) {
        junctions++;
      }
    }
    final String passing = junctions == 0
        ? ''
        : ' The ribosome passes ${spelled(junctions)} exon '
              '${junctions == 1 ? 'junction' : 'junctions'} and knocks off '
              '${junctions == 1 ? 'its complex' : 'the complex at each'}.';
    return 'Codons ${grouped(from)} to ${grouped(to)} are read the same way, '
        'a residue for each: about ${perSecond.toStringAsFixed(1)} a second '
        'in a cell.$passing';
  }

  String? _scanning() {
    final int utr = timeline.cdsStart;
    if (utr == 0) {
      return null;
    }
    return 'The small subunit scans the 5′ UTR, ${grouped(utr)} '
        '${utr == 1 ? 'base' : 'bases'}, from the cap to the start codon.';
  }

  String _joining() {
    final int start = timeline.cdsStart;
    final String? minus3 = start >= 3 ? timeline.rna[start - 3] : null;
    final String plus4 = timeline.rna[start + 3];
    return minus3 == null
        ? 'The large subunit joins at the start codon, with $plus4 at +4.'
        : 'The large subunit joins at the start codon. Around it, the Kozak '
              'context reads $minus3 at −3 and $plus4 at +4.';
  }

  String _stopCodon() {
    final int stop = timeline.stopCodonStart;
    final String codon = timeline.rna.substring(stop, stop + 3);
    return 'The stop codon $codon reaches the A site. No tRNA reads it; a '
        'release factor does.';
  }

  /// What happens in [codon]'s beat that happens only once, or null for a
  /// codon read like any other.
  String? eventAt(int codon) {
    if (codon < 2 || codon > timeline.protein.length) {
      return null;
    }
    final double from = timeline.beatStart(timeline.beatOfCodon(codon));
    final double to = timeline.beatStart(timeline.beatOfCodon(codon) + 1);
    bool within(double? t) => t != null && t >= from && t < to;

    final (double, double)? srp = timeline.srpWindow;
    if (srp != null && within(srp.$1)) {
      return 'All ${grouped(timeline.signalPeptideLength)} residues of the '
          'signal peptide are out of the tunnel: signal recognition particle '
          'can bind them now.';
    }
    if (within(timeline.firstExit)) {
      return 'The first residue leaves the tunnel, which now holds '
          '${TranslationTimeline.tunnelCapacity} residues.';
    }
    for (int i = 0; i < timeline.ejcKnockoff.length; i++) {
      final ({int junction, double t}) passed = timeline.ejcKnockoff[i];
      if (within(passed.t)) {
        final int exon = timeline.junctions.indexOf(passed.junction) + 1;
        return 'The ribosome passes the junction of exons ${spelled(exon)} '
            'and ${spelled(exon + 1)}, at base ${grouped(passed.junction)} of '
            'the mRNA, and knocks off its exon junction complex.';
      }
    }
    if (timeline.nmdThresholdCodon == codon) {
      return 'A stop codon here, at codon ${grouped(codon)}, or before it '
          'would sit more than $nmdThresholdBp bases upstream of the last '
          'exon junction: nonsense-mediated decay would destroy the mRNA.';
    }
    if (timeline.signalPeptideLength > 0 &&
        codon == timeline.signalPeptideLength) {
      return 'Residue ${grouped(codon)} ends the signal peptide.';
    }
    for (int i = 0; i < _chains.length; i++) {
      final (int first, int last) = _chains[i];
      final String which = _chains.length == 1
          ? 'the mature chain'
          : 'mature chain ${spelled(i + 1)} of ${spelled(_chains.length)}';
      if (codon == first) {
        return 'Residue ${grouped(codon)} begins $which.';
      }
      if (codon == last) {
        return 'Residue ${grouped(codon)} ends $which.';
      }
    }
    return null;
  }

  /// What every cycle does, said for this one.
  String? _cycle(TranslationState state) {
    final int codon = state.codon;
    if (codon < 2 || codon > timeline.protein.length) {
      return null;
    }
    final int start = timeline.cdsStart + 3 * (codon - 1);
    final String triplet = timeline.rna.substring(start, start + 3);
    final String residue = AminoAcids.nameOf(timeline.protein[codon - 1])
        .toLowerCase();
    return switch (state.phase) {
      TranslationPhase.decoding =>
        'Codon ${grouped(codon)} reads $triplet, and the tRNA that pairs with '
            'it brings $residue.',
      TranslationPhase.peptideBond =>
        'The chain moves onto $residue, and is ${grouped(codon)} residues '
            'long.',
      TranslationPhase.translocation =>
        'The ribosome moves one codon along the mRNA.',
      TranslationPhase.trnaExit => 'The emptied tRNA leaves from the E site.',
      _ => null,
    };
  }

  /// What a reader tapped, named from the record: a residue as the walk
  /// cites one, with the region it is in; a codon with its letters and what
  /// it codes for; a tRNA with its anticodon and what it carries in [state];
  /// a base outside the coding sequence with its place in its untranslated
  /// end.
  String nameOf(TranslationPick pick, TranslationState state) {
    final int length = timeline.protein.length;
    String cited(int codon) =>
        '${AminoAcids.abbreviationOf(timeline.protein[codon - 1])}$codon';
    String triplet(int codon) {
      final int start = timeline.cdsStart + 3 * (codon - 1);
      return timeline.rna.substring(start, start + 3);
    }

    switch (pick) {
      case ResiduePick(:final int residue):
        final String code = timeline.protein[residue];
        final String? region = timeline.regionOf(residue)?.name;
        return '${cited(residue + 1)} · '
            '${AminoAcids.nameOf(code).toLowerCase()}'
            '${region == null ? '' : ' · $region'}';
      case CodonPick(:final int codon):
        if (codon > length) {
          return 'Stop codon · ${triplet(codon)} · read by a release factor';
        }
        return 'Codon ${grouped(codon)} · ${triplet(codon)} · '
            '${codon == 1 ? 'start codon, ' : ''}${cited(codon)}';
      case TrnaPick(:final int codon):
        final String anticodon = triplet(codon)
            .split('')
            .map(TranslationTimeline.anticodonBase)
            .join();
        final String load = codon > state.residues
            ? 'brings ${cited(codon)}'
            : codon == state.residues &&
                  (state.p?.codon == codon && state.p!.charged ||
                      state.a?.codon == codon && state.a!.charged)
            ? 'holds the chain, ${grouped(state.residues)} '
                  '${state.residues == 1 ? 'residue' : 'residues'}'
            : 'empty, its ${cited(codon)} given to the chain';
        return 'tRNA · anticodon 3′-$anticodon-5′ on codon '
            '${grouped(codon)}, ${triplet(codon)} · $load';
      case BasePick(:final int base):
        final String letter = timeline.rna[base];
        if (base < timeline.cdsStart) {
          return '5′ UTR · base ${grouped(base + 1)} of '
              '${grouped(timeline.cdsStart)} · $letter';
        }
        final int after = timeline.stopCodonStart + 3;
        return '3′ UTR · base ${grouped(base - after + 1)} of '
            '${grouped(timeline.mrna.length - after)} · $letter';
    }
  }
}
