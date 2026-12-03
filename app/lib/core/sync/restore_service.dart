/// Khôi phục dữ liệu từ máy chủ (cài lại app / đổi máy).
///
/// Bộ đồng bộ chỉ GỬI tiến độ lên server. Cài lại app thì DB trên máy
/// trống, mở đầu tạo bé MỚI và tiến độ cũ (vẫn còn trên server) như bị
/// mất. Dịch vụ này kéo toàn bộ dữ liệu của MỘT bé từ server về máy:
///
/// - [listServerChildren]: bé của gia đình đang đăng nhập (chưa xóa) kèm
///   tóm tắt (tên, lớp, số câu đã làm, lần đồng bộ cuối) để chọn.
/// - [restoreChild]: tải HẾT các bảng của bé (children, daily_sets,
///   attempts, wallet_ledger, skill_progress, review_queue, settings,
///   inventory, pets, arena_attempts, messages) + cài đặt chung và câu hỏi
///   tự soạn, rồi trong MỘT giao dịch Drift xóa dữ liệu bé cũ trên máy và
///   ghi dữ liệu mới (cột server → cột máy, ngược lại với `_specs()` của
///   [SyncEngine]). Mọi dòng `synced = 1`, mốc tải về được đặt để lượt đồng
///   bộ sau không tải/gửi trùng. Tải xong mới ghi nên lỗi mạng giữa chừng
///   không đụng tới dữ liệu máy; ghi lỗi thì giao dịch tự hoàn tác.
///
/// Không xóa gì trên server.
library;

import 'dart:convert';

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../../features/custom_questions/custom_question_service.dart';
import '../../features/onboarding/onboarding_service.dart';
import 'neon_client.dart';
import 'sync_config.dart';
import 'sync_engine.dart';

/// Một bé trên server, kèm tóm tắt để hiện trong danh sách khôi phục.
class ServerChild {
  const ServerChild({
    required this.id,
    required this.name,
    required this.grade,
    required this.attempts,
    this.createdAt,
    this.lastSyncedAt,
  });

  final String id;
  final String name;
  final int grade;

  /// Số câu đã làm (dòng `attempts`).
  final int attempts;
  final DateTime? createdAt;

  /// Lần đồng bộ cuối, giờ máy (đã `toLocal`).
  final DateTime? lastSyncedAt;
}

/// Lỗi khôi phục với thông điệp tiếng Việt cho người dùng.
class RestoreException implements Exception {
  RestoreException(this.message, {this.offline = false});

  final String message;
  final bool offline;

  @override
  String toString() => 'RestoreException($message)';
}

/// Kết quả [RestoreService.autoRestore].
enum RestoreOutcome { restored, sameChild, none }

/// Số dòng mỗi trang khi tải.
const int restorePageSize = 1000;

class RestoreService {
  RestoreService({
    required this.db,
    required this.client,
    bool? extraTables,
    bool? customQuestions,
    this.pageSize = restorePageSize,
  }) : extraTables = extraTables ?? syncExtraTablesEnabled,
       customQuestions = customQuestions ?? customQuestionsEnabled;

  final AppDatabase db;
  final NeonClient client;
  final bool extraTables;
  final bool customQuestions;
  final int pageSize;

  // ------------------------------------------------------------ danh sách

  /// Bé của gia đình (chưa xóa), nhiều bài làm nhất trước. Mặc định chỉ
  /// giữ bé đã có bài làm ([onlyWithData]): bé trống do cài lại rồi tạo bé
  /// mới không có gì để khôi phục.
  Future<List<ServerChild>> listServerChildren({
    bool onlyWithData = true,
  }) async {
    try {
      final res = await client.api(
        'GET',
        'children',
        query: {
          'select': 'id,name,grade,created_at,last_synced_at',
          'deleted_at': 'is.null',
          'order': 'created_at.asc',
        },
      );
      final out = <ServerChild>[];
      for (final r in _rows(res.body)) {
        final id = r['id'] as String?;
        if (id == null) continue;
        final n = await _countAttempts(id);
        if (onlyWithData && n == 0) continue;
        final last = r['last_synced_at'] as String?;
        final created = r['created_at'] as String?;
        out.add(
          ServerChild(
            id: id,
            name: _nonEmpty(r['name']) ?? 'Bé',
            grade: ((r['grade'] as num?)?.toInt() ?? 2).clamp(1, 5),
            attempts: n,
            createdAt: created == null
                ? null
                : DateTime.tryParse(created)?.toLocal(),
            lastSyncedAt: last == null
                ? null
                : DateTime.tryParse(last)?.toLocal(),
          ),
        );
      }
      // Nhiều bài làm nhất trước; bằng nhau thì đồng bộ gần nhất, rồi tạo
      // gần nhất.
      out.sort((a, b) {
        final c = b.attempts.compareTo(a.attempts);
        if (c != 0) return c;
        final x = a.lastSyncedAt?.millisecondsSinceEpoch ?? 0;
        final y = b.lastSyncedAt?.millisecondsSinceEpoch ?? 0;
        if (x != y) return y.compareTo(x);
        return (b.createdAt?.millisecondsSinceEpoch ?? 0).compareTo(
          a.createdAt?.millisecondsSinceEpoch ?? 0,
        );
      });
      return out;
    } on NeonException catch (e) {
      throw _friendly(e);
    }
  }

