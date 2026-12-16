import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:helixpeek/app.dart';
import 'package:helixpeek/features/home/presentation/screens/home_screen.dart';
import 'package:helixpeek/features/home/presentation/widgets/protein_analyses_cta.dart';
import 'package:helixpeek/features/replication/presentation/replication_screen.dart';

void main() {
  testWidgets('with no label, the row says what the walk’s entry always said', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ProteinAnalysesCta(onPressed: () {})),
      ),
    );
    expect(ProteinAnalysesCta.defaultLabel, 'Protein Analyses');
    expect(find.text('Protein Analyses'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
  });

  testWidgets('a label replaces the words and nothing else', (
    WidgetTester tester,
  ) async {
    int pressed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProteinAnalysesCta(
            label: 'Peptide Language Model',
            onPressed: () => pressed++,
          ),
        ),
      ),
    );
    expect(find.text('Peptide Language Model'), findsOneWidget);
    expect(find.text('Protein Analyses'), findsNothing);
    await tester.tap(find.text('Peptide Language Model'));
    expect(pressed, 1);
  });

  testWidgets('a long label wraps at a large text size, and never overflows', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                child: ProteinAnalysesCta(
                  label: 'Peptide Language Model',
                  onPressed: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Peptide Language Model'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
  });

  group('home', () {
    testWidgets(
      'offers the walk, then replication, then the peptide language model, '
      'and no other row',
      (WidgetTester tester) async {
        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await tester.pump();
        expect(find.byType(ProteinAnalysesCta), findsNWidgets(3));
        expect(
          tester.getCenter(find.text('Protein Analyses')).dy,
          lessThan(tester.getCenter(find.text('DNA Replication')).dy),
        );
        expect(
          tester.getCenter(find.text('DNA Replication')).dy,
          lessThan(tester.getCenter(find.text('Peptide Language Model')).dy),
        );
        expect(find.text('Lab'), findsNothing);
      },
    );

    testWidgets(
      'its DNA Replication row opens the tour over home, and Back comes back',
      (WidgetTester tester) async {
        Future<void> frames() async {
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pump(const Duration(milliseconds: 400));
        }

        await tester.pumpWidget(const HelixPeekApp());
        await tester.pump();
        await tester.tap(find.text('DNA Replication'));
        await frames();
        expect(find.byType(ReplicationScreen), findsOneWidget);

        // Pushed over home, not put in its place.
        await tester.pageBack();
        await frames();
        expect(find.byType(ReplicationScreen), findsNothing);
        expect(find.byType(HomeScreen), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });
}
