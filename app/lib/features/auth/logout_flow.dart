/// Đăng xuất an toàn (vòng quay chờ ngắn khi gửi): gửi hết dữ liệu đang chờ lên server TRƯỚC khi đăng
/// xuất (đăng xuất xong dữ liệu trên máy bị xóa, đăng nhập lại sẽ tải bản
/// trên server về). Gửi lỗi thì cảnh báo: Thử lại / Vẫn đăng xuất / Hủy.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/sync/sync_engine.dart';
import '../../core/sync/sync_providers.dart';

/// Lượt đồng bộ đã gửi xong mọi dòng chờ chưa (lỗi bước tải không tính).
bool pushedEverything(SyncResult r) => switch (r.outcome) {
  SyncOutcome.ok || SyncOutcome.notSignedIn => true,
  SyncOutcome.partial => !r.failedSteps.any((f) => f.step.startsWith('push:')),
  _ => false,
};

/// Trả true nếu đã đăng xuất; false nếu người dùng chọn Hủy.
Future<bool> saveThenSignOut(BuildContext context, WidgetRef ref) async {
  while (true) {
    if (!context.mounted) return false;
    final nav = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(
          child: CircularProgressIndicator(
            key: Key('logout-saving'),
            strokeWidth: 5,
            color: Colors.white,
          ),
        ),
      ),
    );
    final r = await ref.read(syncControllerProvider.notifier).syncNow();
    nav.pop();
    if (pushedEverything(r)) break;
    if (!context.mounted) return false;
    final choice = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        key: const Key('logout-warning'),
        title: const Text('Chưa lưu được dữ liệu'),
        content: const Text(
          'Chưa lưu được dữ liệu lên máy chủ. Đăng xuất bây giờ sẽ mất phần '
          'chưa lưu.',
        ),
        actions: [
          TextButton(
            key: const Key('logout-cancel'),
            onPressed: () => Navigator.of(ctx).pop('cancel'),
            child: const Text('Huỷ'),
          ),
          TextButton(
            key: const Key('logout-force'),
            onPressed: () => Navigator.of(ctx).pop('force'),
            child: const Text('Vẫn đăng xuất'),
          ),
          ElevatedButton(
            key: const Key('logout-retry'),
            onPressed: () => Navigator.of(ctx).pop('retry'),
            child: const Text('Thử lại'),
          ),
        ],
      ),
    );
    if (choice == 'retry') continue;
    if (choice != 'force') return false;
    break;
  }
  await ref.read(authProvider.notifier).signOut();
  return true;
}
