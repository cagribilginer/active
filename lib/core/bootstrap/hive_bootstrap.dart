import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:active/features/ar_experience/data/models/cached_poi.dart';

/// Initialises Hive using the app-documents directory (via `hive_flutter`) and
/// registers every persistent adapter in one place.
///
/// Must be called after `WidgetsFlutterBinding.ensureInitialized()` and before
/// any service that expects Hive boxes to be openable.
///
/// ⚠️  Adapter typeIds must stay unique project-wide.  Current map:
///     • 1 → [CachedPoi]
///     • 2 → [PoiCacheMeta]
Future<void> initHive() async {
  await Hive.initFlutter();
  _safeRegister(1, () => CachedPoiAdapter());
  _safeRegister(2, () => PoiCacheMetaAdapter());
  debugPrint('[Hive] initialised');
}

void _safeRegister<T>(int typeId, TypeAdapter<T> Function() build) {
  if (Hive.isAdapterRegistered(typeId)) return;
  Hive.registerAdapter<T>(build());
}
