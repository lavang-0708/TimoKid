/// Màn đăng nhập bắt buộc (T3-03): đăng nhập thành công, sai mật khẩu,
/// không có nút bỏ qua, chuyển tab đăng nhập/đăng ký, và không tràn ở màn nhỏ.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:timokid/core/router/app_router.dart';
import 'package:timokid/core/sync/sync_providers.dart';
import 'package:timokid/features/auth/login_screen.dart';

import '../../helpers/sync_harness.dart';

void main() {
  routerFirstScreenTests();
  late SyncHarness h;

  setUp(() async {
    h = SyncHarness();
    await h.db.ensureSeeded();
  });

  GoRouter router() => GoRouter(
    initialLocation: '${LoginScreen.route}?first=1',
    routes: [
      GoRoute(
        path: LoginScreen.route,
        builder: (context, state) => const LoginScreen(next: '/next'),
      ),
      stubRoute('/next'),
    ],
  );

  Future<void> fill(WidgetTester tester, String email, String pw) async {
    await tester.enterText(find.byKey(const Key('login-email')), email);
    await tester.enterText(find.byKey(const Key('login-password')), pw);
  }

  testWidgets('đăng nhập đúng: lưu phiên, gọi ensure_family, đi tiếp', (
    tester,
  ) async {
    final c = await h.pump(tester, router(), size: const Size(608, 248));
    await fill(tester, 'bo@example.com', 'matkhau123');
    await tester.ensureVisible(find.byKey(const Key('login-submit')));
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('stub/next')), findsOneWidget);
    expect(
      h.store.data['auth_cookie'],
      contains('neon-auth.session_token=abc123'),
    );
    expect(h.store.data['auth_email'], 'bo@example.com');
    expect(h.neon.log.where((l) => l.table == 'rpc/ensure_family'), isNotEmpty);
    expect(c.read(authProvider).signedIn, isTrue);
    // Đồng bộ ngay sau đăng nhập: bé đã được gửi lên.
    expect(h.neon.table('children'), hasLength(1));
    // Không có token/mật khẩu trong kho ngoài cookie phiên và email.
    expect(h.store.data.keys.toSet(), {'auth_cookie', 'auth_email'});
  });

  testWidgets('sai mật khẩu: báo lỗi tiếng Việt, ở lại màn, chưa lưu phiên', (
    tester,
  ) async {
    final c = await h.pump(tester, router());
    await fill(tester, 'bo@example.com', 'sai-mat-khau');
    await tester.ensureVisible(find.byKey(const Key('login-submit')));
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('login-error')), findsOneWidget);
    expect(find.text('Email hoặc mật khẩu không đúng.'), findsOneWidget);
    expect(find.byKey(const Key('login-screen')), findsOneWidget);
    expect(h.store.data, isEmpty);
    expect(c.read(authProvider).signedIn, isFalse);
  });

  testWidgets('mất mạng khi đăng nhập: báo lỗi mạng, app không sập', (
    tester,
  ) async {
    h.neon.dropRequest = (_) => true;
    await h.pump(tester, router());
    await fill(tester, 'bo@example.com', 'matkhau123');
    await tester.ensureVisible(find.byKey(const Key('login-submit')));
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Không có mạng'), findsOneWidget);
    expect(find.byKey(const Key('login-screen')), findsOneWidget);
  });

  testWidgets('không có nút bỏ qua, không còn lời "bố/mẹ"', (tester) async {
    await h.pump(tester, router());
    expect(find.byKey(const Key('login-skip')), findsNothing);
    expect(find.textContaining('Dùng không cần tài khoản'), findsNothing);
    expect(find.textContaining('Bố/mẹ'), findsNothing);
    expect(find.textContaining('bố/mẹ'), findsNothing);
    expect(find.byKey(const Key('login-title')), findsNothing);
    // Biểu ngữ trái: nền xanh, biểu tượng app và câu giới thiệu.
    expect(find.byKey(const Key('login-app-icon')), findsOneWidget);
    expect(find.byKey(const Key('login-tagline')), findsOneWidget);
    final banner = tester.getRect(find.byKey(const Key('login-banner')));
    expect(banner.width, closeTo(800 * 0.4, 1));
  });

  testWidgets('chuyển tab: Đăng ký hiện ô nhập lại mật khẩu, Đăng nhập ẩn', (
    tester,
  ) async {
    await h.pump(tester, router());
    expect(find.byKey(const Key('login-confirm')), findsNothing);
    expect(find.byKey(const Key('login-forgot')), findsOneWidget);
    expect(find.text('Đăng nhập'), findsNWidgets(2)); // tab + nút
    await tester.tap(find.byKey(const Key('login-tab-signup')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-confirm')), findsOneWidget);
    expect(find.text('Nhập lại mật khẩu'), findsWidgets);
    expect(find.text('Tạo tài khoản'), findsOneWidget);
    expect(find.byKey(const Key('login-forgot')), findsNothing);
    await tester.tap(find.byKey(const Key('login-tab-login')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-confirm')), findsNothing);
    expect(find.byKey(const Key('login-forgot')), findsOneWidget);
  });

  testWidgets('chuyển sang đăng ký rồi tạo tài khoản', (tester) async {
    await h.pump(tester, router());
    await tester.tap(find.byKey(const Key('login-tab-signup')));
    await tester.pumpAndSettle();
    await fill(tester, 'moi@example.com', 'matkhau123');
    await tester.enterText(
      find.byKey(const Key('login-confirm')),
      'matkhau123',
    );
    await tester.ensureVisible(find.byKey(const Key('login-submit')));
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('stub/next')), findsOneWidget);
  });

  Future<void> submit(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('login-submit')));
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();
  }

  group('đăng ký', () {
    Future<void> toSignUp(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('login-tab-signup')));
      await tester.pumpAndSettle();
    }

    testWidgets('mật khẩu ngắn và hai mật khẩu lệch: báo lỗi, chưa gọi mạng', (
      tester,
    ) async {
      await h.pump(tester, router());
      await toSignUp(tester);
      await fill(tester, 'moi@example.com', 'ngan');
      await tester.enterText(find.byKey(const Key('login-confirm')), 'ngan');
      await submit(tester);
      expect(find.text('Mật khẩu cần ít nhất 8 ký tự.'), findsOneWidget);

      await fill(tester, 'moi@example.com', 'matkhau123');
      await tester.enterText(
        find.byKey(const Key('login-confirm')),
        'khac1234',
      );
      await submit(tester);
      expect(find.text('Hai mật khẩu chưa giống nhau.'), findsOneWidget);
      expect(h.neon.log, isEmpty);
      expect(h.store.data, isEmpty);
    });

    testWidgets('email sai dạng bị chặn trước khi gọi mạng', (tester) async {
      await h.pump(tester, router());
      await fill(tester, 'khong-phai-email', 'matkhau123');
      await submit(tester);
      expect(find.textContaining('Email chưa đúng dạng'), findsOneWidget);
      expect(h.store.data, isEmpty);
    });

    testWidgets('email đã dùng: báo "Email này đã có tài khoản"', (
      tester,
    ) async {
      h.neon.existingEmails.add('co@example.com');
      await h.pump(tester, router());
      await toSignUp(tester);
      await fill(tester, 'co@example.com', 'matkhau123');
      await tester.enterText(
        find.byKey(const Key('login-confirm')),
        'matkhau123',
      );
      await submit(tester);
      expect(
        find.text('Email này đã có tài khoản. Hãy đăng nhập.'),
        findsOneWidget,
      );
      expect(h.store.data, isEmpty);
    });

    testWidgets('mất mạng khi đăng ký: báo lỗi mạng', (tester) async {
      h.neon.dropRequest = (_) => true;
      await h.pump(tester, router());
      await toSignUp(tester);
      await fill(tester, 'moi@example.com', 'matkhau123');
      await tester.enterText(
        find.byKey(const Key('login-confirm')),
        'matkhau123',
      );
      await submit(tester);
      expect(find.textContaining('Không có mạng'), findsOneWidget);
    });

    testWidgets('server bận (503): báo máy chủ bận, không sập', (tester) async {
      h.neon.authFailStatus = 503;
      await h.pump(tester, router());
      await fill(tester, 'bo@example.com', 'matkhau123');
      await submit(tester);
      expect(find.textContaining('Máy chủ đang bận'), findsOneWidget);
      expect(find.byKey(const Key('login-screen')), findsOneWidget);
    });
  });

  group('quên mật khẩu', () {
    Future<void> open(WidgetTester tester) async {
      await tester.ensureVisible(find.byKey(const Key('login-forgot')));
      await tester.tap(find.byKey(const Key('login-forgot')));
      await tester.pumpAndSettle();
    }

    testWidgets('gửi thư đặt lại kèm redirectTo là trang web admin', (
      tester,
    ) async {
      await h.pump(tester, router());
      await tester.enterText(
        find.byKey(const Key('login-email')),
        'bo@example.com',
      );
      await open(tester);
      // Email đã nhập được điền sẵn.
      expect(find.text('bo@example.com'), findsWidgets);
      await tester.tap(find.byKey(const Key('forgot-send')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('forgot-sent')), findsOneWidget);
      expect(h.neon.resetRequests, [
        {
          'email': 'bo@example.com',
          'redirectTo': 'https://lavang-0708.github.io/TimoKid/',
        },
      ]);
      // Không có phiên, không lưu gì.
      expect(h.store.data, isEmpty);
    });

    testWidgets('email sai dạng: báo lỗi, không gửi', (tester) async {
      await h.pump(tester, router());
      await open(tester);
      await tester.enterText(find.byKey(const Key('forgot-email')), 'abc');
      await tester.tap(find.byKey(const Key('forgot-send')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Email chưa đúng dạng'), findsOneWidget);
      expect(h.neon.resetRequests, isEmpty);
    });

    testWidgets('mất mạng: báo lỗi mạng, hộp thoại còn mở để thử lại', (
      tester,
    ) async {
      h.neon.dropRequest = (_) => true;
      await h.pump(tester, router());
      await open(tester);
      await tester.enterText(
        find.byKey(const Key('forgot-email')),
        'bo@example.com',
      );
      await tester.tap(find.byKey(const Key('forgot-send')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Không có mạng'), findsOneWidget);
      expect(find.byKey(const Key('forgot-dialog')), findsOneWidget);
    });

    testWidgets('server Better Auth bản cũ: rơi về forget-password', (
      tester,
    ) async {
      h.neon.resetPath = 'forget-password';
      await h.pump(tester, router());
      await open(tester);
      await tester.enterText(
        find.byKey(const Key('forgot-email')),
        'bo@example.com',
      );
      await tester.tap(find.byKey(const Key('forgot-send')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('forgot-sent')), findsOneWidget);
      expect(h.neon.resetRequests, hasLength(1));
    });
  });

  for (final size in const [Size(608, 248), Size(640, 320), Size(800, 360)]) {
    testWidgets(
      'không tràn ở ${size.width.toInt()}x${size.height.toInt()} (cả khi có lỗi)',
      (tester) async {
        await h.pump(tester, router(), size: size);
        await fill(tester, 'bo@example.com', 'sai');
        await tester.ensureVisible(find.byKey(const Key('login-submit')));
        await tester.tap(find.byKey(const Key('login-submit')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('login-error')), findsOneWidget);
      },
    );
  }
}

/// Router thật của app: màn đầu theo trạng thái (T3-03).
void routerFirstScreenTests() {
  group('AppRouter màn đầu', () {
    testWidgets('chưa có phiên: vào thẳng màn đăng nhập, không có nút bỏ qua', (
      tester,
    ) async {
      final h = SyncHarness();
      await h.db.ensureSeeded();
      await h.pump(tester, AppRouter.create(showLogin: true));
      expect(find.byKey(const Key('login-screen')), findsOneWidget);
      expect(find.byKey(const Key('room-screen')), findsNothing);
      expect(find.byKey(const Key('login-skip')), findsNothing);
    });

    testWidgets('chưa có phiên: đăng nhập xong → chọn bé khi có từ 2 bé', (
      tester,
    ) async {
      final h = SyncHarness();
      await h.db.ensureSeeded();
      await h.db.childrenDao.createChild(name: 'Na');
      final router = AppRouter.create(showLogin: true, showProfilePicker: true);
      await h.pump(tester, router);
      expect(find.byKey(const Key('login-screen')), findsOneWidget);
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
      expect(find.byKey(const Key('profile-picker-screen')), findsOneWidget);
    });

    testWidgets('chưa có phiên, chưa tạo nhân vật: đăng nhập xong → mở đầu', (
      tester,
    ) async {
      final h = SyncHarness();
      await h.db.ensureSeeded();
      final router = AppRouter.create(showLogin: true, showOnboarding: true);
      await h.pump(tester, router);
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
      expect(find.byKey(const Key('onboarding-screen')), findsOneWidget);
    });

    testWidgets('không cần đăng nhập, một bé: vào thẳng Phòng', (tester) async {
      final h = SyncHarness();
      await h.db.ensureSeeded();
      await h.pump(tester, AppRouter.create());
      expect(find.byKey(const Key('room-screen')), findsOneWidget);
    });
  });
}
