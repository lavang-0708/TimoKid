/// Dựng "máy cũ" có dữ liệu thật rồi đồng bộ lên Neon giả, để test khôi phục
/// kéo về một máy khác. Tên bé dùng "An" (không dùng tên thật).
library;

import 'package:drift/native.dart';
import 'package:timokid/core/database/app_database.dart';
import 'package:timokid/core/database/tables.dart';
import 'package:timokid/core/sync/session_store.dart';
import 'package:timokid/core/sync/sync_engine.dart';
import 'package:timokid/core/time/clock.dart';
import 'package:timokid/features/onboarding/onboarding_model.dart';
import 'package:timokid/features/onboarding/onboarding_service.dart';

import '../core/sync/fake_neon.dart';

/// Ghi dữ liệu mẫu vào [db] cho một bé đã xong mở đầu; trả id bé.
Future<String> seedChildData(
  AppDatabase db, {
  int attempts = 5,
  String name = 'An',
}) async {
  final childId = await db.ensureSeeded();
  await OnboardingService(db: db).completeOnboarding(
    childId: childId,
    profile: CharacterProfile.defaults().copyWith(name: name),
    eggSpecies: 'dog',
  );
  for (var i = 0; i < attempts; i++) {
    await db.attemptsDao.recordAttempt(
      childId: childId,
      formId: 'logic.age',
      strand: Strand.logic,
      level: 1,
      rung: 1,
      answerType: AnswerType.choice,
      correctFirstTry: i.isEven,
      attemptsCount: 1,
      durationMs: 1000 + i,
    );
  }
  await db.walletDao.addEntry(
    childId: childId,
    currency: Currency.xu,
    amount: 50,
    reason: 'answer_first_try',
  );
  await db.walletDao.addEntry(
    childId: childId,
    currency: Currency.xu,
    amount: -20,
    reason: 'purchase',
  );
  await db.walletDao.addEntry(
    childId: childId,
    currency: Currency.gem,
    amount: 3,
    reason: 'mastery',
  );
  await db.petsDao.insertPet(
    childId: childId,
    species: 'cat',
    xp: 7,
    stageSeen: 'newborn',
    hatched: true,
  );
  await db.inventoryDao.grant(
    childId: childId,
    itemId: 'head_hat',
    source: 'shop',
  );
  await db.settingsDao.setValue(
    childId: childId,
    key: 'kid_look',
    value: '{"hat":"head_hat"}',
  );
  return childId;
}

/// Đồng bộ [db] lên [neon] (như máy cũ đã chơi và đồng bộ), cộng thêm
/// một thư, một câu tự soạn và một cài đặt chung do bố tạo trên web.
Future<void> pushToServer(AppDatabase db, FakeNeon neon, String childId) async {
  final client = neon.signedInClient(MemorySessionStore());
  final r = await SyncEngine(
    db: db,
    client: client,
    extraTables: true,
    customQuestions: true,
    nowUtc: () => DateTime.utc(2026, 12, 3, 14, 46),
  ).syncOnce();
  if (!r.ok) throw StateError('đồng bộ máy cũ lỗi: ${r.message}');
  neon.table('messages')['m1'] = {
    'id': 'm1',
    'child_id': childId,
    'body': 'Con giỏi lắm',
    'gift_xu': 10,
    'gift_gem': 0,
    'gift_item_id': null,
    'opened_at': null,
    'claimed_at': null,
    'created_at': '2026-12-01T10:00:00+00:00',
    'updated_at': '2026-12-01T10:00:00+00:00',
  };
  neon.table('custom_questions')['q1'] = {
    'id': 'q1',
    'child_id': null,
    'strand': 'arith',
    'rung': 1,
    'grade': 2,
    'text_vi': '2 + 3 = ?',
    'text_en': null,
    'answer': '5',
    'choices': null,
    'explanation_vi': '',
    'active': true,
    'created_at': '2026-12-01T10:00:00+00:00',
    'updated_at': '2026-12-01T10:00:00+00:00',
  };
  neon.table('settings')['fam1'] = {
    'id': 'fam1',
    'child_id': null,
    'key': 'parent_bonus',
    'value': 5,
    'created_at': '2026-12-01T10:00:00+00:00',
    'updated_at': '2026-12-01T10:00:00+00:00',
  };
  // Thời điểm đồng bộ cuối trên server (thật, UTC).
  neon.table('children')[childId]!['last_synced_at'] = '2026-12-03T14:46:00Z';
}

/// Máy cũ hoàn chỉnh: DB riêng + dữ liệu + đã đồng bộ. Trả id bé.
Future<String> seedServerChild(
  FakeNeon neon, {
  int attempts = 5,
  String name = 'An',
}) async {
  final old = AppDatabase(
    executor: NativeDatabase.memory(),
    clock: FakeClock(DateTime.utc(2026, 11, 28, 15)),
  );
  try {
    final id = await seedChildData(old, attempts: attempts, name: name);
    await pushToServer(old, neon, id);
    return id;
  } finally {
    await old.close();
  }
}
