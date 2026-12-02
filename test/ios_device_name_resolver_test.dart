import 'package:flutter_dev_monitor/src/data/datasources/ios_device_name_resolver.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(IosDeviceNameResolver.resetForTest);

  test('simulator: dùng tên Xcode đặt sẵn, không gọi mạng', () async {
    var called = false;
    final name = await IosDeviceNameResolver.resolve(
      machine: 'arm64',
      simulatorName: 'iPad Pro 13-inch (M5)',
      simulatorModel: 'iPad17,3',
      allowNetwork: true,
      onlineLookup: (_) async {
        called = true;
        return null;
      },
    );
    expect(name, 'iPad Pro 13-inch (M5) (Simulator)');
    expect(called, isFalse);
  });

  test('lúc khởi động (không cho dùng mạng): chỉ tra bảng có sẵn', () async {
    var called = false;
    final name = await IosDeviceNameResolver.resolve(
      machine: 'iPhone18,1',
      onlineLookup: (_) async {
        called = true;
        return 'x';
      },
    );
    expect(name, 'iPhone 17 Pro');
    expect(called, isFalse);
  });

  test('máy mới chưa có trong bảng: tự lấy tên online', () async {
    final name = await IosDeviceNameResolver.resolve(
      machine: 'iPhone19,1',
      allowNetwork: true,
      onlineLookup: (code) async =>
          code == 'iPhone19,1' ? 'iPhone 18 Pro' : null,
    );
    expect(name, 'iPhone 18 Pro');
  });

  test('mỗi mã máy chỉ tra online một lần mỗi phiên', () async {
    var calls = 0;
    Future<String?> lookup(String _) async {
      calls++;
      return 'iPhone 18 Pro';
    }

    await IosDeviceNameResolver.resolve(
      machine: 'iPhone19,1',
      allowNetwork: true,
      onlineLookup: lookup,
    );
    await IosDeviceNameResolver.resolve(
      machine: 'iPhone19,1',
      allowNetwork: true,
      onlineLookup: lookup,
    );
    expect(calls, 1);
  });

  test('mất mạng: dùng bảng dự phòng, rồi tới họ máy + mã', () async {
    Future<String?> offline(String _) async => throw Exception('offline');
    expect(
      await IosDeviceNameResolver.resolve(
        machine: 'iPhone18,3',
        allowNetwork: true,
        onlineLookup: offline,
      ),
      'iPhone 17',
    );
    expect(
      await IosDeviceNameResolver.resolve(
        machine: 'iPhone19,9',
        allowNetwork: true,
        onlineLookup: offline,
      ),
      'iPhone (iPhone19,9)',
    );
  });

  test('simulator iOS cũ (không có biến môi trường)', () async {
    final name = await IosDeviceNameResolver.resolve(machine: 'arm64');
    expect(name, 'iPhone Simulator');
  });
}
