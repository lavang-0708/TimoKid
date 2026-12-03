/// Mục "Đồng bộ" trong hộp Cài đặt: lần cuối, trạng thái tiếng Việt, nút
/// "Đồng bộ ngay" chạy một lượt và hiện kết quả.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timokid/core/sync/sync_providers.dart';
import 'package:timokid/core/sync/sync_section.dart';

import '../../helpers/sync_harness.dart';

void main() {
  late SyncHarness h;

  setUp(() async {
    h = SyncHarness();
    await h.db.ensureSeeded();
  });

  Future<ProviderContainer> open(WidgetTester tester) async {
    h.signIn();
    final c = await h.pump(
      tester,
      goRouterFor((_) => const SingleChildScrollView(child: SyncSection())),
      size: const Size(800, 900),
    );
    await c.read(authProvider.notifier).refresh();
    await tester.pumpAndSettle();
    return c;
  }

  testWidgets('chưa đồng bộ; bấm Đồng bộ ngay thì hiện Ổn và giờ', (
    tester,
  ) async {
    final c = await open(tester);
    expect(find.text('Chưa đồng bộ'), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings-sync-now')));
    await tester.pumpAndSettle();
    expect(find.text('Ổn'), findsOneWidget);
    final at = c.read(syncControllerProvider).lastSyncedAt!;
    expect(
      find.text('Đồng bộ lần cuối: ${formatSyncShort(at)}'),
      findsOneWidget,
    );
  });

  testWidgets('server từ chối một bảng: Đồng bộ một phần + tên bước', (
    tester,
  ) async {
    h.neon.forceStatus = (req) =>
        req.method == 'POST' && req.url.path.endsWith('/children') ? 400 : null;
    await open(tester);
    await tester.tap(find.byKey(const Key('settings-sync-now')));
    await tester.pumpAndSettle();
    expect(find.text('Đồng bộ một phần: hồ sơ bé'), findsOneWidget);
    expect(find.text('Đồng bộ ngay'), findsOneWidget);
  });

  testWidgets('mất mạng: Không có mạng', (tester) async {
    h.neon.dropRequest = (req) => req.url.path.contains('/rest/v1/');
    await open(tester);
    await tester.tap(find.byKey(const Key('settings-sync-now')));
    await tester.pumpAndSettle();
    expect(find.text('Không có mạng'), findsOneWidget);
  });

  test('lỗi được lưu và nạp lại sau khi mở app', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c
        .read(syncControllerProvider.notifier)
        .seedLastError(
          '{"status":"partial","steps":["push:attempts"],"message":"x"}',
        );
    expect(
      syncStatusLineVi(c.read(syncControllerProvider)),
      'Đồng bộ một phần: bài làm',
    );
  });
}
