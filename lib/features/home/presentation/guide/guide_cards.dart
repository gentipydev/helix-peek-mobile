import 'package:flutter/foundation.dart';

/// One card of the guide: what it is about, in a few lines.
///
/// A line names a control as the app writes it, between square brackets: the
/// tab is `[Curated]`, the gene page's pill `[Zoom ›]`. The sheet sets those
/// in the bright ink, and `guide_words_test` holds each one to the file that
/// draws it, so a control renamed there fails here.
@immutable
final class GuideCard {
  const GuideCard({required this.title, required this.lines});

  final String title;
  final List<String> lines;

  static final RegExp _name = RegExp(r'\[([^\]]+)\]');

  /// [line] as its runs, in order: each with whether it is a control's name.
  static List<(String, bool)> runsOf(String line) {
    final List<(String, bool)> runs = <(String, bool)>[];
    int from = 0;
    for (final RegExpMatch match in _name.allMatches(line)) {
      if (match.start > from) {
        runs.add((line.substring(from, match.start), false));
      }
      runs.add((match[1]!, true));
      from = match.end;
    }
    if (from < line.length) {
      runs.add((line.substring(from), false));
    }
    return runs;
  }

  /// [line] as it is read, its brackets gone.
  static String plain(String line) =>
      runsOf(line).map(((String, bool) run) => run.$1).join();

  /// The controls [line] names, in order.
  static List<String> namesIn(String line) => <String>[
    for (final (String text, bool named) in runsOf(line))
      if (named) text,
  ];
}

/// The guide: picking a protein, walking it, its evidence, and the zoom.
///
/// Every gesture and name here is the code's own. Search's tabs are
/// `search_screen.dart`'s, its Build `suggestion_tile.dart`'s and a build's
/// Open `build_card.dart`'s; the pages' names are `StageBar.labelsFor`'s, the
/// swipe and the strip's DNA › and Zoom › `AnatomyScreen`'s; the ESM-2
/// switch and ClinVar › are `ConstraintToolbar`'s; the stops are
/// `ZoomScreen.nameOf`'s, and Walk › `ZoomCard`'s.
const List<GuideCard> guideCards = <GuideCard>[
  GuideCard(
    title: 'Pick a protein',
    lines: <String>[
      '[Protein Analyses] opens the list, on two tabs: swipe between them, '
          'or tap a name.',
      '[Curated]: checked by hand, every track baked in advance. Tap a '
          'protein to open its walk.',
      '[Build on demand]: every reviewed human protein. [Build] makes one '
          'that is not built yet; its card shows each step, then [Open].',
    ],
  ),
  GuideCard(
    title: 'Walk it, gene to fold',
    lines: <String>[
      '[Gene], [mRNA], [Protein], [Fold]: a page each, with [Proprotein] and '
          '[Chains] between where the record has them.',
      'Swipe left for the next page and right for the one before, or tap a '
          'page’s name.',
      'On [Gene], tap a region, then [DNA ›] for its bases.',
    ],
  ),
  GuideCard(
    title: 'Tap for the evidence',
    lines: <String>[
      'On [Protein], tap a residue for its [ESM-2] scores. The [ESM-2] '
          'switch colours every residue by constraint.',
      'On [mRNA], tap a base for its [AVI] scores: AlphaGenome variant '
          'impact.',
      'Either sheet lists the [ClinVar] records at its residue or base. With '
          '[ESM-2] on, [ClinVar ›] opens every record.',
    ],
  ),
  GuideCard(
    title: 'Zoom, body to DNA',
    lines: <String>[
      'On [Gene], with nothing picked, [Zoom ›] opens the dive: [Body], '
          '[Organ], [Tissue], [Cell], [Nucleus], [Chromosome], [Band], '
          '[Gene], [DNA].',
      'Step with the card’s ‹ and ›, pinch, or double-tap to go one stop '
          'deeper.',
      'At [DNA], [Walk ›] opens the walk.',
    ],
  ),
];