  /// Đếm `attempts` của bé bằng một yêu cầu 1 dòng + `Prefer: count=exact`
  /// (tổng nằm ở `Content-Range: 0-0/N`); không tải dữ liệu.
  Future<int> _countAttempts(String childId) async {
    final res = await client.api(
      'GET',
      'attempts',
      query: {'select': 'id', 'child_id': 'eq.$childId', 'limit': '1'},
      prefer: 'count=exact',
    );
    final range = res.headers['content-range'];
    final total = range == null ? null : int.tryParse(range.split('/').last);
    if (total != null) return total;
    final b = res.body;
    return b is List ? b.length : 0;
  }

  // ------------------------------------------------------------ tự động

  /// Máy mới cài: chưa xong mở đầu và chưa có bài làm nào.
  Future<bool> _isFreshLocal() async {
    final done = await db.settingsDao.getValue(
      key: OnboardingService.onboardingCompletedKey,
    );
    if (done != 'false') return false;
    return await _localCount('attempts') == 0;
  }

  Future<int> _localCount(String table, {String where = ''}) async =>
      (await db
              .customSelect('SELECT COUNT(*) AS n FROM $table $where')
              .getSingle())
          .read<int>('n');

  /// Gọi sau mỗi lần đăng nhập thành công; server là nguồn đúng của tài
  /// khoản. Chọn bé CHÍNH của server (nhiều bài làm nhất; hòa thì đồng bộ
  /// gần nhất, rồi tạo gần nhất):
  /// - server không có bé nào (máy mới cài thì không tính bé trống vừa tạo
  ///   trên máy): [RestoreOutcome.none], app vào mở đầu như thường;
  /// - máy đã giữ đúng bé đó: [RestoreOutcome.sameChild], KHÔNG xóa (người
  ///   dùng hết phiên rồi đăng nhập lại có thể còn tiến độ chưa gửi; đồng
  ///   bộ thường sẽ gửi/tải);
  /// - còn lại: khôi phục bé đó, thay hết dữ liệu trên máy.
  /// Không gửi gì lên server (đăng xuất mới là lúc gửi). Lỗi mạng/server thì
  /// ném [RestoreException], dữ liệu máy giữ nguyên.
  Future<RestoreOutcome> autoRestore() async {
    final fresh = await _isFreshLocal();
    final all = await listServerChildren(onlyWithData: false);
    final localIds = {
      for (final c in await db.childrenDao.getAllChildren()) c.id,
    };
    final candidates = fresh
        ? [
            for (final c in all)
              if (!localIds.contains(c.id)) c,
          ]
        : all;
    if (candidates.isEmpty) return RestoreOutcome.none;
    final main = candidates.first;
    if (localIds.contains(main.id)) return RestoreOutcome.sameChild;
    await restoreChild(main.id);
    return RestoreOutcome.restored;
  }

  // ------------------------------------------------------------ khôi phục

  /// Biến máy này thành đúng bé [serverChildId] trên server. Ném
  /// [RestoreException] (tiếng Việt) khi lỗi, dữ liệu máy giữ nguyên.
  Future<void> restoreChild(String serverChildId) async {
    final _Fetched data;
    try {
      data = await _fetchAll(serverChildId);
    } on NeonException catch (e) {
      throw _friendly(e);
    }
    try {
      await db.transaction(() => _apply(data));
    } on RestoreException {
      rethrow;
    } on Object {
      throw RestoreException(
        'Không ghi được dữ liệu khôi phục vào máy. Dữ liệu hiện tại vẫn được '
        'giữ nguyên, hãy thử lại.',
      );
    }
  }

