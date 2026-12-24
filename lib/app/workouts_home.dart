import 'package:workouts/features/cardio/recent_outings.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/features/active_session/active_session_banner.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/active_session/session_resume_screen.dart';
import 'package:workouts/features/cardio/cardio_metrics_backfill.dart';
import 'package:workouts/features/program/program_screen.dart';
import 'package:workouts/features/progress/progress_screen.dart';
import 'package:workouts/features/today/today_screen.dart';

const _mainTabs = <EMainTab>[
  EMainTab(icon: Icons.today_outlined, label: 'Today', screen: TodayScreen()),
  EMainTab(icon: Icons.insights, label: 'Progress', screen: ProgressScreen()),
  EMainTab(icon: Icons.map_outlined, label: 'Program', screen: ProgramScreen()),
];

/// The active session when its UI is showing, otherwise the main tabs with
/// the active-session banner above each but Today, whose own content is the
/// session while there is one. Providers that must start on launch
/// are kept alive here.
class const WorkoutsHome() extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(powerSyncDatabaseProvider);
    ref.watch(cardioMetricsBackfillProvider);
    ref.watch(recentOutingsProvider);

    final activeSession = ref.watch(activeSessionProvider);
    final bool sessionUIVisible = ref.watch(sessionUIVisibilityProvider);

    if (sessionUIVisible && activeSession.value == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(sessionUIVisibilityProvider.notifier).hide();
      });
    }

    if (sessionUIVisible && activeSession.value != null) {
      return SessionResumeScreen(sessionId: activeSession.value!.id);
    }

    return EMainTabScreen(
      tabs: _mainTabs,
      wrapTabScreen: (screen) =>
          screen is TodayScreen ? screen : ActiveSessionBanner(child: screen),
    );
  }
}
