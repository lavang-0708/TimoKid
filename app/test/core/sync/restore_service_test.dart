/// Khôi phục từ server: bé chính, thay dữ liệu máy, mốc tải về, không gửi
/// trùng, hoàn tác khi lỗi. Dùng Neon giả, tên bé "An".
library;

import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timokid/core/database/app_database.dart';
import 'package:timokid/core/database/tables.dart';
import 'package:timokid/core/sync/neon_client.dart';
import 'package:timokid/core/sync/restore_service.dart';
import 'package:timokid/core/sync/session_store.dart';
import 'package:timokid/core/sync/sync_engine.dart';
import 'package:timokid/core/time/clock.dart';
import 'package:timokid/features/onboarding/onboarding_service.dart';

import '../../helpers/restore_fixture.dart';
import 'fake_neon.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late FakeNeon neon;
  late AppDatabase db;
  late NeonClient client;

  RestoreService svc({int pageSize = 1000}) => RestoreService(
    db: db,
    client: client,
    extraTables: true,
    customQuestions: true,
    pageSize: pageSize,
  );

  Future<int> count(String table, [String where = '']) async =>
      (await db
              .customSelect('SELECT COUNT(*) AS n FROM $table $where')
              .getSingle())
          .read<int>('n');

  setUp(() async {
    neon = FakeNeon();
    db = AppDatabase(
      executor: NativeDatabase.memory(),
      clock: FakeClock(DateTime.utc(2026, 12, 3, 15)),
    );
    addTearDown(db.close);
    await db.ensureSeeded(); // máy mới cài: một bé trống, chưa mở đầu
    client = neon.signedInClient(MemorySessionStore());
  });

  test(
    'liệt kê bé: chọn bé nhiều bài làm nhất, đếm bằng count=exact',
    () async {
      final a = await seedServerChild(neon, attempts: 5, name: 'An');
      final b = await seedServerChild(neon, attempts: 12, name: 'Binh');
      // bé đã xóa không hiện
      final c = await seedServerChild(neon, attempts: 30, name: 'Chi');
      neon.table('children')[c]!['deleted_at'] = '2026-12-02T00:00:00+00:00';
      final list = await svc().listServerChildren();
      expect([for (final x in list) x.id], [b, a]);
      expect(list.first.attempts, 12);
      expect(list.first.name, 'Binh');
      expect(list.first.lastSyncedAt, isNotNull);
      expect(
        neon.log.any((l) => l.table == 'attempts' && l.prefer == 'count=exact'),
        isTrue,
      );
    },
  );

  test('máy mới + server có bé: khôi phục đủ mọi bảng, synced = 1, '
      'sync tiếp theo không gửi/trùng gì', () async {
    final sid = await seedServerChild(neon);
    final serverCounts = {
      for (final e in neon.tables.entries) e.key: e.value.length,
    };
    final before = neon.log.length;

    expect(await svc(pageSize: 2).autoRestore(), RestoreOutcome.restored);

    final kids = await db.childrenDao.getAllChildren();
    expect([for (final k in kids) k.id], [sid]);
    expect(kids.single.name, 'An');
    expect(await db.activeChildId(), sid);
    expect(await OnboardingService(db: db).isCompleted(), isTrue);
    expect((await OnboardingService(db: db).loadProfile(sid))?.name, 'An');
    expect(await count('attempts'), 5);
    expect(await db.walletDao.balance(childId: sid, currency: Currency.xu), 30);
    expect(await db.walletDao.balance(childId: sid, currency: Currency.gem), 3);
    expect((await db.petsDao.getActive(sid))?.species, 'dog');
    final cat = await db.petsDao.getBySpecies(sid, 'cat');
    expect(cat?.xp, 7);
    expect(cat?.hatched, isTrue);
    expect(await db.inventoryDao.has(sid, 'head_hat'), isTrue);
    expect(
      await db.settingsDao.getValue(childId: sid, key: 'kid_look'),
      '{"hat":"head_hat"}',
    );
    expect(await db.settingsDao.getValue(key: 'parent_bonus'), '5');
    expect(await count('messages'), 1);
    expect(await count('custom_questions'), 1);
    expect(await count('skill_progress'), 5);

    // Mọi dòng đã đồng bộ.
    for (final t in [
      'children',
      'attempts',
      'wallet_ledger',
      'skill_progress',
      'inventory',
      'pets',
      'settings',
    ]) {
      expect(
        await count(
          t,
          t == 'settings'
              ? 'WHERE synced = 0 AND child_id IS NOT NULL'
              : 'WHERE synced = 0',
        ),
        0,
        reason: t,
      );
    }
    // Lượt đồng bộ thường: không POST gì, không đổi số dòng.
    final r = await SyncEngine(
      db: db,
      client: client,
      extraTables: true,
      customQuestions: true,
    ).syncOnce();
    expect(r.ok, isTrue);
    expect(r.totalPushed, 0);
    expect(
      neon.log
          .skip(before)
          .where((l) => l.method == 'POST' && !l.table.startsWith('rpc/')),
      isEmpty,
    );
    expect(await count('attempts'), 5);
    expect(await count('messages'), 1);
    expect(await count('settings', "WHERE key = 'parent_bonus'"), 1);
    for (final e in serverCounts.entries) {
      expect(neon.table(e.key).length, e.value, reason: e.key);
    }
  });

  test('server không có bé: none (mở đầu); bé trống bị bỏ qua', () async {
    expect(await svc().autoRestore(), RestoreOutcome.none);
    final localId = (await db.childrenDao.getFirstChild())!.id;
    // bé trống của chính máy này đã lên server (đồng bộ trước đó)
    await SyncEngine(db: db, client: client).syncOnce();
    expect(neon.table('children').containsKey(localId), isTrue);
    expect(await svc().autoRestore(), RestoreOutcome.none);
    expect((await db.childrenDao.getFirstChild())!.id, localId);
  });

  test('máy đã giữ đúng bé chính: không xóa gì', () async {
    final sid = await seedServerChild(neon);
    await svc().restoreChild(sid);
    // thêm tiến độ chưa gửi
    await db.attemptsDao.recordAttempt(
      childId: sid,
      formId: 'logic.age',
      strand: Strand.logic,
      level: 1,
      rung: 1,
      answerType: AnswerType.choice,
      correctFirstTry: true,
      attemptsCount: 1,
      durationMs: 5,
    );
    expect(await svc().autoRestore(), RestoreOutcome.sameChild);
    expect(await count('attempts'), 6);
    expect(await count('attempts', 'WHERE synced = 0'), 1);
  });

  test(
    'máy có bé khác (đã mở đầu, trống): thay bằng bé chính server',
    () async {
      final sid = await seedServerChild(neon, attempts: 8);
      await db.settingsDao.setValue(
        key: OnboardingService.onboardingCompletedKey,
        value: 'true',
      );
      final other = (await db.childrenDao.getFirstChild())!.id;
      expect(await svc().autoRestore(), RestoreOutcome.restored);
      expect(await db.childrenDao.getChild(other), isNull);
      expect(await db.activeChildId(), sid);
      expect(await count('attempts'), 8);
    },
  );

  test('lỗi giữa chừng: hoàn tác, dữ liệu máy giữ nguyên', () async {
    final sid = await seedServerChild(neon);
    final local = (await db.childrenDao.getFirstChild())!.id;
    neon.forceStatus = (req) =>
        req.url.path.endsWith('/wallet_ledger') ? 500 : null;
    await expectLater(
      svc().restoreChild(sid),
      throwsA(isA<RestoreException>()),
    );
    expect(
      [for (final k in await db.childrenDao.getAllChildren()) k.id],
      [local],
    );
    expect(await count('attempts'), 0);
    neon.forceStatus = null;
    neon.dropRequest = (req) => req.url.path.endsWith('/pets');
    await expectLater(
      svc().restoreChild(sid),
      throwsA(
        isA<RestoreException>().having((e) => e.offline, 'offline', isTrue),
      ),
    );
    expect((await db.childrenDao.getFirstChild())!.id, local);
  });

  test('lỗi ghi vào DB: giao dịch hoàn tác', () async {
    final sid = await seedServerChild(neon);
    final local = (await db.childrenDao.getFirstChild())!.id;
    // dòng settings hỏng (thiếu id) bị bỏ qua; ép lỗi ghi bằng trigger
    await db.customStatement(
      'CREATE TRIGGER boom BEFORE INSERT ON pets BEGIN '
      "SELECT RAISE(ABORT, 'boom'); END;",
    );
    await expectLater(
      svc().restoreChild(sid),
      throwsA(isA<RestoreException>()),
    );
    expect((await db.childrenDao.getFirstChild())!.id, local);
    expect(await count('attempts'), 0);
    expect(await count('attempts', ''), 0);
    // append-only trigger còn nguyên sau khi hoàn tác
    await db.attemptsDao.recordAttempt(
      childId: local,
      formId: 'logic.age',
      strand: Strand.logic,
      level: 1,
      rung: 1,
      answerType: AnswerType.choice,
      correctFirstTry: true,
      attemptsCount: 1,
      durationMs: 1,
    );
    await expectLater(
      db.customStatement('DELETE FROM attempts'),
      throwsA(anything),
    );
    expect(jsonEncode(await count('attempts')), '1');
  });
}
