/// Provider Riverpod cho đăng nhập và đồng bộ (T3-03/T3-04).
///
/// Test ghi đè [httpClientProvider] (bằng `MockClient`) và
/// [sessionStoreProvider] (bằng [MemorySessionStore]) nên không cần mạng.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;

import '../../features/auth/login_screen.dart';

import '../database/database_provider.dart';
import 'neon_client.dart';
import '../../features/onboarding/onboarding_service.dart';
import 'active_device.dart';
import 'restore_service.dart';
import 'session_store.dart';
import 'sync_config.dart';
import 'sync_engine.dart';

final sessionStoreProvider = Provider<SessionStore>(
  (ref) => SecureSessionStore(),
);

final httpClientProvider = Provider<http.Client>((ref) {
  final c = http.Client();
  ref.onDispose(c.close);
  return c;
});

final neonClientProvider = Provider<NeonClient>(
  (ref) => NeonClient(
    client: ref.watch(httpClientProvider),
    store: ref.watch(sessionStoreProvider),
  ),
);

final syncEngineProvider = Provider<SyncEngine>(
  (ref) => SyncEngine(
    db: ref.watch(databaseProvider),
    client: ref.watch(neonClientProvider),
  ),
);

final restoreServiceProvider = Provider<RestoreService>(
  (ref) => RestoreService(
    db: ref.watch(databaseProvider),
    client: ref.watch(neonClientProvider),
  ),
);

/// Khóa `settings` (chung, chỉ trên máy): mốc đồng bộ thành công gần nhất
/// (ISO-8601 UTC) để Cài đặt của bố/mẹ hiện được cả sau khi mở lại app.
const lastSyncedKey = 'sync_last_synced_at';

/// Khóa `settings` (chung, chỉ trên máy): kết quả lượt đồng bộ gần nhất nếu
/// không ổn, dạng JSON `{status, steps, message}`; xóa khi đồng bộ ổn.
const lastErrorKey = 'sync_last_error';

// ------------------------------------------------------------- đăng nhập

class AuthState {
  const AuthState({this.signedIn = false, this.email, this.busy = false});

  final bool signedIn;
  final String? email;
  final bool busy;

  AuthState copyWith({bool? signedIn, String? email, bool? busy}) => AuthState(
    signedIn: signedIn ?? this.signedIn,
    email: email ?? this.email,
    busy: busy ?? this.busy,
  );
}

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() => const AuthState();

  NeonClient get _client => ref.read(neonClientProvider);

  /// Đọc phiên đã lưu (gọi một lần lúc mở app).
  Future<void> refresh() async {
    final signedIn = await _client.hasSession();
    state = AuthState(
      signedIn: signedIn,
      email: signedIn ? await _client.savedEmail() : null,
    );
  }

  /// Đăng nhập (hoặc đăng ký nếu [signUp]); xong gọi `ensure_family`
  /// rồi đồng bộ ngay. Ném [NeonException] (thông điệp tiếng Việt) khi lỗi.
  Future<void> signIn(
    String email,
    String password, {
    bool signUp = false,
    bool syncAfter = true,
  }) async {
    state = state.copyWith(busy: true);
    try {
      if (signUp) {
        await _client.signUp(email, password);
      } else {
        await _client.signIn(email, password);
      }
      try {
        await _client.ensureFamily();
      } on NeonException {
        // Đăng nhập đã xong; bộ đồng bộ sẽ gọi lại ensure_family.
      }
      state = AuthState(signedIn: true, email: email);
      // Máy này là máy đang dùng tài khoản: máy khác sẽ tự đăng xuất.
      await ActiveDevice(
        db: ref.read(databaseProvider),
        client: _client,
      ).markLogin();
    } on Object {
      state = state.copyWith(busy: false);
      rethrow;
    }
    final sync = ref.read(syncControllerProvider.notifier);
    sync.startPeriodic();
    // Màn đăng nhập tự đồng bộ + khôi phục ([restoreAfterLogin]).
    if (syncAfter) unawaited(sync.syncNow());
  }

  /// Sau đăng nhập: kéo bé chính của tài khoản từ server về thay dữ liệu
  /// trên máy (xem [RestoreService.autoRestore]). Ném [RestoreException]
  /// (tiếng Việt) khi lỗi; dữ liệu máy giữ nguyên.
  Future<RestoreOutcome> restoreAfterLogin() async {
    final out = await ref.read(restoreServiceProvider).autoRestore();
    // Đồng bộ thường: không gửi/tải trùng, chỉ làm mới mốc và trạng thái.
    ref.read(syncControllerProvider.notifier).syncSoon();
    return out;
  }

  /// Gửi email đặt lại mật khẩu. Ném [NeonException] khi lỗi.
  Future<void> requestPasswordReset(String email) =>
      _client.requestPasswordReset(email);

  /// Đổi mật khẩu khi đang đăng nhập. Ném [NeonException] khi lỗi.
  Future<void> changePassword(String current, String next) =>
      _client.changePassword(current, next);

  /// Đăng xuất rồi xóa dữ liệu bé trên máy: lần đăng nhập sau bắt đầu từ
  /// bản trên server. Người gọi phải đã gửi dữ liệu lên (xem
  /// `saveThenSignOut`).
  Future<void> signOut() async {
    await _client.signOut();
    state = const AuthState();
    ref.read(syncControllerProvider.notifier).reset();
    try {
      final db = ref.read(databaseProvider);
      await db.transaction(() async {
        await db.deleteAllChildData();
        for (final k in [
          lastSyncedKey,
          lastErrorKey,
          settingsMarkKey,
          messagesMarkKey,
          childrenMarkKey,
          customQuestionsMarkKey,
        ]) {
          await db.settingsDao.deleteSetting(key: k);
        }
        // Về trạng thái máy mới: một bé trống, chưa mở đầu.
        await db.ensureSeeded();
        await db.settingsDao.setValue(
          key: OnboardingService.onboardingCompletedKey,
          value: 'false',
        );
      });
    } on Object {
      // bỏ qua
    }
  }
}