  Future<_Fetched> _fetchAll(String id) async {
    final eq = {'child_id': 'eq.$id'};
    final childRows = await _all(
      'children',
      select: 'id,name,grade,created_at,updated_at',
      filter: {'id': 'eq.$id', 'deleted_at': 'is.null'},
    );
    if (childRows.isEmpty) {
      throw RestoreException('Không tìm thấy bé này trên máy chủ.');
    }
    final d = _Fetched(childRows.first);
    d.dailySets = await _all(
      'daily_sets',
      select: 'id,child_id,date,questions,stage_status,completed,completed_at,created_at,updated_at',
      filter: eq,
    );
    d.attempts = await _all(
      'attempts',
      select: 'id,child_id,form_id,strand,level,rung,answer_type,correct_first_try,attempts_count,duration_ms,is_review,daily_set_id,stage,question_seed,created_at',
      filter: eq,
    );
    d.wallet = await _all(
      'wallet_ledger',
      select: 'id,child_id,currency,amount,reason,ref_id,created_at',
      filter: eq,
    );
    d.skills = await _all(
      'skill_progress',
      select: 'id,child_id,scope,key,rung,mastered,mastered_at,window_started_at,created_at,updated_at',
      filter: eq,
    );
    d.reviews = await _all(
      'review_queue',
      select: 'id,child_id,form_id,rung,due_date,correct_streak,created_at,updated_at',
      filter: {...eq, 'deleted_at': 'is.null'},
    );
    const settingsSelect = 'id,child_id,key,value,created_at,updated_at';
    d.childSettings = await _all(
      'settings',
      select: settingsSelect,
      filter: eq,
    );
    d.familySettings = await _all(
      'settings',
      select: settingsSelect,
      filter: {'child_id': 'is.null'},
    );
    d.messages = await _all(
      'messages',
      select: 'id,child_id,body,gift_xu,gift_gem,gift_item_id,opened_at,claimed_at,created_at,updated_at',
      filter: eq,
    );
    if (extraTables) {
      d.inventory = await _all(
        'inventory',
        select: 'id,child_id,item_id,acquired_at,source,created_at,updated_at',
        filter: eq,
      );
      d.pets = await _all(
        'pets',
        select: 'id,child_id,species,xp,stage_seen,hatched,active,created_at,updated_at',
        filter: eq,
      );
      d.arena = await _all(
        'arena_attempts',
        select: 'id,child_id,date,mode,correct_count,score,medal,duration_sec,gems_awarded,created_at',
        filter: eq,
      );
    }
    if (customQuestions) {
      try {
        d.custom = await _all(
          'custom_questions',
          select: 'id,child_id,strand,rung,grade,text_vi,text_en,answer,choices,explanation_vi,active,created_at,updated_at',
        );
        d.customLoaded = true;
      } on NeonException catch (e) {
        // Bảng tùy chọn (chưa chạy migration 0003): bỏ qua lỗi riêng của
        // server, mạng/phiên hỏng thì dừng cả lượt như các bảng khác.
        if (e.kind == NeonErrorKind.network || e.kind == NeonErrorKind.auth) {
          rethrow;
        }
      }
    }
    return d;
  }

  /// Tải mọi dòng của [table] theo [filter], từng trang [pageSize] dòng.
  Future<List<Map<String, Object?>>> _all(
    String table, {
    required String select,
    Map<String, String> filter = const {},
  }) async {
    final out = <Map<String, Object?>>[];
    for (var offset = 0; ; offset += pageSize) {
      final res = await client.api(
        'GET',
        table,
        query: {
          'select': select,
          ...filter,
          'order': 'id.asc',
          'limit': '$pageSize',
          'offset': '$offset',
        },
      );
      final rows = _rows(res.body);
      out.addAll(rows);
      if (rows.length < pageSize) return out;
    }
  }

  static List<Map<String, Object?>> _rows(Object? body) => body is List
      ? [
          for (final r in body)
            if (r is Map) r.cast<String, Object?>(),
        ]
      : <Map<String, Object?>>[];

  // ------------------------------------------------------------ ghi vào DB

