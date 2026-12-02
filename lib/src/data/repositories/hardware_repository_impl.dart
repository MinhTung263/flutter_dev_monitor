import '../../domain/entities/hardware_snapshot.dart';
import '../../domain/repositories/hardware_repository.dart';
import '../datasources/hardware_datasource.dart';

class HardwareRepositoryImpl implements HardwareRepository {
  final HardwareDatasource _datasource;

  HardwareRepositoryImpl(this._datasource);

  @override
  Future<HardwareSnapshot?> fetchSnapshot() => _datasource.fetch();

  @override
  Future<int?> fetchProcessUptimeMs() => _datasource.fetchProcessUptimeMs();

  @override
  Future<int?> measurePing() => _datasource.measurePing();

  @override
  Future<String> fetchDeviceModel({bool allowNetwork = false}) =>
      _datasource.fetchDeviceModel(allowNetwork: allowNetwork);
}
