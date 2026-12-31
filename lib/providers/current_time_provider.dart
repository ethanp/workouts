import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The clock that training history, its charts and its calendar end at. It
/// hands out the clock rather than an instant, so each read is current.
final currentTimeProvider = Provider<DateTime Function()>(
  (ref) => () => clock.now(),
);
