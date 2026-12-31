import 'package:clock/clock.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workouts/services/context_builder.dart';

/// The place tapped for today's request, kept on this device: the stored
/// workout has no column for it, and a later change to the draft must not
/// reach for gear from somewhere else.
class const ChosenPlaceStore() {
  static const _prefsKey = 'today_chosen_place';

  /// Forgets any earlier choice when [request] was made without one.
  Future<void> remember(SessionRequest request) async {
    final preferences = await SharedPreferences.getInstance();
    final place = request.location;
    if (place == null) {
      await preferences.remove(_prefsKey);
      return;
    }
    await preferences.setStringList(_prefsKey, [
      clock.now().dayKey,
      request.words.trim(),
      place.id,
    ]);
  }

  /// Null when no place was tapped for [words] today on this device.
  Future<String?> placeIdFor(String words) async {
    final preferences = await SharedPreferences.getInstance();
    return switch (preferences.getStringList(_prefsKey)) {
      [final day, final request, final placeId]
          when day == clock.now().dayKey && request == words.trim() =>
        placeId,
      _ => null,
    };
  }
}
