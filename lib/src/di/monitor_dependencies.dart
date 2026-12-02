import '../data/datasources/hardware_datasource.dart';
import '../data/datasources/overlay_storage_datasource.dart';
import '../data/repositories/hardware_repository_impl.dart';
import '../data/repositories/overlay_storage_repository_impl.dart';
import '../domain/repositories/hardware_repository.dart';
import '../domain/repositories/overlay_storage_repository.dart';

/// Composition root: nơi DUY NHẤT nối interface của domain với bản cài đặt
/// ở tầng data. Presentation chỉ lấy repository từ đây (không import data).
///
/// Test có thể thay bằng bản giả TRƯỚC khi controller được tạo:
/// ```dart
/// MonitorDependencies.hardwareRepository = FakeHardwareRepository();
/// ```
abstract final class MonitorDependencies {
  static HardwareRepository hardwareRepository = HardwareRepositoryImpl(
    HardwareDatasource(),
  );

  static OverlayStorageRepository overlayStorageRepository =
      OverlayStorageRepositoryImpl(OverlayStorageDatasource());
}
