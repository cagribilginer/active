import 'package:active/features/health/data/datasources/health_kit_datasource.dart';
import 'package:active/features/health/domain/repositories/health_repository.dart';

class HealthRepositoryImpl implements HealthRepository {
  final HealthKitDatasource _datasource;

  HealthRepositoryImpl({required HealthKitDatasource datasource})
      : _datasource = datasource;

  @override
  Future<bool> requestPermissions() => _datasource.requestPermissions();

  @override
  Future<int> getTodayStepCount() => _datasource.getTodayStepCount();
}
