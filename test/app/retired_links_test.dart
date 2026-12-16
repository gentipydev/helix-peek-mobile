import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:helixpeek/app.dart';
import 'package:helixpeek/features/home/presentation/screens/home_screen.dart';
import 'package:helixpeek/features/replication/presentation/replication_screen.dart';

/// DNA Replication's links, its own and those saved while it was a lab flow,
/// open it in the app itself. It was removed on 2026-11-13, when these opened
/// home rather than "Page not found", and restored on 2026-12-16.
void main() {
  /// What Flutter's embedding sends when the app is opened by a link, and
  /// the frames the page it names takes to take the other's place.
  Future<void> follow(WidgetTester tester, String link) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/navigation',
      const JSONMethodCodec().encodeMethodCall(
        MethodCall('pushRouteInformation', <String, Object?>{
          'location': link,
          'state': null,
        }),
      ),
      (ByteData? _) {},
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  for (final String link in <String>[
    '/replication',
    '/lab/replication',
    '/lab/replication/insulin',
  ]) {
    testWidgets('$link opens DNA Replication', (WidgetTester tester) async {
      await tester.pumpWidget(const HelixPeekApp());
      // The app's router is one for every test here, wherever the last one
      // left it: each starts from home.
      await follow(tester, '/');
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(ReplicationScreen), findsNothing);

      await follow(tester, link);
      expect(find.byType(ReplicationScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
      expect(find.text('Page not found'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
