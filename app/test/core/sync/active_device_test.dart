/// Một máy đang dùng mỗi tài khoản: dấu `active_device` ghi lúc đăng nhập,
/// máy khác thấy dấu mới hơn thì gửi nốt dữ liệu rồi báo đăng xuất.
library;

import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timokid/core/database/app_database.dart';
import 'package:timokid/core/sync/active_device.dart';
import 'package:timokid/core/sync/neon_client.dart';
import 'package:timokid/core/sync/session_store.dart';
import 'package:timokid/core/sync/sync_engine.dart';
import 'package:timokid/core/time/clock.dart';

import '../../helpers/restore_fixture.dart';
import 'fake_neon.dart';

void main() {
  late FakeNeon neon;
  late AppDatabase db;
  late NeonClient client;
  var now = DateTime.utc(2026, 12, 4, 10);

  ActiveDevice dev() => ActiveDevice(db: db, client: client, nowUtc: () => now);
  SyncEngine engine() => SyncEngine(
    db: db,
    client: client,
    extraTables: true,
    customQuestions: false,
    nowUtc: () => now,
  );

  Map<String, Object?>? marker() {
    for (final r in neon.table('settings').values) {
      if (r['key'] == activeDeviceKey && r['child_id'] == null) return r;
    }
    return null;
  }

  void otherMarker(DateTime at, {String id = 'dev-B'}) {
    // Server chỉ có một dòng cho khóa này: ghi đè dòng đang có.
    neon.table('settings').removeWhere((_, r) => r['key'] == activeDeviceKey);
    neon.table('settings')['am'] = {
      'id': 'am',
      'child_id': null,
      'key': activeDeviceKey,
      'value': {'device_id': id, 'at': at.toIso8601String()},
      'created_at': at.toIso8601String(),
      'updated_at': at.toIso8601String(),
    };
  }

  setUp(() async {
    now = DateTime.utc(2026, 12, 4, 10);
    neon = FakeNeon();
    db = AppDatabase(
      executor: NativeDatabase.memory(),
      clock: FakeClock(DateTime.utc(2026, 12, 4, 15)),
    );
    addTearDown(db.close);
    await db.ensureSeeded();
    client = neon.signedInClient(MemorySessionStore());
  });

  test(
    'đăng nhập ghi dấu máy; đăng nhập lại ghi đè, không tạo dòng thứ hai',
    () async {
      await dev().markLogin();
      final id = await dev().deviceId();
      expect((marker()!['value'] as Map)['device_id'], id);
      expect(neon.table('settings').length, 1);
      expect(await dev().loginAt(), now);
      now = now.add(const Duration(hours: 1));
      await dev().markLogin();
      expect(neon.table('settings').length, 1);
      expect((marker()!['value'] as Map)['at'], now.toIso8601String());
    },
  );

  test('dấu của máy khác mới hơn: gửi nốt dữ liệu rồi báo takenOver', () async {
    await dev().markLogin(); // máy này đăng nhập 10:00
    final cid = await seedChildData(db, attempts: 3);
    otherMarker(now.add(const Duration(minutes: 5)));
    final r = await engine().syncOnce();
    expect(r.outcome, SyncOutcome.takenOver);
    expect(neon.table('attempts').length, 3); // đã gửi nốt
    expect(neon.table('children').containsKey(cid), isTrue);
  });

  test('dấu của chính máy này: không có gì xảy ra', () async {
    await dev().markLogin();
    final r = await engine().syncOnce();
    expect(r.ok, isTrue);
  });

  test(
    'dấu của máy khác CŨ hơn lần đăng nhập: chiếm lại dấu, không bị đá',
    () async {
      otherMarker(now.subtract(const Duration(days: 1)));
      await db.settingsDao.setValue(
        key: loginAtKey,
        value: jsonEncode(now.toIso8601String()),
      );
      final r = await engine().syncOnce();
      expect(r.ok, isTrue);
      expect((marker()!['value'] as Map)['device_id'], await dev().deviceId());
    },
  );

  test('phiên có từ trước bản này (chưa có giờ đăng nhập): không bị đá, ghi dấu mình', () async {
    otherMarker(now.subtract(const Duration(days: 3)));
    expect(await dev().loginAt(), isNull);
    final r = await engine().syncOnce();
    expect(r.ok, isTrue);
    expect(await dev().loginAt(), now);
    expect((marker()!['value'] as Map)['device_id'], await dev().deviceId());
    // nhưng dấu mới hơn thời điểm đó thì vẫn bị đá
    otherMarker(now.add(const Duration(minutes: 1)));
    expect((await engine().syncOnce()).outcome, SyncOutcome.takenOver);
  });

  test('dấu active_device không được tải về máy', () async {
    await dev().markLogin();
    otherMarker(now.subtract(const Duration(days: 1)), id: 'dev-B');
    await engine().syncOnce();
    final n = await db
        .customSelect(
          "SELECT COUNT(*) AS n FROM settings WHERE key = '$activeDeviceKey'",
        )
        .getSingle();
    expect(n.read<int>('n'), 0);
  });
}
