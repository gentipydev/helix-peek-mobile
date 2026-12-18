import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:helixpeek/core/theme/app_theme.dart';
import 'package:helixpeek/features/replication/domain/replication_tour.dart';
import 'package:helixpeek/features/replication/presentation/replication_screen.dart';
import 'package:helixpeek/shared/motion/timeline_controller.dart';
import 'package:helixpeek/shared/motion/transport_bar.dart';

import 'features/gene_lookup/anatomy/anatomy_fixture.dart';

// REPLICATION_DESIGN_SHOTS=/tmp/replication flutter test test/replication_design_render_check.dart
void main() {
  setUpAll(() async {
    await loadAppFonts();
    final String sdkFonts =
        '${File(Platform.resolvedExecutable).parent.parent.parent.path}/material_fonts';
    for (final (String family, String filename) in <(String, String)>[
      ('Roboto', 'Roboto-Regular.ttf'),
      ('MaterialIcons', 'MaterialIcons-Regular.otf'),
    ]) {
      final File file = File('$sdkFonts/$filename');
      if (!file.existsSync()) continue;
      await (FontLoader(family)..addFont(
            Future<ByteData>.value(
              ByteData.sublistView(file.readAsBytesSync()),
            ),
          ))
          .load();
    }
  });
  final String directory =
      Platform.environment['REPLICATION_DESIGN_SHOTS'] ?? '';
  for (final double width in <double>[390, 320]) {
    for (final ReplicationTour tour in ReplicationTour.values) {
      testWidgets('${tour.name} at ${width.toInt()}px', (
        WidgetTester tester,
      ) async {
        await tester.binding.setSurfaceSize(Size(width, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        const Key key = ValueKey<String>('replication-design-capture');
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              theme: AppTheme.analysis,
              debugShowCheckedModeBanner: false,
              home: ReplicationScreen(tour: tour),
            ),
          ),
        );
        final TimelineController c =
            tester.widget<TransportBar>(find.byType(TransportBar)).controller
              ..pause();
        // Every stop three seconds in, and the moments a review asks for.
        for (final MapEntry<String, double> moment in <String, double>{
          for (final TourStop stop in tour.stops)
            stop.key:
                stop.second +
                (stop.view == ReplicationChapter.overview ? 0 : 3),
          if (tour == ReplicationTour.full) ...<String, double>{
            'loading': 99.4,
            'handoff': 102,
            'joined': 197,
            'pairing': 109,
            // The two forks' overview, as the bubble opens.
            'forks-1': 31.5,
            'forks-2': 34,
            'forks-2b': 35.1,
            'forks-3': 36.5,
            'forks-4': 39,
            'forks-5': 42,
          } else ...<String, double>{
            'opening-held': 4,
            'pairing': 28.5,
            'leading-late': 36.5,
            'lagging-late': 46,
            'joined-late': 55,
            'result-held': 64,
          },
          'ending': tour.seconds.toDouble(),
        }.entries) {
          c.seek(moment.value / tour.seconds);
          await tester.pump();
          expect(tester.takeException(), isNull, reason: moment.key);
          if (directory.isNotEmpty) {
            await tester.runAsync(() async {
              Directory(directory).createSync(recursive: true);
              final RenderRepaintBoundary boundary = tester.renderObject(
                find.byKey(key),
              );
              final ui.Image image = await boundary.toImage(pixelRatio: 2);
              final ByteData data = (await image.toByteData(
                format: ui.ImageByteFormat.png,
              ))!;
              image.dispose();
              File('$directory/${width.toInt()}-${tour.name}-${moment.key}.png')
                  .writeAsBytesSync(data.buffer.asUint8List());
            });
          }
        }
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