/// Tăng mỗi khi máy này bị đăng xuất vì máy khác đăng nhập tài khoản
/// (`SyncHost` nghe và đưa về màn đăng nhập kèm thông báo).
class TakenOverNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final takenOverProvider = NotifierProvider<TakenOverNotifier, int>(
  TakenOverNotifier.new,
);

final authProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

// ------------------------------------------------------------- đồng bộ

enum SyncStatus {
  signedOut,
  syncing,
  synced,
  partial,
  offline,
  error,
  needsLogin,
}

class SyncState {
  const SyncState({
    this.status = SyncStatus.signedOut,
    this.lastSyncedAt,
    this.message,
    this.revision = 0,
    this.failedSteps = const [],
  });

  final SyncStatus status;
  final DateTime? lastSyncedAt;
  final String? message;

  /// Tên các bước lỗi của lượt gần nhất (khi [SyncStatus.partial]).
  final List<String> failedSteps;

  /// Tăng sau mỗi lần đồng bộ xong (thành công) để màn hình tải lại
  /// (vd hiện chấm đỏ khi có thư mới).
  final int revision;

  SyncState copyWith({
    SyncStatus? status,
    DateTime? lastSyncedAt,
    String? message,
    int? revision,
    List<String>? failedSteps,
  }) => SyncState(
    status: status ?? this.status,
    lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    message: message,
    revision: revision ?? this.revision,
    failedSteps: failedSteps ?? this.failedSteps,
  );
}

class SyncController extends Notifier<SyncState> {
  Timer? _timer;

  @override
  SyncState build() {
    ref.onDispose(() => _timer?.cancel());
    return const SyncState();
  }

  /// Về trạng thái chưa đăng nhập (sau đăng xuất).
  void reset() {
    _timer?.cancel();
    _timer = null;
    state = const SyncState();
  }

  /// Nạp mốc đồng bộ đã lưu (lúc mở app), nếu chưa có mốc nào trong phiên.
  void seedLastSynced(DateTime at) {
    if (state.lastSyncedAt != null) return;
    state = state.copyWith(lastSyncedAt: at, message: state.message);
  }

