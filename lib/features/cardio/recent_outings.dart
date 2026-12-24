import 'dart:io';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workouts/features/cardio/cardio_import_controller.dart';
import 'package:workouts/models/cardio_type.dart';

/// Only the foreground phone reads Health. Permission requests and reconciling
/// deletions belong to an explicit sync, never this partial listing.
final recentOutingsProvider = Provider.autoDispose<void>((ref) {
  if (!Platform.isIOS || ref.watch(powerSyncDatabaseProvider).value == null) {
    return;
  }
  void refresh() {
    if (ref.mounted) {
      ref.read(cardioImportControllerProvider.notifier).addRecentOutings();
    }
  }

  final lifecycle = AppLifecycleListener(onResume: refresh);
  ref.onDispose(lifecycle.dispose);
  WidgetsBinding.instance.addPostFrameCallback((_) => refresh());
});

/// Walks and runs that started yesterday or today.
class const RecentOutings(final DateTime now, final Set<String> knownIds) {
  bool includes(Map<String, dynamic> header) =>
      _isRecentOuting(header) && !knownIds.contains(_idOf(header));

  Set<String> outingIdsIn(Iterable<Map<String, dynamic>> headers) =>
      headers.where(_isRecentOuting).map(_idOf).toSet();

  bool _isRecentOuting(Map<String, dynamic> header) {
    if (_idOf(header).isEmpty) return false;
    if (!CardioType.values.any(
      (type) => type.isRunOrWalk && type.name == header['activityType'],
    )) {
      return false;
    }
    final start = DateTime.tryParse('${header['startDate']}')?.toLocal();
    return start != null &&
        !start.isBefore(now.startOfDay.shiftedByDays(-1)) &&
        !start.isAfter(now);
  }

  String _idOf(Map<String, dynamic> header) =>
      (header['externalWorkoutId'] as String? ?? '').toLowerCase();
}

/// The recent outings this phone has already been offered. One that is seen but
/// no longer stored was deleted here or on another device, so the automatic
/// refresh must not bring it back. Kept on this phone only.
class SeenOutingsStore._(final SharedPreferences _preferences) {
  static const _key = 'seen_recent_outing_ids';

  static Future<SeenOutingsStore> load() async =>
      SeenOutingsStore._(await SharedPreferences.getInstance());

  Set<String> get ids => {...?_preferences.getStringList(_key)};

  Future<void> replaceWith(Set<String> outingIds) =>
      _preferences.setStringList(_key, outingIds.toList());
}
