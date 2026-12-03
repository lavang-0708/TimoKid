/// Đăng nhập tự khôi phục bé chính từ server rồi vào Thị trấn; đăng xuất
/// gửi dữ liệu lên trước (cảnh báo khi gửi lỗi). Tên bé "An".
library;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timokid/core/database/tables.dart';
import 'package:timokid/core/router/app_router.dart';
import 'package:timokid/core/sync/sync_providers.dart';
import 'package:timokid/features/auth/login_screen.dart';
import 'package:timokid/features/auth/parent_settings_screen.dart';
import 'package:timokid/features/onboarding/onboarding_service.dart';

import '../../helpers/restore_fixture.dart';
import '../../helpers/sync_harness.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SyncHarness h;

  setUp(() async {
    h = SyncHarness();
    await h.db.ensureSeeded(); // máy mới cài
  });

  Future<void> login(WidgetTester tester) async {
    await tester.enterText(
      find.byKey(const Key('login-email')),
      'bo@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('login-password')),
      'matkhau123',
    );
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();
  }

  Future<int> attempts() async =>
      (await h.db
              .customSelect('SELECT COUNT(*) AS n FROM attempts')
              .getSingle())
          .read<int>('n');

  group('đăng nhập', () {
    testWidgets('server có bé: khôi phục rồi vào Thị trấn, không qua mở đầu', (
      tester,
    ) async {
      final sid = await seedServerChild(h.neon, attempts: 7);
      await h.pump(
        tester,
        AppRouter.create(showLogin: true, showOnboarding: true),
      );
      await login(tester);
      expect(find.byKey(const Key('town-screen')), findsOneWidget);
      expect(find.byKey(const Key('onboarding-screen')), findsNothing);
      expect(await h.db.activeChildId(), sid);
      expect(await attempts(), 7);
      expect(await OnboardingService(db: h.db).isCompleted(), isTrue);
      expect((await OnboardingService(db: h.db).loadProfile(sid))?.name, 'An');
    });

    testWidgets('gia đình chưa có bé: vào mở đầu như cũ', (tester) async {
      await h.pump(
        tester,
        AppRouter.create(showLogin: true, showOnboarding: true),
      );
      await login(tester);
      expect(find.byKey(const Key('onboarding-screen')), findsOneWidget);
    });

    testWidgets('đăng nhập lại đúng bé trên máy: không xóa, vào Thị trấn', (
      tester,
    ) async {
      final cid = await seedChildData(h.db, attempts: 4);
      await pushToServer(h.db, h.neon, cid);
      // thêm một bài làm chưa gửi: phải còn nguyên sau đăng nhập
      await h.db.attemptsDao.recordAttempt(
        childId: cid,
        formId: 'logic.age',
        strand: Strand.logic,
        level: 1,
        rung: 1,
        answerType: AnswerType.choice,
        correctFirstTry: true,
        attemptsCount: 1,
        durationMs: 9,
      );
      await h.pump(tester, AppRouter.create(showLogin: true));
      await login(tester);
      expect(find.byKey(const Key('town-screen')), findsOneWidget);
      expect(await attempts(), 5);
    });

    testWidgets('lỗi mạng khi khôi phục: báo lỗi + Thử lại, không vào mở đầu', (
      tester,
    ) async {
      await seedServerChild(h.neon);
      await h.pump(
        tester,
        AppRouter.create(showLogin: true, showOnboarding: true),
      );
      h.neon.dropRequest = (req) => req.url.path.endsWith('/rest/v1/children');
      await login(tester);
      expect(find.byKey(const Key('login-restore-error')), findsOneWidget);
      expect(find.byKey(const Key('onboarding-screen')), findsNothing);
      h.neon.dropRequest = null;
      await tester.tap(find.byKey(const Key('login-restore-retry')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('town-screen')), findsOneWidget);
    });
  });

  group('đăng xuất', () {
    GoRouter router() => GoRouter(
      initialLocation: ParentSettingsScreen.route,
      routes: [
        GoRoute(
          path: ParentSettingsScreen.route,
          builder: (context, state) => const ParentSettingsScreen(),
        ),
        GoRoute(
          path: LoginScreen.route,
          builder: (context, state) => const LoginScreen(),
        ),
      ],
    );

    Future<dynamic> open(WidgetTester tester) async {
      h.signIn();
      final c = await h.pump(tester, router(), size: const Size(800, 900));
      await c.read(authProvider.notifier).refresh();
      await tester.pumpAndSettle();
      return c;
    }

    Future<void> tapKey(WidgetTester tester, String key) async {
      await tester.ensureVisible(find.byKey(Key(key)));
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    testWidgets('gửi dữ liệu chờ lên server trước, rồi xóa dữ liệu máy', (
      tester,
    ) async {
      final cid = await seedChildData(h.db, attempts: 3);
      final c = await open(tester);
      expect(h.neon.table('attempts'), isEmpty);
      await tapKey(tester, 'parent-logout');
      await tapKey(tester, 'parent-logout-confirm');
      expect(h.neon.table('attempts').length, 3);
      expect(h.neon.table('children').containsKey(cid), isTrue);
      expect(c.read(authProvider).signedIn, isFalse);
      expect(find.byKey(const Key('login-screen')), findsOneWidget);
      expect(await attempts(), 0);
      expect(await h.db.childrenDao.getChild(cid), isNull);
    });

    testWidgets('mất mạng: cảnh báo; Huỷ thì vẫn đăng nhập, dữ liệu còn', (
      tester,
    ) async {
      await seedChildData(h.db, attempts: 3);
      final c = await open(tester);
      h.neon.dropRequest = (req) => req.url.path.contains('/rest/v1/');
      await tapKey(tester, 'parent-logout');
      await tapKey(tester, 'parent-logout-confirm');
      expect(find.byKey(const Key('logout-warning')), findsOneWidget);
      expect(
        find.textContaining('Chưa lưu được dữ liệu lên máy chủ'),
        findsOne,
      );
      await tapKey(tester, 'logout-cancel');
      expect(c.read(authProvider).signedIn, isTrue);
      expect(await attempts(), 3);
      expect(find.byKey(const Key('parent-settings-screen')), findsOneWidget);
    });

    testWidgets(
      'mất mạng: Thử lại gửi được thì đăng xuất; Vẫn đăng xuất bỏ qua',
      (tester) async {
        await seedChildData(h.db, attempts: 2);
        final c = await open(tester);
        h.neon.dropRequest = (req) => req.url.path.contains('/rest/v1/');
        await tapKey(tester, 'parent-logout');
        await tapKey(tester, 'parent-logout-confirm');
        h.neon.dropRequest = null;
        await tapKey(tester, 'logout-retry');
        expect(h.neon.table('attempts').length, 2);
        expect(c.read(authProvider).signedIn, isFalse);
      },
    );

    testWidgets('Vẫn đăng xuất: đăng xuất dù chưa gửi được', (tester) async {
      await seedChildData(h.db, attempts: 2);
      final c = await open(tester);
      h.neon.dropRequest = (req) => req.url.path.contains('/rest/v1/');
      await tapKey(tester, 'parent-logout');
      await tapKey(tester, 'parent-logout-confirm');
      await tapKey(tester, 'logout-force');
      expect(c.read(authProvider).signedIn, isFalse);
      expect(await attempts(), 0);
    });
  });
}
