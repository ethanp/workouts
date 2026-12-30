import 'dart:io';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/agent_api/agent_api_background_note_routes.dart';
import 'package:workouts/agent_api/agent_api_database_routes.dart';
import 'package:workouts/agent_api/agent_api_exercise_routes.dart';
import 'package:workouts/agent_api/agent_api_goal_routes.dart';
import 'package:workouts/agent_api/agent_api_planning_context_routes.dart';
import 'package:workouts/agent_api/agent_api_session_routes.dart';
import 'package:workouts/agent_api/agent_api_template_routes.dart';
import 'package:workouts/agent_api/real_home_directory.dart';
import 'package:workouts/app/workouts_home.dart';
import 'package:workouts/features/active_session/exercise/timer_follows_session_provider.dart';
import 'package:workouts/features/active_session/watch/session_to_watch_provider.dart';
import 'package:workouts/features/quick_dos/keep_quick_do_notifications.dart';
import 'package:workouts/features/running/run_in_apple_workout.dart';
import 'package:workouts/services/backend/workouts_sync_hooks.dart';
import 'package:workouts/services/notifications/timer_notification_service_provider.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';

const _log = ELogger('Main');
const _syncLog = ELogger('WorkoutsSync');

void main() {
  _log.log('App starting...');
  SyncedAppLaunch(
    appName: 'Workouts',
    syncConfig: (preferences) => DotEnvSyncBootstrap.build(
      preferences: preferences,
      appName: 'workouts',
      powersyncPort: 8081,
      postgrestPort: 3001,
      schema: schema,
      pathKey: 'powersync_database_path',
      fileName: 'powersync.db',
      upload: UploadSettings(
        strategy: TieredBatchUploadStrategy(dependencies: _fkDependencies),
        conflictColumns: _conflictColumns,
        conflictResolver: const WorkoutsConflictResolver(),
        crudBatchLimit: 1000,
      ),
      startupHooks: workoutsSyncStartupHooks,
      onSyncError: _syncLog.warn,
    ),
    home: const WorkoutsHome(),
    // Warm up the local-notification plugin (timezone DB + plugin init) so
    // the first interval-timer start doesn't pay that cost. Permission is
    // still requested lazily inside `scheduleAt` on first use.
    beforeRunApp: (container) async {
      await container.read(timerNotificationServiceProvider).init();
      await AgentApiServer.startFromEnv(
        defaultPort: AgentApiTemplateRoutes.defaultPort,
        mountRoutes: (router) {
          AgentApiTemplateRoutes(container: container).mount(router);
          AgentApiExerciseRoutes(container: container).mount(router);
          AgentApiDatabaseRoutes(container: container).mount(router);
          AgentApiGoalRoutes(container: container).mount(router);
          AgentApiBackgroundNoteRoutes(container: container).mount(router);
          AgentApiSessionRoutes(container: container).mount(router);
          AgentApiPlanningContextRoutes(container: container).mount(router);
        },
        portFileDirectory: Platform.isMacOS
            ? await RealHomeDirectory.agentApiPortDirectory()
            : null,
      );
      // Not watched from a widget: Riverpod pauses a widget's providers while
      // another screen covers it, and the Watch would miss a pause until then.
      container.listen(sessionToWatchProvider, (_, _) {});
      container.listen(runInAppleWorkoutProvider, (_, _) {});
      container.listen(timerFollowsSessionProvider, (_, _) {});
      container.listen(keepQuickDoNotificationsProvider, (_, _) {});
    },
  ).launch();
}

/// FK dependency graph (table -> tables it references), derived from init.sql.
/// Drives FK-safe upload ordering in [TieredBatchUploadStrategy].
const _fkDependencies = <String, Set<String>>{
  'exercises': {},
  'workout_templates': {},
  'fitness_goals': {},
  'body_check_ins': {},
  'quick_do_marks': {},
  'movement_self_checks': {},
  'freedom_observations': {},
  'deep_squat_holds': {},
  'deep_squat_easy_steps': {},
  'cardio_workouts': {},
  'training_influences': {},
  'workout_blocks': {'workout_templates'},
  'todays_workout': {'workout_templates'},
  'sessions': {'workout_templates'},
  'background_notes': {'fitness_goals'},
  'cardio_route_points': {'cardio_workouts'},
  'cardio_heart_rate_samples': {'cardio_workouts'},
  'cardio_best_efforts': {'cardio_workouts'},
  'cardio_distance_samples': {'cardio_workouts'},
  'cardio_step_samples': {'cardio_workouts'},
  'cardio_workout_events': {'cardio_workouts'},
  'cardio_computed_metrics': {'cardio_workouts'},
  'workout_block_exercises': {'workout_blocks', 'exercises'},
  'session_blocks': {'sessions'},
  'session_notes': {'sessions'},
  'heart_rate_samples': {'sessions'},
  'session_block_exercises': {'session_blocks', 'exercises'},
  'session_set_logs': {'session_blocks', 'exercises'},
};

/// Non-PK unique constraints PostgREST needs for `on_conflict` merge-duplicates.
/// Must match the UNIQUE constraints in init.sql. `exercises` is deliberately
/// excluded — see [WorkoutsConflictResolver].
const _conflictColumns = <String, String>{
  'workout_blocks': 'template_id,block_index',
  'workout_block_exercises': 'block_id,exercise_id,exercise_index',
  'session_blocks': 'session_id,block_index',
  'session_block_exercises': 'block_id,exercise_id,exercise_index',
  'session_set_logs': 'block_id,exercise_id,set_index',
  'cardio_route_points': 'workout_id,point_index',
  'cardio_heart_rate_samples': 'workout_id,timestamp',
  'cardio_best_efforts': 'workout_id,distance_meters',
  'cardio_distance_samples': 'workout_id,started_at',
  'cardio_step_samples': 'workout_id,started_at',
  'cardio_workout_events': 'workout_id,event_type,occurred_at',
};
