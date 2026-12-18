import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../anatomy/sequence_scrubber.dart';
import '../format.dart';
import '../motion/timeline_controller.dart';
import '../motion/transport_bar.dart';
import 'caption_generator.dart';
import 'director.dart';
import 'translation_painter.dart';
import 'translation_pick.dart';
import 'translation_timeline.dart';

/// The whole coding sequence translated, from the cap to the stop codon.
///
/// Played on the shared transport bar at the pace the [director] sets, and
/// scrubbed with the walk's own [SequenceScrubber] as a minimap of the mRNA,
/// its landmarks the timeline's own events: the step buttons go from one to
/// the next. Under the canvas, the director's sentence for the moment on
/// screen, how many residues have been made, and how long a cell would have
/// taken to make them.
///
/// A tap on a residue, a tRNA or a codon pauses and names it where the
/// sentence was; a tap anywhere else puts the name away and plays on.
///
/// The caller owns the [controller], made on [TranslationDirector.show] with
/// [TranslationDirector.beat] and [TranslationDirector.curve]. At t = 1 the
/// last frame stands, for the caller to move on from.
class TranslationPlayer extends StatefulWidget {
  const TranslationPlayer({
    required this.director,
    required this.controller,
    this.canvasKey = const ValueKey<String>('ribosome-canvas'),
    super.key,
  });

  final TranslationDirector director;
  final TimelineController controller;

  /// The canvas's key. A caller that needs the canvas's box passes a
  /// [GlobalKey].
  final Key canvasKey;

  TranslationTimeline get translation => director.timeline;

  /// How often a number on screen may change in a second and still be read
  /// as a number: a count that would change more often is stepped by more.
  static const double changesPerSecond = 8;

  /// The step a number rising [perSecond] is shown in, so that it changes at
  /// most [changesPerSecond] times a second: 1, 2 or 5 times a power of ten.
  static double stepFor(double perSecond, {double finest = 1}) {
    double step = finest;
    for (int i = 0; step * changesPerSecond < perSecond; i++) {
      step *= i % 3 == 1 ? 2.5 : 2;
    }
    return step;
  }

  /// A cell's time as it is written: to a tenth of a second, or to the
  /// second where it is counted in steps of a second or more, and in minutes
  /// past a hundred seconds.
  static String clock(double seconds, {bool tenths = true}) {
    if (seconds.round() >= 100) {
      final int whole = seconds.round();
      return '${whole ~/ 60} min ${whole % 60} s';
    }
    return tenths
        ? '${seconds.toStringAsFixed(1)} s'
        : '${seconds.round()} s';
  }

  /// What is counted under the sentence at [t], played at [speed]: the
  /// residues made, and a cell's time for them. Residue by residue and tenth
  /// by tenth where the cycle is drawn; through a stretch hurried through, in
  /// steps large enough that neither number changes more than
  /// [changesPerSecond] times a second, counted on from where each stood as
  /// the stretch began.
  static ({int made, String clock}) countedAt(
    TranslationDirector director,
    double t,
    double speed,
  ) {
    final TranslationTimeline timeline = director.timeline;
    if (director.detailAt(t) >= 1) {
      final TranslationState state = timeline.stateAt(t);
      return (
        made: state.residues,
        clock: clock(director.cellSeconds(state)),
      );
    }
    final ({double from, double fastest}) pace = director.paceAt(t);
    final double perSecond = t * timeline.beats < TranslationTimeline.scanBeats
        ? 0
        : speed / pace.fastest;
    final double step = stepFor(perSecond);
    final double madeFrom = timeline.madeAt(pace.from).floorToDouble();
    final double clockStep = stepFor(
      perSecond / TranslationDirector.residuesPerSecond,
      finest: 0.1,
    );
    final double clockFrom =
        (director.cellSecondsAt(pace.from) * 10).floorToDouble() / 10;
    return (
      made: math.min(
        timeline.protein.length,
        (madeFrom +
                ((timeline.madeAt(t) - madeFrom) / step + 1e-9).floor() * step)
            .round(),
      ),
      clock: clock(
        clockFrom +
            ((director.cellSecondsAt(t) - clockFrom) / clockStep + 1e-9)
                    .floor() *
                clockStep,
        tenths: clockStep < 1,
      ),
    );
  }

