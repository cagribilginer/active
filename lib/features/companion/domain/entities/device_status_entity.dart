/// Snapshot of device sensor values needed to populate [PhysicalModel].
///
/// Produced by [DeviceStatusNotifier] and consumed by [AIAgentRepository] to
/// assemble the [ContextPacketModel] that is sent to the FastAPI backend.
class DeviceStatusData {
  const DeviceStatusData({
    required this.batteryLevel,
    required this.timeOfDay,
    required this.stepCount,
  });

  /// Battery charge as a fraction 0.0 (empty) → 1.0 (full).
  ///
  /// Maps directly to [PhysicalModel.batteryLevel].
  final double batteryLevel;

  /// Current local time in HH:MM 24-hour format, e.g. "14:05".
  ///
  /// Maps directly to [PhysicalModel.timeOfDay].
  final String timeOfDay;

  /// Today's cumulative step count from HealthKit / Health Connect.
  ///
  /// Maps directly to [PhysicalModel.stepCount].
  final int stepCount;

  @override
  String toString() =>
      'DeviceStatusData('
      'battery: ${(batteryLevel * 100).toStringAsFixed(0)}%, '
      'time: $timeOfDay, '
      'steps: $stepCount)';
}
