import 'package:flutter/foundation.dart';

/// What a reader's tap on the translation landed on, to be named.
@immutable
sealed class TranslationPick {
  const TranslationPick();
}

/// A residue of the chain, counted from 0 at the N terminus.
final class ResiduePick extends TranslationPick {
  const ResiduePick(this.residue);

  final int residue;

  @override
  bool operator ==(Object other) =>
      other is ResiduePick && other.residue == residue;

  @override
  int get hashCode => Object.hash(ResiduePick, residue);

  @override
  String toString() => 'ResiduePick($residue)';
}

/// A tRNA, by the codon it reads, counted from 1 at the start codon.
final class TrnaPick extends TranslationPick {
  const TrnaPick(this.codon);

  final int codon;

  @override
  bool operator ==(Object other) => other is TrnaPick && other.codon == codon;

  @override
  int get hashCode => Object.hash(TrnaPick, codon);

  @override
  String toString() => 'TrnaPick($codon)';
}

/// A codon of the coding sequence, counted from 1 at the start codon; the
/// stop codon is one past the last residue's.
final class CodonPick extends TranslationPick {
  const CodonPick(this.codon);

  final int codon;

  @override
  bool operator ==(Object other) =>
      other is CodonPick && other.codon == codon;

  @override
  int get hashCode => Object.hash(CodonPick, codon);

  @override
  String toString() => 'CodonPick($codon)';
}

/// A base of the mRNA outside the coding sequence, by its index in the mRNA.
final class BasePick extends TranslationPick {
  const BasePick(this.base);

  final int base;

  @override
  bool operator ==(Object other) => other is BasePick && other.base == base;

  @override
  int get hashCode => Object.hash(BasePick, base);

  @override
  String toString() => 'BasePick($base)';
}
