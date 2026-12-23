/// Why a workout's heart rate could not be read from Apple Health. Neither
/// reason goes away by asking again without the person doing something.
enum HeartRateUnreadable({required final String message}) implements Exception {
  /// iOS has not shown the access sheet to this install. Deleting the app
  /// resets it, so workouts synced from the server can be here without it.
  accessNotAsked(
    message: 'Workouts has not been given access to Apple Health yet.',
  ),
  notOnThisDevice(message: "Apple Health isn't available on this device.");

  @override
  String toString() => message;
}