  /// Nạp lỗi đồng bộ gần nhất đã lưu (lúc mở app), nếu phiên chưa đồng bộ.
  void seedLastError(String raw) {
    if (state.status != SyncStatus.signedOut) return;
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return;
      state = SyncState(
        status: m['status'] == 'partial'
            ? SyncStatus.partial
            : m['status'] == 'offline'
            ? SyncStatus.offline
            : SyncStatus.error,
        lastSyncedAt: state.lastSyncedAt,
        message: m['message'] as String?,
        failedSteps: [for (final x in (m['steps'] as List? ?? [])) '$x'],
      );
    } on Object {
      // bỏ qua
    }
  }

  /// Bắt đầu đồng bộ định kỳ (mỗi 15 phút khi app đang mở).
  void startPeriodic() {
    _timer?.cancel();
    _timer = Timer.periodic(SyncConfig.interval, (_) => syncNow());
  }

  /// Đồng bộ sau một việc (xong chặng, nhận quà...): không chờ, không ném lỗi.
  void syncSoon() {
    // microtask: có nơi gọi từ trong lúc dựng giao diện.
    unawaited(Future.microtask(syncNow));
  }

  Future<void> _saveLastSynced(DateTime at) async {
    try {
      await ref
          .read(databaseProvider)
          .settingsDao
          .setValue(key: lastSyncedKey, value: at.toUtc().toIso8601String());
    } on Object {
      // không lưu được mốc thì thôi, việc đồng bộ vẫn xong
    }
  }

  Future<void> _saveError(String? status, SyncResult r) async {
    try {
      final dao = ref.read(databaseProvider).settingsDao;
      if (status == null) {
        await dao.deleteSetting(key: lastErrorKey);
      } else {
        await dao.setValue(
          key: lastErrorKey,
          value: jsonEncode({
            'status': status,
            'steps': [for (final f in r.failedSteps) f.step],
            'message': r.message,
          }),
        );
      }
    } on Object {
      // không lưu được thì thôi
    }
  }

  Future<SyncResult> syncNow() async {
    if (state.status == SyncStatus.syncing) {
      return const SyncResult(SyncOutcome.ok);
    }
    final before = state;
    state = state.copyWith(status: SyncStatus.syncing);
    final SyncResult result;
    try {
      result = await ref.read(syncEngineProvider).syncOnce();
    } on Object catch (e) {
      state = before.copyWith(status: SyncStatus.error, message: '$e');
      return SyncResult(SyncOutcome.error, message: '$e');
    }
    switch (result.outcome) {
      case SyncOutcome.ok:
        final at = DateTime.now();
        state = SyncState(
          status: SyncStatus.synced,
          lastSyncedAt: at,
          revision: state.revision + 1,
        );
        unawaited(_saveLastSynced(at));
        unawaited(_saveError(null, result));
      case SyncOutcome.partial:
        // Thư/câu hỏi có thể đã về: vẫn tăng revision; mốc "lần cuối" chỉ
        // cập nhật khi đồng bộ ổn hoàn toàn.
        state = before.copyWith(
          status: SyncStatus.partial,
          message: result.message,
          revision: state.revision + 1,
          failedSteps: [for (final f in result.failedSteps) f.step],
        );
        unawaited(_saveError('partial', result));
      case SyncOutcome.offline:
        state = before.copyWith(
          status: SyncStatus.offline,
          message: result.message,
        );
        unawaited(_saveError('offline', result));
      case SyncOutcome.needsLogin:
        state = before.copyWith(
          status: SyncStatus.needsLogin,
          message: 'Cần đăng nhập lại.',
        );
      case SyncOutcome.error:
        state = before.copyWith(
          status: SyncStatus.error,
          message: result.message,
        );
        unawaited(_saveError('error', result));
      case SyncOutcome.notSignedIn:
        state = SyncState(revision: state.revision);
      case SyncOutcome.takenOver:
        // Dữ liệu chờ đã được gửi; đăng xuất và xóa dữ liệu máy này.
        await ref.read(authProvider.notifier).signOut();
        ref.read(takenOverProvider.notifier).bump();
    }
    return result;
  }
}

final syncControllerProvider = NotifierProvider<SyncController, SyncState>(
  SyncController.new,
);

/// Bọc quanh app: đọc phiên khi mở app, đồng bộ ngay nếu đã đăng nhập,
/// đồng bộ định kỳ, và đồng bộ khi app quay lại từ nền.
class SyncHost extends ConsumerStatefulWidget {
  const SyncHost({super.key, required this.child, this.router});

  final Widget child;

  /// Router để đưa về màn đăng nhập khi bị máy khác chiếm tài khoản.
  final GoRouter? router;

  @override
  ConsumerState<SyncHost> createState() => _SyncHostState();
}

class _SyncHostState extends ConsumerState<SyncHost>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
  }

  Future<void> _start() async {
    await ref.read(authProvider.notifier).refresh();
    if (!mounted || !ref.read(authProvider).signedIn) return;
    try {
      final raw = await ref
          .read(databaseProvider)
          .settingsDao
          .getValue(key: lastSyncedKey);
      final at = raw == null ? null : DateTime.tryParse(raw);
      if (at != null && mounted) {
        ref.read(syncControllerProvider.notifier).seedLastSynced(at.toLocal());
      }
      final err = await ref
          .read(databaseProvider)
          .settingsDao
          .getValue(key: lastErrorKey);
      if (err != null && mounted) {
        ref.read(syncControllerProvider.notifier).seedLastError(err);
      }
    } on Object {
      // bỏ qua
    }
    if (!mounted) return;
    ref.read(syncControllerProvider.notifier).startPeriodic();
    await ref.read(syncControllerProvider.notifier).syncNow();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!ref.read(authProvider).signedIn) return;
    // Quay lại: đồng bộ (cũng kiểm tra máy khác đã chiếm tài khoản chưa).
    // Ra nền / chuyển app: gửi ngay để máy khác đăng nhập luôn có dữ liệu.
    if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      ref.read(syncControllerProvider.notifier).syncSoon();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(takenOverProvider, (prev, next) {
      widget.router?.go('${LoginScreen.route}?out=1&taken=1');
    });
    return widget.child;
  }
}
