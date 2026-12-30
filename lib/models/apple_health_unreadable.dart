/// Why Apple Health could not be read. None of these is a fault in the app, and
/// asking again fails the same way until the person does something.
enum AppleHealthUnreadable({required final String message})
    implements Exception {
  /// HealthKit refuses every read while the iPhone is locked.
  phoneLocked(message: 'Unlock your iPhone to read Apple Health.'),

  /// iOS has not shown the access sheet to this install. Deleting the app
  /// resets it, so workouts synced from the server can be here without it.
  accessNotAsked(
    message: 'Workouts has not been given access to Apple Health yet.',
  ),
  notOnThisDevice(message: "Apple Health isn't available on this device.");

  @override
  String toString() => message;
}
