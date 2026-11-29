import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/features/settings/apple_health_sync_tile.dart';
import 'package:workouts/features/settings/connection_tile.dart';
import 'package:workouts/features/settings/debug_tiles.dart';
import 'package:workouts/features/settings/health_data_inventory_screen.dart';

class const SettingsScreen() extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: const EAppHeader(
        title: 'Settings',
        automaticallyImplyLeading: false,
        leading: ESyncPhaseIcon(),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: ELayout.pagePadding.plusBottomInset(context),
          children: [
            ESettingsSection(title: 'Connection', children: [ConnectionTile()]),
            ELayout.vSpace.xl,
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
