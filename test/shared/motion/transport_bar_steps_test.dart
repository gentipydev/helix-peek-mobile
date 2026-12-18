import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:helixpeek/shared/motion/animation_timeline.dart';
import 'package:helixpeek/shared/motion/timeline_controller.dart';
import 'package:helixpeek/shared/motion/transport_bar.dart';

final class _Four extends AnimationTimeline<double> {
  const _Four();

  @override
  int get beats => 4;

  @override
  List<PhaseMark> get phases => const <PhaseMark>[
    PhaseMark(name: 'One', t: 0, captionKey: 'one'),
    PhaseMark(name: 'Two', t: 0.25, captionKey: 'two'),
    PhaseMark(name: 'Three', t: 0.5, captionKey: 'three'),
    PhaseMark(name: 'Four', t: 0.75, captionKey: 'four'),
  ];

  @override
  double stateAt(double t) => t;
}

void main() {
  late TimelineController controller;

  setUp(() {
    controller = TimelineController(
      vsync: const TestVSync(),
      timeline: const _Four(),
      beat: const Duration(milliseconds: 100),
    );
  });
  tearDown(() => controller.dispose());

  Future<void> host(WidgetTester tester, TransportBar bar) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: bar)));
    await tester.pump();
  }

  testWidgets('by default the step buttons step a phase', (
    WidgetTester tester,
  ) async {
    await host(tester, TransportBar(controller: controller));
    expect(
      tester.widget<TransportBar>(find.byType(TransportBar)).onStepBack,
      isNull,
    );
    expect(
      tester.widget<TransportBar>(find.byType(TransportBar)).onStepForward,
      isNull,
    );
    await tester.tap(find.byTooltip('Step forward'));
    await tester.pump();
    expect(controller.t, 0.25);
    await tester.tap(find.byTooltip('Step forward'));
    await tester.pump();
    expect(controller.t, 0.5);
    await tester.tap(find.byTooltip('Step back'));
    await tester.pump();
    expect(controller.t, 0.25);
    expect(controller.isPlaying, isFalse);
  });

  testWidgets('a page whose steps are not its phases takes them itself', (
    WidgetTester tester,
  ) async {
    int back = 0;
    int forward = 0;
    await host(
      tester,
      TransportBar(
        controller: controller,
        onStepBack: () => back++,
        onStepForward: () => forward++,
      ),
    );
    await tester.tap(find.byTooltip('Step forward'));
    await tester.tap(find.byTooltip('Step forward'));
    await tester.tap(find.byTooltip('Step back'));
    await tester.pump();
    expect(forward, 2);
    expect(back, 1);
    // The bar steps nothing of its own then.
    expect(controller.t, 0);
  });
}
