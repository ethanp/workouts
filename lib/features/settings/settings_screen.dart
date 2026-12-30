import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/features/settings/apple_health_sync_tile.dart';
import 'package:workouts/features/settings/connection_tile.dart';
import 'package:workouts/features/settings/debug_tiles.dart';
import 'package:workouts/features/settings/health_data_inventory_screen.dart';
import 'package:workouts/features/quick_dos/quick_do_notifications_tile.dart';

class const SettingsScreen() extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: const EAppHeader(title: 'Settings'),
      body: SafeArea(
        bottom: false,
        child: EPageList(
          children: [
            ESettingsSection(title: 'Connection', children: [ConnectionTile()]),
            ELayout.vSpace.xl,
            // Only a phone has a Lock Screen to remind from.
            if (defaultTargetPlatform == TargetPlatform.iOS) ...[
              ESettingsSection(
                title: 'Posture',
                children: [QuickDoNotificationsTile()],
              ),
              ELayout.vSpace.xl,
            ],
            ESettingsSection(
              title: 'Apple Health',
              children: [AppleHealthSyncTile(), HealthDataInventoryTile()],
            ),
            ELayout.vSpace.xl,
            ESettingsSection(
              title: 'Diagnostics',
              children: [CardioImportDebugTile(), SyncDebugTile()],
            ),
            ELayout.vSpace.xl,
            ESettingsSection(
              title: 'Debug log',
              children: [SizedBox(height: 360, child: EAppLogViewer())],
            ),
          ],
        ),
      ),
    );
  }
}
