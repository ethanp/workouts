import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// What the phone says about the Lock Screen posture resets, which
/// `PostureResetNotifications.swift` schedules and counts.
class const PostureResetStatus({
  required final bool enabled,
  required final bool notificationsDenied,
  required final int doneToday,
}) {
  factory fromChannel(Map<String, Object?> status) => PostureResetStatus(
    enabled: status['enabled']! as bool,
    notificationsDenied: status['notificationsDenied']! as bool,
    doneToday: status['doneToday']! as int,
  );
}

const _postureResetChannel = MethodChannel('com.workouts/posture_resets');

final _postureResetStatusProvider =
    FutureProvider.autoDispose<PostureResetStatus>(
      (ref) async => PostureResetStatus.fromChannel(
        (await _postureResetChannel.invokeMapMethod<String, Object?>(
          'status',
        ))!,
      ),
    );

/// Switches the resets on and off, and says how many were done today.
class const PostureResetsTile() extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PostureResetStatus? status = ref
        .watch(_postureResetStatusProvider)
        .value;
    final String caption = switch (status) {
      null => 'Reading...',
      PostureResetStatus(enabled: true, notificationsDenied: true) =>
        'Notifications are off for Workouts. Allow them in iOS Settings.',
      _ =>
        'A one-minute move at 10:30, 2:00 and 5:30. Hold one for Done or '
            'Another. ${status.doneToday} done today.',
    };
    return ESettingsCard(
      // Ink needs a Material inside the card's own fill.
      child: Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Lock Screen posture resets', style: EText.cardTitle),
          subtitle: Text(
            caption,
            style: EText.caption.copyWith(color: EColors.textMuted),
          ),
          value: status?.enabled ?? false,
          onChanged: status == null
              ? null
              : (enabled) async {
                  final container = ProviderScope.containerOf(context);
                  await _postureResetChannel.invokeMethod<void>(
                    'setEnabled',
                    enabled,
                  );
                  container.invalidate(_postureResetStatusProvider);
                },
        ),
      ),
    );
  }
}
