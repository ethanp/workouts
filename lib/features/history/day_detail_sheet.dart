import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/models/activity_item.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/features/history/activity_provider.dart';
import 'package:workouts/features/library/templates_provider.dart';
import 'package:workouts/features/cardio/cardio_detail_screen.dart';
import 'package:workouts/features/active_session/session_detail/session_detail_screen.dart';
import 'package:workouts/models/distance_bucket.dart';

class const DayDetailSheet({required final DateTime date})
    extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final itemsAsync = ref.watch(activityForDateProvider(date));

    return ESheetPanel.compact(
      child: Padding(
        padding: const EdgeInsets.all(ELayout.spaceLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          // The panel takes its child's width; this spans the sheet.
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              date.relativeDayOrDate,
              textAlign: TextAlign.center,
              style: EText.sectionTitle,
            ),
            ELayout.vSpace.md,
            itemsAsync.when(
              data: (items) => items.isEmpty
                  ? const Text(
                      'No activity on this day',
                      textAlign: TextAlign.center,
                    )
                  : ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 300),
                      child: Material(
                        type: MaterialType.transparency,
                        child: SingleChildScrollView(
                          child: DayDetailItemList(items: items),
                        ),
                      ),
                    ),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) =>
                  const Text('Unable to load', textAlign: TextAlign.center),
            ),
            ELayout.vSpace.md,
            Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class const DayDetailItemList({required final List<ActivityItem> items})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: items.map((item) {
        return switch (item) {
          ActivityCardio(:final workout) => InkWell(
            onTap: () {
              Navigator.of(context).pop();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => CardioDetailScreen(workout: workout),
                ),
              );
            },
            child: DayDetailCardioRow(workout: workout),
          ),
          ActivitySession(:final session) => InkWell(
            onTap: () {
              Navigator.of(context).pop();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SessionDetailScreen(session: session),
                ),
              );
            },
            child: DayDetailSessionRow(session: session),
          ),
        };
      }).toList(),
    );
  }
}

class const DayDetailCardioRow({required final CardioWorkout workout})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: ELayout.spaceSm),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(Icons.local_fire_department, size: 20),
              ELayout.hSpace.sm,
              Text(_label(), style: EText.body.medium),
            ],
          ),
          Text(workout.duration.formattedHm, style: EText.caption),
        ],
      ),
    );
  }

  String _label() {
    if (workout.activityType.hasDistance && workout.distanceMeters > 0) {
      return '${workout.activityType.displayName} · ${workout.distanceMeters.milesCaption}';
    }
    return workout.activityType.displayName;
  }
}

class const DayDetailSessionRow({required final Session session})
    extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final templatesMapAsync = ref.watch(templatesMapProvider);
    final duration = session.duration != null
        ? '${session.duration!.inMinutes}m'
        : '—';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: ELayout.spaceSm),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(Icons.schedule, size: 20),
              ELayout.hSpace.sm,
              templatesMapAsync.when(
                data: (templatesMap) {
                  final template = templatesMap[session.templateId];
                  return Text(
                    template?.name ?? 'Session',
                    style: EText.body.medium,
                  );
                },
                loading: () => Text('…', style: EText.body.medium),
                error: (_, _) => Text('Session', style: EText.body.medium),
              ),
            ],
          ),
          Text(duration, style: EText.caption),
        ],
      ),
    );
  }
}
