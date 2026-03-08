/// Enum for UI density levels
enum UiDensityLevel {
  minimal('minimal'),
  compact('compact'),
  normal('normal'),
  expanded('expanded');

  final String value;
  const UiDensityLevel(this.value);
}

/// Represents UI density configuration
class UiDensityEntity {
  final UiDensityLevel level;
  final double iconSize;
  final double textScaleFactor;
  final double spacingFactor;
  final bool showDetailedInfo;
  final int maxItemsPerScreen;
  final DateTime timestamp;

  UiDensityEntity({
    required this.level,
    required this.iconSize,
    required this.textScaleFactor,
    required this.spacingFactor,
    required this.showDetailedInfo,
    required this.maxItemsPerScreen,
    required this.timestamp,
  });
}
