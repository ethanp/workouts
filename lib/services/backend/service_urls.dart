import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Per-service URL providers derived from ethan_sync's [backendEndpointsProvider].
///
/// PowerSync, PostgREST, and the LLM proxy come from shared endpoints. The tile
/// proxy and the Health app's PostgREST stay on [BackendEndpoints.urlFor].
/// Requests to the app's own PostgREST go through [postgrestClientProvider],
/// which signs them in.

const _tileProxyPort = 3004;

/// The `postgrest_port` of `Flutter/health/db/infra.yaml`.
const _healthPostgrestPort = 3009;

final powersyncUrlProvider = Provider<String>(
  (ref) => ref.watch(backendEndpointsProvider).powersyncUrl,
);

final postgrestUrlProvider = Provider<String>(
  (ref) => ref.watch(backendEndpointsProvider).postgrestUrl,
);

final llmProxyUrlProvider = Provider<String>(
  (ref) => ref.watch(backendEndpointsProvider).llmProxyUrl,
);

final tileProxyUrlProvider = Provider<String>(
  (ref) => ref.watch(backendEndpointsProvider).urlFor(_tileProxyPort),
);

final healthPostgrestUrlProvider = Provider<String>(
  (ref) => ref.watch(backendEndpointsProvider).urlFor(_healthPostgrestPort),
);
