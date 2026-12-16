import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:helixpeek/features/home/presentation/guide/guide_cards.dart';
import 'package:helixpeek/features/home/presentation/widgets/protein_analyses_cta.dart';
import 'package:helixpeek/features/zoom/domain/zoom_depth.dart';
import 'package:helixpeek/features/zoom/presentation/zoom_screen.dart';
import 'package:helixpeek/shared/anatomy/anatomy_stages.dart';
import 'package:helixpeek/shared/anatomy/stage_bar.dart';

import '../gene_lookup/anatomy/anatomy_fixture.dart';

/// The guide says what the app does, in the app's own words: every control
/// it names is written so where it is drawn, and its colours are the
/// theme's. A control renamed in its own file fails here, not on a phone.

/// Where each control the guide names is written, as a string of the file
/// that draws it. The zoom's stops are read from `ZoomScreen.nameOf`, and
/// home's own row from `ProteinAnalysesCta.defaultLabel`.
const Map<String, String> _drawnIn = <String, String>{
  'Curated': 'lib/features/search/presentation/screens/search_screen.dart',
  'Build on demand':
      'lib/features/search/presentation/screens/search_screen.dart',
  'Build': 'lib/features/search/presentation/widgets/suggestion_tile.dart',
  'Open': 'lib/features/search/presentation/widgets/build_card.dart',
  'Gene': 'lib/shared/anatomy/stage_bar.dart',
  'mRNA': 'lib/shared/anatomy/stage_bar.dart',
  'Protein': 'lib/shared/anatomy/stage_bar.dart',
  'Proprotein': 'lib/shared/anatomy/stage_bar.dart',
  'Chains': 'lib/shared/anatomy/stage_bar.dart',
  'Fold': 'lib/shared/anatomy/stage_bar.dart',
  'DNA ›': 'lib/features/gene_lookup/presentation/anatomy/anatomy_screen.dart',
  'Zoom ›': 'lib/features/gene_lookup/presentation/anatomy/anatomy_screen.dart',
  'ESM-2': 'lib/features/gene_lookup/presentation/constraint/constraint_toolbar.dart',
  'ClinVar ›': 'lib/features/gene_lookup/presentation/constraint/constraint_toolbar.dart',
  'AVI': 'lib/shared/clinvar/sources_note.dart',
  'ClinVar': 'lib/shared/clinvar/sources_note.dart',
  'Walk ›': 'lib/features/zoom/presentation/zoom_card.dart',
};

/// A file as its strings are drawn: an escaped › written out.
String _source(String path) =>
    File(path).readAsStringSync().replaceAll(r'\u203a', '›');

void main() {
  final Set<String> named = <String>{
    for (final GuideCard card in guideCards)
      for (final String line in card.lines) ...GuideCard.namesIn(line),
  };
  final List<String> stops = <String>[
    for (final ZoomStop stop in ZoomStop.values) ZoomScreen.nameOf(stop),
  ];

  test('a line is cut into its words and the controls it names', () {
    const String line = 'On [Gene], tap a region, then [DNA ›] for its bases.';
    expect(GuideCard.runsOf(line), <(String, bool)>[
      ('On ', false),
      ('Gene', true),
      (', tap a region, then ', false),
      ('DNA ›', true),
      (' for its bases.', false),
    ]);
    expect(
      GuideCard.plain(line),
      'On Gene, tap a region, then DNA › for its bases.',
    );
    expect(GuideCard.namesIn(line), <String>['Gene', 'DNA ›']);
    expect(GuideCard.runsOf('[Fold]'), <(String, bool)>[('Fold', true)]);
    expect(GuideCard.runsOf('No control.'), <(String, bool)>[
      ('No control.', false),
    ]);
  });

  test('every control the guide names is written so where it is drawn', () {
    expect(named, isNotEmpty);
    for (final String name in named) {
      if (name == ProteinAnalysesCta.defaultLabel) {
        continue;
      }
      final String? path = _drawnIn[name];
      if (path == null) {
        expect(
          stops,
          contains(name),
          reason:
              'The guide names "$name", and this test knows no file that '
              'draws it. Name the file in _drawnIn.',
        );
        continue;
      }
      expect(
        _source(path),
        contains("'$name'"),
        reason: 'The guide names "$name"; $path no longer writes it so.',
      );
    }
  });

  test('nothing is listed here that the guide no longer names', () {
    expect(_drawnIn.keys.toSet().difference(named), isEmpty);
  });

  test('the first card names home’s own row', () {
    expect(
      GuideCard.namesIn(guideCards.first.lines.first).first,
      ProteinAnalysesCta.defaultLabel,
    );
  });

  test('the walk’s card names the pages a walk has, in its order', () {
    final List<String> pages = GuideCard.namesIn(guideCards[1].lines.first);
    // Insulin's own walk: every page of it is one the card names, the fold
    // last.
    final List<String> insulins = StageBar.labelsFor(
      AnatomyModel.derive(insulin()),
    );
    expect(insulins, isNotEmpty);
    for (final String page in insulins) {
      expect(pages, contains(page), reason: page);
    }
    expect(insulins.first, 'Gene');
    expect(insulins.last, 'Fold');
    expect(pages.first, insulins.first);
  });

  test('the zoom’s card lists every stop, in the dive’s order', () {
    final String dive = guideCards.last.lines.first;
    final List<String> names = GuideCard.namesIn(dive);
    // After the page it is opened from and the pill that opens it.
    expect(names.take(2), <String>['Gene', 'Zoom ›']);
    expect(names.skip(2), stops);
    // And it ends where the last card says the walk is offered.
    expect(GuideCard.namesIn(guideCards.last.lines.last), <String>[
      stops.last,
      'Walk ›',
    ]);
  });

  test('every card has a title and lines, and no line an unclosed name', () {
    for (final GuideCard card in guideCards) {
      expect(card.title.trim(), isNotEmpty);
      expect(card.lines, isNotEmpty, reason: card.title);
      for (final String line in card.lines) {
        final String plain = GuideCard.plain(line);
        expect(plain, isNot(contains('[')), reason: line);
        expect(plain, isNot(contains(']')), reason: line);
      }
    }
  });

  test('no colour in the guide is written out as a number, or by name', () {
    final RegExp hex = RegExp(r'Color\(\s*0x');
    final RegExp literal = RegExp(r'Color\.from(ARGB|RGBO)\(');
    final RegExp packed = RegExp(r'0x[0-9A-Fa-f]{6,}');
    // Material's own palette is no token of this theme either.
    final RegExp palette = RegExp(r'\bColors\.');
    final List<File> files = <File>[
      ...Directory('lib/features/home/presentation/guide')
          .listSync(recursive: true)
          .whereType<File>()
          .where((File file) => file.path.endsWith('.dart')),
      File('lib/features/home/presentation/widgets/how_to_use.dart'),
      File('lib/features/home/data/guide_seen.dart'),
    ];
    expect(files.length, greaterThanOrEqualTo(4));
    final List<String> found = <String>[];
    for (final File file in files) {
      final List<String> lines = file.readAsLinesSync();
      for (int i = 0; i < lines.length; i++) {
        final String line = lines[i];
        if (hex.hasMatch(line) ||
            literal.hasMatch(line) ||
            packed.hasMatch(line) ||
            palette.hasMatch(line)) {
          found.add('${file.path}:${i + 1}: ${line.trim()}');
        }
      }
    }
    expect(found, isEmpty, reason: found.join('\n'));
  });
}