  @override
  State<TranslationPlayer> createState() => _TranslationPlayerState();
}

class _TranslationPlayerState extends State<TranslationPlayer> {
  /// What the reader tapped, where it was tapped in the timeline, and whether
  /// the tap stopped the playing.
  TranslationPick? _named;
  double _namedAt = 0;
  bool _resume = false;

  bool _reduced = false;
  TranslationPainter? _painter;

  /// The caption box's height, for the width and text size it was measured
  /// at.
  (double, double, double)? _captionBox;

  TranslationDirector get _director => widget.director;
  TimelineController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_moved);
  }

  @override
  void didUpdateWidget(TranslationPlayer old) {
    super.didUpdateWidget(old);
    if (old.controller != _controller) {
      old.controller.removeListener(_moved);
      _controller.addListener(_moved);
    }
    if (old.director != _director) {
      _named = null;
      _captionBox = null;
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_moved);
    super.dispose();
  }

  /// Playing again, or anywhere else in the timeline, what was named may no
  /// longer be on screen: its name is put away.
  void _moved() {
    if (_named != null &&
        (_controller.isPlaying || _controller.t != _namedAt)) {
      setState(() => _named = null);
    }
  }

  /// The moment drawn: under reduced motion, each sentence's still frame.
  double get _shown =>
      _reduced ? _director.settledAt(_controller.t) : _controller.t;

  void _tapped(TapUpDetails details, Size canvas) {
    final TranslationPick? pick = _painter?.pickAt(
      canvas,
      _shown,
      details.localPosition,
    );
    if (pick != null) {
      final bool stopped = _named == null ? _controller.isPlaying : _resume;
      _controller.pause();
      setState(() {
        _named = pick;
        _namedAt = _controller.t;
        _resume = stopped;
      });
    } else if (_named != null) {
      final bool resume = _resume;
      setState(() => _named = null);
      if (resume) {
        _controller.play();
      }
    }
  }

  void _stepTo(double t) {
    _controller.pause();
    _controller.seek(t);
  }

  /// The tallest the caption gets at [width]: every sentence of the telling,
  /// each landmark's own, and the longest name a tap can ask for. Held, so
  /// that the canvas never changes size as the words do.
  double _captionHeight(double width, TextStyle? style, TextScaler scaler) {
    final (double, double, double)? held = _captionBox;
    final double scale = scaler.scale(100);
    if (held != null && held.$1 == width && held.$2 == scale) {
      return held.$3;
    }
    final TranslationTimeline timeline = _director.timeline;
    final CaptionGenerator? words = _director.captions;
    final List<String> candidates = <String>[
      for (final NarrationSpan span in _director.narration) ?span.sentence,
      for (final (double t, _) in _director.landmarks)
        ?words?.captionFor(timeline.stateAt(t)),
      ?words?.nameOf(TrnaPick(timeline.protein.length), timeline.stateAt(1)),
    ]..sort((String a, String b) => b.length.compareTo(a.length));
    double tallest = 0;
    for (final String sentence in candidates.take(8)) {
      final TextPainter painter = TextPainter(
        text: TextSpan(text: sentence, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout(maxWidth: width);
      tallest = math.max(tallest, painter.height);
      painter.dispose();
    }
    _captionBox = (width, scale, tallest);
    return tallest;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    _reduced = MediaQuery.disableAnimationsOf(context);
    final TranslationTimeline translation = _director.timeline;
    final TextStyle? captionStyle = theme.textTheme.bodyMedium;
    final TranslationPainter painter = _painter = TranslationPainter(
      timeline: translation,
      at: () => _shown,
      inks: TranslationInks.of(context),
      detail: _director.detailAt,
      picked: () => _named,
      repaint: _controller,
    );
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final double wide = math.max(
          0,
          box.maxWidth - 2 * AppSpacing.lg,
        );
        // The words never take more than a third of the page from the
        // picture: past that, at the largest text sizes, they scroll.
        final double captionHeight = math.min(
          _captionHeight(wide, captionStyle, scaler),
          box.maxHeight.isFinite ? box.maxHeight / 3 : double.infinity,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: LayoutBuilder(
                      builder: (BuildContext context, BoxConstraints canvas) =>
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapUp: (TapUpDetails details) =>
                                _tapped(details, canvas.biggest),
                            child: AnimatedBuilder(
                              animation: _controller,
                              builder: (BuildContext context, Widget? painted) =>
                                  Semantics(
                                    label: TranslationPainter.describe(
                                      translation,
                                      translation.stateAt(_shown),
                                    ),
                                    child: painted,
                                  ),
                              child: RepaintBoundary(
                                child: CustomPaint(
                                  key: widget.canvasKey,
                                  size: Size.infinite,
                                  painter: painter,
                                ),
                              ),
                            ),
                          ),
                    ),
                  ),
                  SizedBox(
                    width: SequenceScrubber.width,
                    child: TimelineScrubber(
                      controller: _controller,
                      landmarks: _director.landmarks,
                      labelAt: (double t) {
                        final TranslationState s = translation.stateAt(t);
                        return s.codon <= translation.protein.length
                            ? 'Codon ${grouped(s.codon)}'
                            : 'Stop codon';
                      },
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                0,
              ),
              child: AnimatedBuilder(
                animation: _controller,
                builder: (BuildContext context, _) => _Told(
                  director: _director,
                  t: _controller.t,
                  shown: _shown,
                  paused: !_controller.isPlaying,
                  speed: _controller.speed,
                  named: _named,
                  captionHeight: captionHeight,
                  captionStyle: captionStyle,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: TransportBar(
                controller: _controller,
                // The sentence names the moment; a codon's number, changing
                // many times a second through a hurried stretch, does not.
                showPhase: false,
                speeds: TranslationDirector.speeds,
                onStepBack: () =>
                    _stepTo(_director.previousLandmark(_controller.t)),
                onStepForward: () =>
                    _stepTo(_director.nextLandmark(_controller.t)),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// What is told under the canvas: the sentence, or the name of what was
/// tapped, in a box that keeps its height; then the residues made and a
/// cell's own time.
class _Told extends StatelessWidget {
  const _Told({
    required this.director,
    required this.t,
    required this.shown,
    required this.paused,
    required this.speed,
    required this.named,
    required this.captionHeight,
    required this.captionStyle,
  });

  final TranslationDirector director;
  final double t;
  final double shown;
  final bool paused;
  final double speed;
  final TranslationPick? named;
  final double captionHeight;
  final TextStyle? captionStyle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TranslationTimeline timeline = director.timeline;
    final TranslationState state = timeline.stateAt(shown);
    final TranslationPick? pick = named;
    final String sentence = pick != null
        ? director.captions?.nameOf(pick, state) ?? ''
        : director.sentenceAt(t, paused: paused) ?? '';

    final ({int made, String clock}) counted = TranslationPlayer.countedAt(
      director,
      shown,
      speed,
    );
    final TextStyle? small = theme.caption?.copyWith(
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          height: captionHeight,
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            child: Semantics(
              liveRegion: true,
              child: Text(
                sentence,
                key: ValueKey<String>(
                  pick != null ? 'ribosome-name' : 'ribosome-caption',
                ),
                style: captionStyle,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: AppSpacing.md,
          children: <Widget>[
            Text(
              '${grouped(counted.made)} of '
              '${grouped(timeline.protein.length)} '
              'residues',
              key: const ValueKey<String>('ribosome-count'),
              style: small,
            ),
            Text(
              'In a cell: ${counted.clock} of '
              '${TranslationPlayer.clock(director.cellTotal)}',
              key: const ValueKey<String>('ribosome-cell-time'),
              style: small,
            ),
          ],
        ),
      ],
    );
  }
}
