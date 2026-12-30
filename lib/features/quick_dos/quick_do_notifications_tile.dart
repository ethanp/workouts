import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/services/quick_do_notifications.dart';

final _quickDoNotificationStatusProvider =
    FutureProvider.autoDispose<QuickDoNotificationStatus>(
      (ref) => ref.watch(quickDoNotificationsProvider).status(),
    );

/// Switches the Lock Screen quick-dos on and off.
class const QuickDoNotificationsTile() extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final QuickDoNotificationStatus? status = ref
        .watch(_quickDoNotificationStatusProvider)
        .value;
    final String caption = switch (status) {
      null => 'Reading...',
      QuickDoNotificationStatus(enabled: true, notificationsDenied: true) =>
        'Notifications are off for Workouts. Allow them in iOS Settings.',
      _ =>
        'A one-minute move at 10:30, 2:00 and 5:30. Hold one for Done or '
            'Another.',
    };
    return ESettingsCard(
      // Ink needs a Material inside the card's own fill.
      child: Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Lock Screen quick-dos', style: EText.cardTitle),
          subtitle: Text(
            caption,
            style: EText.caption.copyWith(color: EColors.textMuted),
          ),
          value: status?.enabled ?? false,
          onChanged: status == null
              ? null
              : (enabled) async {
                  final container = ProviderScope.containerOf(context);
                  await container
                      .read(quickDoNotificationsProvider)
                      .setEnabled(enabled);
                  container.invalidate(_quickDoNotificationStatusProvider);
                },
        ),
      ),
    );
  }
}
