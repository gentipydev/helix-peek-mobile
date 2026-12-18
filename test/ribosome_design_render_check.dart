import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:helixpeek/core/biology/gene_record.dart';
import 'package:helixpeek/core/catalog/protein_target.dart';
import 'package:helixpeek/core/theme/app_theme.dart';
import 'package:helixpeek/features/gene_lookup/data/models/gene_record_dto.dart';
import 'package:helixpeek/features/gene_lookup/presentation/anatomy/anatomy_screen.dart';
import 'package:helixpeek/shared/ribosome/director.dart';
import 'package:helixpeek/shared/ribosome/translation_painter.dart';
import 'package:helixpeek/shared/ribosome/translation_player.dart';
import 'package:helixpeek/shared/ribosome/translation_timeline.dart';

import 'features/gene_lookup/anatomy/anatomy_fixture.dart';
import 'support/test_catalog.dart';

// RIBOSOME_DESIGN_SHOTS=/tmp/ribosome flutter test test/ribosome_design_render_check.dart
//
// The real walk with its header, the ribosome's canvas, caption and controls,
// at both widths, for a short secreted protein and the catalog's longest:
// scanning, decoding, the fast middle, the signal peptide leaving the tunnel
// (the first residue, where the record has no signal peptide), the stop codon
// and the chain's flight into the protein page; then the picture turning, the
// signal recognition particle bound, the first methionine clipped and a tRNA
// tapped. Without the variable it still walks every moment and fails on
// anything thrown.
void main() {
  setUpAll(() async {
    await loadAppFonts();
    // Widget tests do not install the SDK's fallback and icon fonts. Load
    // them for faithful review captures without changing the app theme.
    final String sdkFonts =
        '${File(Platform.resolvedExecutable).parent.parent.parent.path}/material_fonts';
    for (final (String family, String filename) in <(String, String)>[
      ('Roboto', 'Roboto-Regular.ttf'),
      ('MaterialIcons', 'MaterialIcons-Regular.otf'),
    ]) {
      final File file = File('$sdkFonts/$filename');
      if (file.existsSync()) {
        final FontLoader loader = FontLoader(family)
          ..addFont(
            Future<ByteData>.value(
              ByteData.sublistView(file.readAsBytesSync()),
            ),
          );
        await loader.load();
      }
    }
  });
  final String directory = Platform.environment['RIBOSOME_DESIGN_SHOTS'] ?? '';

  GeneRecord recordOf(ProteinTarget target) => GeneRecordDto.fromJson(
    jsonDecode(File(target.mockAsset).readAsStringSync())
        as Map<String, dynamic>,
  ).toEntity();

  for (final ProteinTarget target in <ProteinTarget>[
    TestCatalog.insulin,
    TestCatalog.dystrophin,
  ]) {
    for (final double width in <double>[390, 320]) {
      testWidgets('${target.slug}\'s ribosome in the walk at '
          '${width.toInt()}px', (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(Size(width, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        const Key captureKey = ValueKey<String>('ribosome-design-capture');
        await tester.pumpWidget(
          RepaintBoundary(
            key: captureKey,
            child: MaterialApp(
              theme: AppTheme.analysis,
              debugShowCheckedModeBanner: false,
              home: AnatomyScreen(target: target, record: recordOf(target)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final Rect screen = tester.getRect(find.byType(AnatomyScreen));
        await tester.dragFrom(
          Offset(screen.center.dx, screen.bottom - 40),
          const Offset(-160, 0),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey<String>('open-ribosome')));
        await tester.pump();
        final TranslationPlayer player = tester.widget(
          find.byType(TranslationPlayer),
        );
        player.controller.pause();
        final TranslationTimeline timeline = player.translation;

        Future<void> capture(String name) async {
          expect(tester.takeException(), isNull, reason: name);
          if (directory.isEmpty) {
            return;
          }
          await tester.runAsync(() async {
            Directory(directory).createSync(recursive: true);
            final RenderRepaintBoundary boundary = tester.renderObject(
              find.byKey(captureKey),
            );
            final ui.Image image = await boundary.toImage(pixelRatio: 2);
            final ByteData data = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            image.dispose();
            File(
              '$directory/${target.slug}-${width.toInt()}-$name.png',
            ).writeAsBytesSync(data.buffer.asUint8List());
          });
        }

        // The middle of the longest stretch the director hurries through.
        double fastMiddle = 0.5;
        double longest = 0;
        for (final (double from, double to) in player.director.runs) {
          if (to - from > longest) {
            longest = to - from;
            fastMiddle = (from + to) / 2;
          }
        }
        final double beat = 1 / timeline.beats;
        final Map<String, double> moments = <String, double>{
          '1-scanning': timeline.beatStart(1.5),
          '2-decoding': timeline.beatStart(timeline.beatOfCodon(3) + 0.3),
          '3-fast-middle': fastMiddle,
          '4-signal-peptide-out':
              (timeline.srpWindow?.$1 ?? timeline.firstExit ?? 0.5) +
              0.9 * beat,
          '5-stop-codon': timeline.beatStart(
            timeline.firstTerminationBeat + 0.99,
          ),
        };
        // And what the six do not show: the picture turning into the whole
        // mRNA, signal recognition particle on its peptide, and methionine
        // aminopeptidase at the first residue, where the record has them.
        final TranslationDirector director = player.director;
        moments['7-turning'] =
            director.runs.last.$1 +
            0.5 * TranslationDirector.turn / timeline.beats;
        if (timeline.srpArrival case (_, final double bound)) {
          moments['8-srp-bound'] = bound + 0.3 * beat;
        }
        if (timeline.metClipWindow case (final double from, final double to)) {
          moments['9-methionine-clipped'] = from + (to - from) * 0.5;
        }
        for (final MapEntry<String, double> moment in moments.entries) {
          player.controller.seek(moment.value);
          await tester.pump();
          // Whatever eases in once the player stands still has come in.
          await tester.pump(const Duration(milliseconds: 600));
          await capture(moment.key);
        }

        // A residue tapped: paused, marked and named where the sentence was.
        player.controller.seek(
          timeline.beatStart(timeline.beatOfCodon(3) + 0.3),
        );
        await tester.pump();
        final Finder canvas = find.byKey(player.canvasKey);
        final TranslationPainter painter =
            tester.widget<CustomPaint>(canvas).painter! as TranslationPainter;
        await tester.tapAt(
          tester.getTopLeft(canvas) +
              painter
                  .marksAt(tester.getSize(canvas), player.controller.t)
                  .firstWhere((TranslationMark m) => m.id == 'trna 3')
                  .at,
        );
        await tester.pump();
        expect(
          find.byKey(const ValueKey<String>('ribosome-name')),
          findsOneWidget,
        );
        await capture('10-named');

        // The stop codon read: the chain, a third of the way into its cells.
        player.controller.seek(1);
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 800));
        await capture('6-flight');
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
