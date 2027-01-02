import 'dart:convert';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:powersync/powersync.dart';
import 'package:workouts/models/cardio_route_point.dart';
import 'package:workouts/services/backend/service_urls.dart';
import 'package:workouts/services/backend/workouts_sync_hooks.dart';
import 'package:workouts/services/repositories/server_cardio_workouts.dart';
import 'package:workouts/services/repositories/stored_workout_route.dart';

const _tokenSigner = SyncTokenSigner(secret: 'shh', appName: 'workouts');

/// The role each request's token names, by method and path.
class _RequestRoles() {
  final Map<String, Object?> byRequest = {};

  late final http.Client httpClient = MockClient((request) async {
    final String? token = request.headers['authorization']?.split('Bearer ')[1];
    byRequest['${request.method} ${request.url.path}'] = token == null
        ? null
        : (jsonDecode(
            utf8.decode(
              base64Url.decode(base64Url.normalize(token.split('.')[1])),
            ),
          ) as Map)['role'];
    // The first POST of a row that exists, as after a reinstall.
    final isFirstUpsert =
        request.method == 'POST' &&
        request.url.path == '/cardio_workouts' &&
        !byRequest.containsKey('DELETE /cardio_workouts');
    return isFirstUpsert
        ? http.Response('{"code":"23505"}', 409)
        : http.Response('[]', 200);
  });
}

void main() {
  test('reading and storing routes, and listing workouts, sign in', () async {
    final requestRoles = _RequestRoles();
    final container = ProviderContainer(
      overrides: [
        postgrestUrlProvider.overrideWithValue('http://server'),
        postgrestClientProvider.overrideWithValue(
          PostgrestClient(
            token: _tokenSigner.sign,
            httpClient: requestRoles.httpClient,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    final storedRoute = container.read(storedWorkoutRouteProvider);
    await storedRoute.replace('walk', [
      for (final pointIndex in [0, 1])
        CardioRoutePoint(
          id: 'point-$pointIndex',
          workoutId: 'walk',
          pointIndex: pointIndex,
          latitude: 30,
          longitude: -97,
        ),
    ]);
    await storedRoute.pointsFor('walk');
    await ServerCardioWorkouts(
      postgrestUrl: 'http://server',
      postgrestClient: container.read(postgrestClientProvider),
    ).idsIfReachable();

    expect(requestRoles.byRequest, {
      'POST /cardio_route_points': 'workouts_with_token',
      'DELETE /cardio_route_points': 'workouts_with_token',
      'GET /cardio_route_points': 'workouts_with_token',
      'GET /cardio_workouts': 'workouts_with_token',
    });
  });

  test(
    'replacing a workout the server has under another id signs in',
    () async {
      final requestRoles = _RequestRoles();
      await PostgrestCrudUploader(
        postgrestUrl: 'http://server',
        tokenSigner: _tokenSigner,
        conflictResolver: const WorkoutsConflictResolver(),
      ).upload(
        CrudEntry(1, UpdateType.put, 'cardio_workouts', 'new-id', null, {
          'external_workout_id': 'health-walk',
        }),
        requestRoles.httpClient,
      );

      expect(requestRoles.byRequest, {
        'POST /cardio_workouts': 'workouts_with_token',
        'DELETE /cardio_workouts': 'workouts_with_token',
      });
    },
  );
}
