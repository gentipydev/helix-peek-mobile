import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/guide_seen.dart';
import '../guide/guide_sheet.dart';
import '../widgets/dna_helix.dart';
import '../widgets/how_to_use.dart';
import '../widgets/protein_analyses_cta.dart';
import '../widgets/wordmark.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // The ground every screen this one leads to is on, so it does not change
    // hue under the reader on the way in; and, on it, the helix in its own
    // bases. Put around itself, as every flow puts its own, so the screen is
    // drawn the same wherever it is pumped.
    return Theme(data: AppTheme.home, child: const _Home());
  }
}

/// Home under its own theme, which the guide's sheet is then opened in.
class _Home extends StatefulWidget {
  const _Home();

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  /// The page home is on, to know whether it is the one on screen.
  ModalRoute<Object?>? _route;

  @override
  void initState() {
    super.initState();
    // Where the app provides it. Pumped bare, home opens nothing by itself.
    final GuideSeen? seen = context.read<GuideSeen?>();
    if (seen != null) {
      unawaited(_firstLaunch(seen));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  /// Opens the guide by itself where this install has not been shown it:
  /// over home as drawn, and only while home is the page on screen. It is
  /// marked as shown the moment it opens, so it never opens by itself twice.
  ///
  /// The app has read the mark before its first frame (`main`), so home
  /// knows at once; read here only where nothing has.
  Future<void> _firstLaunch(GuideSeen seen) async {
    if (seen.known ?? await seen.read()) {
      return;
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !(_route?.isCurrent ?? true)) {
      return;
    }
    unawaited(seen.mark());
    await showGuide(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        // The column fills the screen, the helix taking what the rest leaves.
        // Where the rest does not fit, at a large text size on a small phone,
        // it scrolls rather than overflows.
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints box) =>
              SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: IntrinsicHeight(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.screenPadding),
                      child: Column(
                        children: <Widget>[
                          const Expanded(child: DnaHelix()),
                          const SizedBox(height: AppSpacing.xl),
                          const Wordmark(),
                          const SizedBox(height: AppSpacing.xxxl),
                          ProteinAnalysesCta(
                            onPressed: () => context.push(RoutePaths.search),
                          ),
                          ProteinAnalysesCta(
                            label: 'DNA Replication',
                            onPressed: () =>
                                context.push(RoutePaths.replication),
                          ),
                          ProteinAnalysesCta(
                            label: 'Peptide Language Model',
                            onPressed: () => context.push(RoutePaths.peptideLm),
                          ),
                          HowToUse(onPressed: () => showGuide(context)),
                          const SizedBox(height: AppSpacing.sm),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
        ),
      ),
    );
  }
}
