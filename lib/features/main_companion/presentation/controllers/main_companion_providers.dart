import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Controls whether the map overlay is shown.
final mapVisibleProvider = StateProvider<bool>((ref) => false);

/// Controls whether the AR session is running.
final arActiveProvider = StateProvider<bool>((ref) => false);
