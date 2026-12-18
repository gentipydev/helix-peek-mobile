import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/anatomy/sequence_scrubber.dart';
import '../../../shared/motion/timeline_controller.dart';
import '../../../shared/motion/transport_bar.dart';
import '../domain/replication_tour.dart';
import 'replication_inks.dart';
import 'replication_molecules.dart';
import 'replication_proteins.dart';
import 'replication_scene.dart';

/// A local, immediately playable view of genome replication. No catalog, gene
/// record or network request is needed to enter the animation.
///
/// It opens on the essentials tour, about a minute; the full one is a tap
/// away, on the same model at the same moment.
class ReplicationScreen extends StatefulWidget {
  const ReplicationScreen({
    this.tour = ReplicationTour.essentials,
    super.key,
  });

  /// The tour it opens on.
  final ReplicationTour tour;

  static const Duration beat = Duration(seconds: 1);

  @override
  State<ReplicationScreen> createState() => _ReplicationScreenState();
}

class _ReplicationScreenState extends State<ReplicationScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late ReplicationTour _tour = widget.tour;
  late TimelineController _controller = _controllerFor(_tour)
    ..addListener(_moved);
  ReplicationTimeline get _timeline => ReplicationTimeline(_tour);

  // Switching between the whole fork and the guided close-ups glides rather
  // than cuts; with reduced motion it cuts.
  late final AnimationController _follow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
    value: 1,
  );
  final ReplicationMolecules _molecules = ReplicationMolecules();
  bool _labels = true;
  bool _followCamera = true;
  bool _resumeOnForeground = false;

  // What changes a few times a tour, not every frame: only what reads one
  // of these is rebuilt when it does.
  late final ValueNotifier<ReplicationMoment> _said =
      ValueNotifier<ReplicationMoment>(_timeline.stateAt(0));
  final ValueNotifier<bool> _ended = ValueNotifier<bool>(false);

  /// The protein tapped, where on the canvas, and at which moment.
  ({ProteinHit hit, bool low, double t})? _picked;
  bool _resumeAfterPick = false;

  TimelineController _controllerFor(ReplicationTour tour) => TimelineController(
    vsync: this,
    timeline: ReplicationTimeline(tour),
    beat: ReplicationScreen.beat,
  );

  /// The clock moved, or stopped or started.
  void _moved() {
    final TimelineController c = _controller;
    final ReplicationMoment now = _timeline.stateAt(c.t);
    final ReplicationMoment said = _said.value;
    if (said.tour != now.tour ||
        said.stopIndex != now.stopIndex ||
        said.caption != now.caption) {
      _said.value = now;
    }
    _ended.value = c.atEnd;
    // A protein's card belongs to the frame it was tapped on.
    final ({ProteinHit hit, bool low, double t})? picked = _picked;
    if (picked != null && (c.isPlaying || c.t != picked.t)) {
      _resumeAfterPick = false;
      setState(() => _picked = null);
    }
  }

  void _toggleFollow() {
    setState(() => _followCamera = !_followCamera);
    final double target = _followCamera ? 1 : 0;
    if (MediaQuery.disableAnimationsOf(context)) {
      _follow.value = target;
    } else {
      _follow.animateTo(target, curve: Curves.linear);
    }
  }

  /// Changes to [tour] at the moment of the model on screen, or at the
  /// start of what [tour] shows next where it leaves that moment out. From
  /// a tour's end, or to [restart], the other is played from its start.
  void _show(ReplicationTour tour, {bool restart = false}) {
    if (tour == _tour && !restart) return;
    final TimelineController old = _controller;
    final bool fromStart = restart || old.atEnd;
    final bool play =
        !old.reducedMotion && (old.isPlaying || fromStart);
    final double second = fromStart
        ? 0
        : tour.secondAt(_timeline.stateAt(old.t).frame.seconds);
    old
      ..removeListener(_moved)
      ..pause();
    final TimelineController next = _controllerFor(tour)
      ..reducedMotion = old.reducedMotion
      ..speed = old.speed
      ..seek(second / tour.seconds);
    setState(() {
      _tour = tour;
      _picked = null;
      _resumeAfterPick = false;
      _controller = next..addListener(_moved);
    });
    _moved();
    if (play) _controller.play();
    // Once the bar and the scrubber have let go of it.
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void _replay() {
    if (_controller.reducedMotion) {
      _controller.reset();
    } else {
      _controller
        ..seek(0)
        ..play();
    }
  }

  /// A tap on the scene: on a protein it holds the frame and says what the
  /// protein is; anywhere else it puts the card away and plays on, if the
  /// tap on the protein is what stopped it.
  void _tapScene(Offset position, Size size) {
    final ProteinHit? hit = SceneLayout.at(
      _timeline.stateAt(_controller.t),
      size,
      blend: _follow.value,
      showLabels: _labels,
      reducedMotion: MediaQuery.disableAnimationsOf(context),
    ).proteinAt(position);
    if (hit != null) {
      if (_picked == null) _resumeAfterPick = _controller.isPlaying;
      _controller.pause();
      setState(
        () => _picked = (
          hit: hit,
          low: hit.bounds.center.dy > size.height / 2,
          t: _controller.t,
        ),
      );
    } else {
      _unpick();
    }
  }

  /// Puts a protein's card away, and plays on if the tap that brought it
  /// up is what stopped the tour.
  void _unpick() {
    if (_picked == null) return;
    final bool resume = _resumeAfterPick && !_controller.reducedMotion;
    _resumeAfterPick = false;
    setState(() => _picked = null);
    if (resume) _controller.play();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _controller.reducedMotion = MediaQuery.disableAnimationsOf(context);
      if (!_controller.reducedMotion) _controller.play();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_resumeOnForeground) _controller.play();
      _resumeOnForeground = false;
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _resumeOnForeground = _resumeOnForeground || _controller.isPlaying;
      _controller.pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller
      ..removeListener(_moved)
      ..dispose();
    _follow.dispose();
    _molecules.dispose();
    _said.dispose();
    _ended.dispose();
    super.dispose();
  }

  Future<void> _showScience() async {
    final bool resume = _controller.isPlaying;
    _controller.pause();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (BuildContext context) => const _ScienceSheet(),
    );
    if (mounted && resume && !_controller.reducedMotion) _controller.play();
  }

  // The caption's box is as tall as the tour's tallest caption at this
  // width, so the scene keeps its size from one caption to the next.
  ({ReplicationTour tour, double width, TextScaler scaler, double height})?
  _captionBox;

  double _captionHeight(double width, TextStyle style, TextScaler scaler) {
    final ({
      ReplicationTour tour,
      double width,
      TextScaler scaler,
      double height,
    })?
    box = _captionBox;
    if (box != null &&
        box.tour == _tour &&
        box.width == width &&
        box.scaler == scaler) {
      return box.height;
    }
    double height = 0;
    final Set<String> captions = <String>{
      // Every caption a tour has, each met within a quarter second.
      for (double s = 0; s <= _tour.seconds; s += 0.25)
        ReplicationMoment(s, _tour).caption,
    };
    for (final String caption in captions) {
      final TextPainter painter = TextPainter(
        text: TextSpan(text: caption, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout(maxWidth: width);
      height = math.max(height, painter.height);
      painter.dispose();
    }
    _captionBox = (tour: _tour, width: width, scaler: scaler, height: height);
    return height;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final ReplicationInks inks = ReplicationInks.of(context);
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    final double textScale = scaler.scale(14) / 14;
    final bool reducedMotion = MediaQuery.disableAnimationsOf(context);
    final ReplicationTimeline timeline = _timeline;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: math.max(kToolbarHeight, 44 * textScale),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Replication',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              'Human DNA · 200 bp',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.caption,
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: _labels ? 'Hide molecule labels' : 'Show molecule labels',
            onPressed: () => setState(() => _labels = !_labels),
            icon: Icon(
              _labels ? Icons.label_outline_rounded : Icons.label_off_outlined,
            ),
          ),
          IconButton(
            tooltip: 'About this replication model',
            onPressed: _showScience,
            icon: const Icon(Icons.info_outline_rounded),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double width = math.min(constraints.maxWidth, 620);
            final double captionHeight = math.max(
              42 * textScale,
              _captionHeight(width - 40, theme.textTheme.bodyMedium!, scaler),
            );
            // The scene takes what the tours' names, the key, the caption
            // and the player leave. Small screens still scroll.
            final double canvasHeight = math.max(
              320,
              constraints.maxHeight -
                  166 -
                  captionHeight -
                  math.max(0, textScale - 1) * 140,
            );
            return SingleChildScrollView(
              key: const ValueKey<String>('replication-scroll'),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.only(left: 20, right: 8),
                        // Side by side where they fit; under each other at
                        // a large text size.
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            _TourTabs(tour: _tour, onChosen: _show),
                            TextButton.icon(
                              onPressed: _toggleFollow,
                              icon: Icon(
                                _followCamera
                                    ? Icons.zoom_out_map_rounded
                                    : Icons.center_focus_strong_rounded,
                                size: 16,
                              ),
                              label: Text(
                                _followCamera ? 'Whole fork' : 'Follow steps',
                              ),
                              style: TextButton.styleFrom(
                                foregroundColor: colors.onSurfaceVariant,
                                textStyle: theme.textTheme.labelSmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        height: canvasHeight,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Expanded(
                              child: LayoutBuilder(
                                builder:
                                    (
                                      BuildContext context,
                                      BoxConstraints scene,
                                    ) => Stack(
                                      fit: StackFit.expand,
                                      children: <Widget>[
                                        GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTapUp: (TapUpDetails tap) =>
                                              _tapScene(
                                                tap.localPosition,
                                                scene.biggest,
                                              ),
                                          child:
                                              ValueListenableBuilder<
                                                ReplicationMoment
                                              >(
                                                valueListenable: _said,
                                                builder:
                                                    (
                                                      BuildContext context,
                                                      ReplicationMoment said,
                                                      Widget? child,
                                                    ) => Semantics(
                                                      label: said.description,
                                                      image: true,
                                                      child: child,
                                                    ),
                                                child: RepaintBoundary(
                                                  child: CustomPaint(
                                                    key: const ValueKey<String>(
                                                      'replication-canvas',
                                                    ),
                                                    size: Size.infinite,
                                                    painter: ReplicationScene(
                                                      timeline: timeline,
                                                      at: () => _controller.t,
                                                      molecules: _molecules,
                                                      inks: inks,
                                                      showLabels: _labels,
                                                      followCamera:
                                                          _followCamera,
                                                      followBlend: () =>
                                                          _follow.value,
                                                      reducedMotion:
                                                          reducedMotion,
                                                      repaint:
                                                          Listenable.merge(
                                                            <Listenable>[
                                                              _controller,
                                                              _follow,
                                                            ],
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                        ),
                                        if (_picked case final picked?)
                                          Align(
                                            alignment: picked.low
                                                ? Alignment.topCenter
                                                : Alignment.bottomCenter,
                                            // A tap on the card is a tap
                                            // elsewhere, too.
                                            child: GestureDetector(
                                              onTap: _unpick,
                                              child: _ProteinCard(
                                                picked.hit.protein,
                                                inks,
                                              ),
                                            ),
                                          ),
                                        ValueListenableBuilder<bool>(
                                          valueListenable: _ended,
                                          builder:
                                              (
                                                BuildContext context,
                                                bool ended,
                                                Widget? child,
                                              ) => ended && _picked == null
                                              ? Align(
                                                  alignment:
                                                      Alignment.bottomCenter,
                                                  child: _Recap(
                                                    other:
                                                        _tour ==
                                                            ReplicationTour
                                                                .essentials
                                                        ? ReplicationTour.full
                                                        : ReplicationTour
                                                              .essentials,
                                                    onReplay: _replay,
                                                    onOther: (
                                                      ReplicationTour tour,
                                                    ) => _show(
                                                      tour,
                                                      restart: true,
                                                    ),
                                                  ),
                                                )
                                              : const SizedBox.shrink(),
                                        ),
                                      ],
                                    ),
                              ),
                            ),
                            SizedBox(
                              width: SequenceScrubber.width,
                              child: TimelineScrubber(
                                key: const ValueKey<String>('replication-seek'),
                                controller: _controller,
                                landmarks: <(double, String)>[
                                  for (final mark in timeline.phases)
                                    (mark.t, mark.name),
                                ],
                                labelAt: (double t) =>
                                    '${(t * timeline.beats).round()} / ${timeline.beats} s',
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 16,
                          runSpacing: 6,
                          children: <Widget>[
                            _Legend('Parental', inks.parental),
                            _Legend('New DNA', inks.newDna),
                            _Legend('RNA', inks.rna),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: captionHeight),
                          child: ValueListenableBuilder<ReplicationMoment>(
                            valueListenable: _said,
                            builder:
                                (
                                  BuildContext context,
                                  ReplicationMoment said,
                                  Widget? child,
                                ) => Text(
                                  said.caption,
                                  key: const ValueKey<String>(
                                    'replication-caption',
                                  ),
                                  style: theme.textTheme.bodyMedium,
                                ),
                          ),
                        ),
                      ),
                      TransportBar(
                        controller: _controller,
                        speeds: const <double>[0.25, 0.5, 1, 1.5, 2],
                      ),
                      const SizedBox(height: 4),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The two tours by name: the chosen one bright over an accent line, as the
/// search names its two lists.
class _TourTabs extends StatelessWidget {
  const _TourTabs({required this.tour, required this.onChosen});

  final ReplicationTour tour;
  final ValueChanged<ReplicationTour> onChosen;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    // Side by side; one under the other where a large text size leaves no
    // room for both, never cut short.
    return Wrap(
      spacing: AppSpacing.lg,
      children: <Widget>[
        for (final ReplicationTour each in ReplicationTour.values)
          Semantics(
            button: true,
            selected: each == tour,
            inMutuallyExclusiveGroup: true,
            child: GestureDetector(
              key: ValueKey<String>('replication-tour-${each.name}'),
              behavior: HitTestBehavior.opaque,
              onTap: each == tour ? null : () => onChosen(each),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: IntrinsicWidth(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        each.title,
                        style: theme.textTheme.titleSmall!.copyWith(
                          color: each == tour
                              ? colors.onSurface
                              : colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: each == tour
                              ? colors.primary
                              : colors.primary.withValues(alpha: 0),
                          borderRadius: BorderRadius.circular(1),
                        ),
                        child: const SizedBox(height: 2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A card over the scene, on the app's raised surface.
class _SceneCard extends StatelessWidget {
  const _SceneCard({
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.sm),
    super.key,
  });
  final Widget child;

  /// Its room from the scene's edges.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Padding(
      padding: padding,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainer,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: colors.outline),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// What a tapped protein is: its name beside its colour, and what it does.
class _ProteinCard extends StatelessWidget {
  const _ProteinCard(this.protein, this.inks);
  final ProteinKind protein;
  final ReplicationInks inks;

  Color get _color => inks[switch (protein) {
    ProteinKind.helicase ||
    ProteinKind.mcm ||
    ProteinKind.cdc45 ||
    ProteinKind.gins => SceneInk.helicase,
    ProteinKind.topoisomerase => SceneInk.topoisomerase,
    ProteinKind.rpa => SceneInk.rpa,
    ProteinKind.primase => SceneInk.primase,
    ProteinKind.polEpsilon || ProteinKind.polDelta => SceneInk.polymerase,
    ProteinKind.pcna => SceneInk.clamp,
    ProteinKind.rfc => SceneInk.rfc,
    ProteinKind.fen1 => SceneInk.nuclease,
    ProteinKind.ligase => SceneInk.ligase,
    ProteinKind.orc => SceneInk.orc,
    ProteinKind.cdc6 => SceneInk.cdc6,
    ProteinKind.cdt1 => SceneInk.cdt1,
  }];

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: _SceneCard(
        key: const ValueKey<String>('replication-protein'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: _color,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(protein.title, style: theme.textTheme.titleSmall),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(protein.role, style: theme.textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}

/// On a tour's last frame: what it showed, in two lines, with the way to
/// see it again and the way to the other tour.
class _Recap extends StatelessWidget {
  const _Recap({
    required this.other,
    required this.onReplay,
    required this.onOther,
  });

  final ReplicationTour other;
  final VoidCallback onReplay;
  final ValueChanged<ReplicationTour> onOther;

  static const Size _button = Size(96, 44);

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: _SceneCard(
        key: const ValueKey<String>('replication-recap'),
        // Down to the scene's foot, so no word of the scene shows cut off
        // under it.
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.sm,
          AppSpacing.sm,
          AppSpacing.sm,
          0,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('One DNA, copied into two', style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Each copy keeps one old strand and gains one new strand.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            // As wide as their words, side by side: the card is over the
            // picture it sums up, and leaves most of it in sight.
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: <Widget>[
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: _button),
                  onPressed: onReplay,
                  child: const Text('Replay'),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: _button),
                  onPressed: () => onOther(other),
                  child: Text(other.title),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.label, this.color);
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Container(
        width: 13,
        height: 3,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Text(label, style: Theme.of(context).caption),
      ),
    ],
  );
}

class _ScienceSheet extends StatelessWidget {
  const _ScienceSheet();

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    Widget paragraph(String title, String body) => Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(title, style: text.titleSmall),
          const SizedBox(height: 6),
          Text(body, style: text.bodyMedium),
        ],
      ),
    );
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          children: <Widget>[
            Text('From an origin to two forks', style: text.titleLarge),
            const SizedBox(height: 22),
            paragraph(
              'Where replication starts',
              'Human chromosomes are copied from many origins in S phase. '
                  'In G1, ORC and Cdc6 bind an origin and, with Cdt1, load two '
                  'MCM2–7 rings head to head around the duplex: the '
                  'pre-replication complex. In S phase, the kinases DDK and CDK '
                  'add Cdc45 and GINS to each ring, making two CMG helicases. '
                  'The DNA melts first where it is A/T-rich: an A·T pair has two '
                  'hydrogen bonds and a G·C pair three, and A/T steps stack less '
                  'tightly. Human origins share no consensus sequence; this one '
                  'is drawn A/T-rich to show where melting starts.',
            ),
            paragraph(
              'Two forks',
              'The two CMGs pass each other and move apart, so one origin '
                  'makes two forks that copy in opposite directions. Each '
                  'fork’s leading strand starts at the origin and its lagging '
                  'strand ends there: each fork’s first Okazaki fragment '
                  'replaces the other fork’s leading primer. In replication '
                  'rebuilt from purified yeast proteins there is no separate '
                  'leading primer: Pol δ extends the other fork’s first '
                  'lagging-strand primer back across the origin, and Pol ε '
                  'takes over at the CMG. The animation then follows the upper '
                  'fork through two 100-nucleotide fragments. '
                  'The lower fork is drawn as its mirror image; in cells the two '
                  'move independently. The sequence is illustrative, not a '
                  'particular gene or a measured genomic locus.',
            ),
            paragraph(
              'The human machinery',
              'CMG unwinds the DNA by ATP hydrolysis in its MCM2–7 ring; the '
                  'animation lights its six ATPase sites in turn, two '
                  'nucleotides a subunit. RPA, the human single-strand binding '
                  'protein, coats exposed single strands, which keeps them from '
                  'reannealing and protects them from nucleases. Primase lays a '
                  'short RNA primer because DNA polymerases cannot start a '
                  'chain: they only extend an existing 3′ end. Pol α adds a '
                  'short DNA stretch and lets the primer end go. RFC takes it, '
                  'opens the PCNA ring, a homotrimer, and closes it round the '
                  'DNA, its front face towards the 3′ end: the face Pol δ then '
                  'binds. Pol ε extends the leading strand and Pol δ the lagging '
                  'fragments, each on PCNA. Both new strands grow 5′ → 3′.',
            ),
            paragraph(
              'Supercoiling',
              'Unwinding overwinds the DNA ahead of each fork into positive '
                  'supercoils. Topoisomerase II, a dimer, captures a crossing '
                  'duplex, cuts the duplex it holds through both strands with two '
                  'tyrosines that stay bound to the cut ends, passes the captured '
                  'duplex through the break and reseals it, using ATP. Type I '
                  'topoisomerase (TOP1) relieves the same strain by nicking one '
                  'strand and letting the DNA swivel. Both act ahead of human '
                  'forks.',
            ),
            paragraph(
              'From fragments to a continuous strand',
              'This view shows a short-flap route: Pol δ displaces the earlier '
                  'primer as it synthesizes DNA, FEN1 cleaves each flap, and DNA '
                  'ligase I seals the nick. FEN1 mostly cuts one-nucleotide '
                  'flaps; the animation draws fewer, longer ones. PCNA holds '
                  'each enzyme in turn and stays on the DNA until the nick is '
                  'sealed; ATAD5–RFC then unloads it. RNase H2 and DNA2 can also '
                  'help process primers in cells. The newest primer remains '
                  'until the next fragment reaches it, beyond this window.',
            ),
            paragraph(
              'Reading the animation',
              'Grey is parental DNA, teal new DNA and amber RNA; each strand’s '
                  'bases wear its colour, so which strand is old or new reads at '
                  'a glance. The short lines between paired bases are their '
                  'hydrogen bonds, drawn larger at the origin, where they are '
                  'counted. The scene samples bases and enlarges and '
                  'separates the proteins to expose their work. Shapes, spacing '
                  'and motion are illustrative. The camera visits processes that '
                  'occur together. In the close-ups each base wears its '
                  'letter, and a new base is seen arriving to pair. The full '
                  'tour takes 3 min 32 s at 1× and the essentials tour a '
                  'little over a minute, leaving stretches of the same model '
                  'out; this is a teaching sequence, not a cellular clock. '
                  'Chromatin, proofreading and most accessory factors are '
                  'outside this view.',
            ),
            Text('Research & structures', style: text.titleSmall),
            const SizedBox(height: 8),
            const _SourceLink(
              'Human origins share no consensus sequence',
              'Prioleau & MacAlpine, 2016 · Genes & Development',
              'https://doi.org/10.1101/gad.285114.116',
            ),
            const _SourceLink(
              'MCM2–7 loaded as a double hexamer',
              'Remus et al., 2009 · Cell',
              'https://doi.org/10.1016/j.cell.2009.10.015',
            ),
            const _SourceLink(
              'How CMG helicase is activated',
              'Douglas et al., 2018 · Nature',
              'https://doi.org/10.1038/nature25787',
            ),
            const _SourceLink(
              'How yeast replisomes start their leading strands',
              'Aria & Yeeles, 2019 · Molecular Cell',
              'https://doi.org/10.1016/j.molcel.2018.10.019',
            ),
            const _SourceLink(
              'Human replisome · cryo-EM structure',
              'Jones et al., 2021 · PDB 7PFO',
              'https://www.rcsb.org/structure/7PFO',
            ),
            const _SourceLink(
              'How CMG’s ATPase sites move it along DNA',
              'Eickhoff et al., 2019 · Cell Reports',
              'https://doi.org/10.1016/j.celrep.2019.07.104',
            ),
            const _SourceLink(
              'Human PCNA, the sliding clamp',
              'Gulbis et al., 1996 · PDB 1AXC',
              'https://www.rcsb.org/structure/1AXC',
            ),
            const _SourceLink(
              'RFC loads PCNA at the primer end',
              'Gaubitz et al., 2022 · eLife',
              'https://doi.org/10.7554/eLife.74175',
            ),
            const _SourceLink(
              'Human topoisomerase II cutting DNA',
              'Wu et al., 2011 · PDB 3QX3',
              'https://www.rcsb.org/structure/3QX3',
            ),
            const _SourceLink(
              'Topoisomerase IIα relaxes positive supercoils',
              'McClendon et al., 2005 · J Biol Chem',
              'https://doi.org/10.1074/jbc.M503320200',
            ),
            const _SourceLink(
              'How primase is positioned at the fork',
              'Jones et al., 2023 · Molecular Cell',
              'https://doi.org/10.1016/j.molcel.2023.06.035',
            ),
            const _SourceLink(
              'Human Okazaki-fragment maturation',
              'Raducanu et al., 2022 · Nature Communications',
              'https://doi.org/10.1038/s41467-022-34751-2',
            ),
            const _SourceLink(
              'FEN1 cuts mostly one-nucleotide flaps',
              'Stodola & Burgers, 2016 · Nat Struct Mol Biol',
              'https://doi.org/10.1038/nsmb.3207',
            ),
            const _SourceLink(
              'How PCNA coordinates DNA ligase I',
              'Blair et al., 2022 · Nature Communications',
              'https://doi.org/10.1038/s41467-022-35475-z',
            ),
            const _SourceLink(
              'ATAD5–RFC unloads PCNA from DNA',
              'Kang et al., 2019 · Nature Communications',
              'https://doi.org/10.1038/s41467-019-10376-w',
            ),
          ],
        ),
      ),
    );
  }
}

class _SourceLink extends StatelessWidget {
  const _SourceLink(this.title, this.subtitle, this.url);
  final String title;
  final String subtitle;
  final String url;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title, style: Theme.of(context).textTheme.bodyMedium),
    subtitle: Text(subtitle, style: Theme.of(context).caption),
    trailing: const Icon(Icons.open_in_new_rounded, size: 17),
    onTap: () async {
      bool opened = false;
      try {
        opened = await launchUrl(Uri.parse(url));
      } catch (_) {
        // An unsupported platform should leave the readable reference in place.
      }
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open the source. $url')),
        );
      }
    },
  );
}