  Future<void> _apply(_Fetched d) async {
    final childRow = d.child;
    final childId = childRow['id']! as String;
    final childStamp = childRow['updated_at'] as String?;
    final createdStamp = (childRow['created_at'] as String?) ?? childStamp;
    if (childStamp == null || createdStamp == null) {
      throw RestoreException('Dữ liệu bé trên máy chủ không đủ để khôi phục.');
    }

    // Mốc tải về hiện có: chỉ nâng lên, không bao giờ hạ (hạ cũng vô hại
    // nhưng tải lại thừa).
    final oldMarks = {
      for (final k in [
        settingsMarkKey,
        messagesMarkKey,
        childrenMarkKey,
        customQuestionsMarkKey,
      ])
        k: await _mark(k),
    };

    await db.deleteAllChildData();

    await db
        .into(db.children)
        .insert(
          ChildrenCompanion.insert(
            id: childId,
            name: _nonEmpty(childRow['name']) ?? 'Bé',
            grade: Value(
              ((childRow['grade'] as num?)?.toInt() ?? 2).clamp(1, 5),
            ),
            createdAt: fromServerTime(createdStamp),
            updatedAt: fromServerTime(childStamp),
            synced: const Value(true),
          ),
        );

    await db.batch((b) {
      for (final r in d.dailySets) {
        final date = r['date'] as String?;
        final id = r['id'] as String?;
        final stamp = r['updated_at'] as String?;
        if (id == null || date == null || stamp == null) continue;
        b.insert(
          db.dailySets,
          DailySetsCompanion.insert(
            id: id,
            childId: childId,
            date: date,
            questions: jsonEncode(r['questions'] ?? <Object?>[]),
            stageStatus: jsonEncode(r['stage_status'] ?? <Object?>[]),
            completed: Value(r['completed'] as bool? ?? false),
            completedAt: Value(_dt(r['completed_at'])),
            createdAt: _dt(r['created_at']) ?? fromServerTime(stamp),
            updatedAt: fromServerTime(stamp),
            synced: const Value(true),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
      for (final r in d.attempts) {
        final id = r['id'] as String?;
        final created = _dt(r['created_at']);
        final form = r['form_id'] as String?;
        final strand = r['strand'] as String?;
        final answerType = r['answer_type'] as String?;
        final level = _int(r['level']);
        final rung = _int(r['rung']);
        final cft = r['correct_first_try'];
        final count = _int(r['attempts_count']);
        final dur = _int(r['duration_ms']);
        if (id == null ||
            created == null ||
            form == null ||
            strand == null ||
            answerType == null ||
            level == null ||
            rung == null ||
            cft is! bool ||
            count == null ||
            dur == null) {
          continue;
        }
        b.insert(
          db.attempts,
          AttemptsCompanion.insert(
            id: id,
            childId: childId,
            formId: form,
            strand: strand,
            level: level,
            rung: rung,
            answerType: answerType,
            correctFirstTry: cft,
            attemptsCount: count,
            durationMs: dur,
            isReview: Value(r['is_review'] as bool? ?? false),
            dailySetId: Value(r['daily_set_id'] as String?),
            stage: Value(_int(r['stage'])),
            questionSeed: Value(_int(r['question_seed'])),
            createdAt: created,
            updatedAt: created,
            synced: const Value(true),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
      for (final r in d.wallet) {
        final id = r['id'] as String?;
        final created = _dt(r['created_at']);
        final currency = r['currency'] as String?;
        final amount = _int(r['amount']);
        if (id == null ||
            created == null ||
            currency == null ||
            amount == null) {
          continue;
        }
        b.insert(
          db.walletLedger,
          WalletLedgerCompanion.insert(
            id: id,
            childId: childId,
            currency: currency,
            amount: amount,
            reason: '${r['reason'] ?? ''}',
            refId: Value(r['ref_id'] as String?),
            createdAt: created,
            updatedAt: created,
            synced: const Value(true),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
      for (final r in d.skills) {
        final id = r['id'] as String?;
        final scope = r['scope'] as String?;
        final key = r['key'] as String?;
        final stamp = r['updated_at'] as String?;
        if (id == null || scope == null || key == null || stamp == null) {
          continue;
        }
        b.insert(
          db.skillProgress,
          SkillProgressCompanion.insert(
            id: id,
            childId: childId,
            scope: scope,
            key: key,
            rung: Value(_int(r['rung'])),
            mastered: Value(r['mastered'] as bool? ?? false),
            masteredAt: Value(_dt(r['mastered_at'])),
            windowStartedAt: Value(_dt(r['window_started_at'])),
            createdAt: _dt(r['created_at']) ?? fromServerTime(stamp),
            updatedAt: fromServerTime(stamp),
            synced: const Value(true),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
      for (final r in d.reviews) {
        final id = r['id'] as String?;
        final form = r['form_id'] as String?;
        final rung = _int(r['rung']);
        final due = _dt(r['due_date']);
        final stamp = r['updated_at'] as String?;
        if (id == null ||
            form == null ||
            rung == null ||
            due == null ||
            stamp == null) {
          continue;
        }
        b.insert(
          db.reviewQueue,
          ReviewQueueCompanion.insert(
            id: id,
            childId: childId,
            formId: form,
            rung: rung,
            dueDate: due,
            correctStreak: Value(_int(r['correct_streak']) ?? 0),
            createdAt: _dt(r['created_at']) ?? fromServerTime(stamp),
            updatedAt: fromServerTime(stamp),
            synced: const Value(true),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
      for (final r in d.inventory) {
        final id = r['id'] as String?;
        final item = r['item_id'] as String?;
        final stamp = r['updated_at'] as String?;
        if (id == null || item == null || stamp == null) continue;
        b.insert(
          db.inventory,
          InventoryCompanion.insert(
            id: id,
            childId: childId,
            itemId: item,
            acquiredAt: _dt(r['acquired_at']) ?? fromServerTime(stamp),
            source: '${r['source'] ?? 'shop'}',
            createdAt: _dt(r['created_at']) ?? fromServerTime(stamp),
            updatedAt: fromServerTime(stamp),
            synced: const Value(true),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
      for (final r in d.pets) {
        final id = r['id'] as String?;
        final species = r['species'] as String?;
        final stamp = r['updated_at'] as String?;
        if (id == null || species == null || stamp == null) continue;
        b.insert(
          db.pets,
          PetsCompanion.insert(
            id: id,
            childId: childId,
            species: species,
            xp: Value(_int(r['xp']) ?? 0),
            stageSeen: Value('${r['stage_seen'] ?? 'egg'}'),
            hatched: Value(r['hatched'] as bool? ?? false),
            active: Value(r['active'] as bool? ?? false),
            createdAt: _dt(r['created_at']) ?? fromServerTime(stamp),
            updatedAt: fromServerTime(stamp),
            synced: const Value(true),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
      for (final r in d.arena) {
        final id = r['id'] as String?;
        final date = r['date'] as String?;
        final created = _dt(r['created_at']);
        final correct = _int(r['correct_count']);
        final score = _int(r['score']);
        final medal = r['medal'] as String?;
        final dur = _int(r['duration_sec']);
        if (id == null ||
            date == null ||
            created == null ||
            correct == null ||
            score == null ||
            medal == null ||
            dur == null) {
          continue;
        }
        b.insert(
          db.arenaAttempts,
          ArenaAttemptsCompanion.insert(
            id: id,
            childId: childId,
            date: date,
            mode: Value('${r['mode'] ?? 'heat'}'),
            correctCount: correct,
            score: score,
            medal: medal,
            durationSec: dur,
            gemsAwarded: Value(_int(r['gems_awarded']) ?? 0),
            createdAt: created,
            updatedAt: created,
            synced: const Value(true),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
      for (final r in d.messages) {
        final id = r['id'] as String?;
        final stamp = r['updated_at'] as String?;
        if (id == null || stamp == null) continue;
        b.insert(
          db.messages,
          MessagesCompanion.insert(
            id: id,
            childId: childId,
            body: '${r['body'] ?? ''}',
            giftXu: Value(_int(r['gift_xu']) ?? 0),
            giftGem: Value(_int(r['gift_gem']) ?? 0),
            giftItemId: Value(r['gift_item_id'] as String?),
            openedAt: Value(_dt(r['opened_at'])),
            claimedAt: Value(_dt(r['claimed_at'])),
            createdAt: _dt(r['created_at']) ?? fromServerTime(stamp),
            updatedAt: fromServerTime(stamp),
            synced: const Value(true),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
      for (final r in d.custom) {
        final row = customQuestionFromServer(r, fromServerTime);
        if (row != null) {
          b.insert(db.customQuestions, row, mode: InsertMode.insertOrReplace);
        }
      }
    });

    // Cài đặt của bé (hồ sơ nhân vật, kiểu dáng, cờ...): khóa chỉ-trên-máy
    // không bao giờ lấy từ server.
    final settingStamps = <Map<String, Object?>>[];
    for (final r in d.childSettings) {
      if (await _putSetting(r, childId)) settingStamps.add(r);
    }
    // Cài đặt chung (mức thưởng của bố...): server thắng, thay dòng cùng khóa.
    for (final r in d.familySettings) {
      if (await _putSetting(r, null)) settingStamps.add(r);
    }

    // Trạng thái chỉ có trên máy: bé đang chơi và đã xong mở đầu (bé đã có
    // bài làm thì chắc chắn đã qua mở đầu), nên app vào thẳng Phòng.
    await db.setActiveChild(childId);
    await db.settingsDao.setValue(
      key: OnboardingService.onboardingCompletedKey,
      value: 'true',
    );

    // Mốc tải về: các dòng vừa ghi đã là bản mới nhất của server.
    Future<void> raise(String key, Iterable<Map<String, Object?>> rows) async {
      final next = _maxStamp(rows, oldMarks[key]);
      if (next != null && next != oldMarks[key]) {
        await db.settingsDao.setValue(key: key, value: jsonEncode(next));
      }
    }

    await raise(settingsMarkKey, settingStamps);
    await raise(childrenMarkKey, [childRow]);
    await raise(messagesMarkKey, d.messages);
    if (d.customLoaded) await raise(customQuestionsMarkKey, d.custom);
  }

  /// Ghi một dòng `settings` của server (đã đánh dấu đồng bộ). Trả true nếu
  /// đã ghi.
  Future<bool> _putSetting(Map<String, Object?> r, String? childId) async {
    final key = r['key'] as String?;
    final id = r['id'] as String?;
    final stamp = r['updated_at'] as String?;
    if (key == null || id == null || stamp == null) return false;
    if (isLocalOnlySettingKey(key)) return false;
    // Dòng chung cùng khóa đang có trên máy (vd mức thưởng gieo sẵn): thay.
    final existing = await db.settingsDao.getRow(childId, key);
    if (existing != null) {
      await (db.delete(
        db.settings,
      )..where((t) => t.id.equals(existing.id))).go();
    }
    await (db.delete(db.settings)..where((t) => t.id.equals(id))).go();
    await db
        .into(db.settings)
        .insert(
          SettingsCompanion.insert(
            id: id,
            childId: Value(childId),
            key: key,
            value: jsonEncode(r['value']),
            createdAt: _dt(r['created_at']) ?? fromServerTime(stamp),
            updatedAt: fromServerTime(stamp),
            synced: const Value(true),
          ),
        );
    return true;
  }

  // ------------------------------------------------------------ tiện ích

  Future<String?> _mark(String key) async {
    final raw = await db.settingsDao.getValue(key: key);
    if (raw == null) return null;
    try {
      final v = jsonDecode(raw);
      return v is String ? v : null;
    } on FormatException {
      return null;
    }
  }

  static String? _maxStamp(Iterable<Map<String, Object?>> rows, String? cur) {
    var best = cur;
    var bestAt = cur == null ? null : DateTime.tryParse(cur);
    for (final r in rows) {
      final s = r['updated_at'];
      if (s is! String) continue;
      final at = DateTime.tryParse(s);
      if (at == null) continue;
      if (bestAt == null || at.isAfter(bestAt)) {
        best = s;
        bestAt = at;
      }
    }
    return best;
  }

  static DateTime? _dt(Object? v) => v is String ? fromServerTime(v) : null;

  static int? _int(Object? v) => v is num ? v.toInt() : null;

  static String? _nonEmpty(Object? v) {
    if (v is! String) return null;
    final t = v.trim();
    return t.isEmpty ? null : t;
  }

  static RestoreException _friendly(NeonException e) => switch (e.kind) {
    NeonErrorKind.network => RestoreException(
      'Không có mạng. Kiểm tra kết nối rồi thử lại.',
      offline: true,
    ),
    NeonErrorKind.auth => RestoreException(
      'Phiên đăng nhập đã hết hạn. Hãy đăng nhập lại rồi thử khôi phục.',
    ),
    _ => RestoreException(
      'Máy chủ đang bận hoặc chưa trả lời được. Thử lại sau ít giây nhé.',
    ),
  };
}

class _Fetched {
  _Fetched(this.child);

  final Map<String, Object?> child;
  List<Map<String, Object?>> dailySets = [];
  List<Map<String, Object?>> attempts = [];
  List<Map<String, Object?>> wallet = [];
  List<Map<String, Object?>> skills = [];
  List<Map<String, Object?>> reviews = [];
  List<Map<String, Object?>> childSettings = [];
  List<Map<String, Object?>> familySettings = [];
  List<Map<String, Object?>> messages = [];
  List<Map<String, Object?>> inventory = [];
  List<Map<String, Object?>> pets = [];
  List<Map<String, Object?>> arena = [];
  List<Map<String, Object?>> custom = [];
  bool customLoaded = false;
}
