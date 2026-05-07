import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/features/navigation/data/models/safe_navigate_response.dart';

/// Holds the most recent safety-scored route data surfaced from an AI response.
/// Null means no route is currently being displayed.
/// Set by the message controller when [CompanionResponseEntity.routeData] is present.
/// Cleared when the user dismisses the SafeRouteCard.
final safeRouteDataProvider = StateProvider<SafeNavigateResponse?>((ref) => null);
