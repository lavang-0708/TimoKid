/// Biểu tượng đám mây nhỏ trên HUD Thị trấn/Phòng (T3-04): đã đồng bộ /
/// đang đồng bộ / mất mạng / lỗi / chưa đăng nhập. Chạm vào (qua cổng phụ
/// huynh) mở Cài đặt của bố/mẹ. Lỗi đồng bộ không bao giờ chặn việc chơi.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/parent_gate.dart';
import '../../features/auth/parent_settings_screen.dart';
import 'sync_providers.dart';

class SyncStatusIcon extends ConsumerWidget {
  const SyncStatusIcon({super.key = const Key('sync-status-icon')});

  /// Biểu tượng, màu nền tròn và chú thích cho từng trạng thái:
  /// xanh = ổn, vàng = một phần/đang đồng bộ/mất mạng, đỏ = lỗi.
  static (IconData, Color, String) look(SyncStatus s) => switch (s) {
    SyncStatus.synced => (
      Icons.cloud_done_rounded,
      const Color(0xFF2E9E5B),
      'Đã đồng bộ',
    ),
    SyncStatus.syncing => (
      Icons.cloud_sync_rounded,
      const Color(0xFFE59A00),
      'Đang đồng bộ',
    ),
    SyncStatus.partial => (
      Icons.cloud_sync_rounded,
      const Color(0xFFE59A00),
      'Đồng bộ một phần',
    ),
    SyncStatus.offline => (
      Icons.cloud_off_rounded,
      const Color(0xFFE59A00),
      'Chưa có mạng',
    ),
    SyncStatus.error => (
      Icons.error_outline_rounded,
      const Color(0xFFD64545),
      'Đồng bộ lỗi',
    ),
    SyncStatus.needsLogin => (
      Icons.lock_reset_rounded,
      const Color(0xFFD64545),
      'Cần đăng nhập lại',
    ),
    SyncStatus.signedOut => (
      Icons.cloud_queue_rounded,
      const Color(0xFF8A8A99),
      'Chưa đăng nhập',
    ),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncControllerProvider.select((s) => s.status));
    final (icon, bg, text) = look(status);
    return Tooltip(
      message: text,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () async {
          if (await showParentGate(context) && context.mounted) {
            await context.push(ParentSettingsScreen.route);
          }
        },
        child: Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 1.5),
          ),
          child: Icon(
            icon,
            key: ValueKey('sync-icon-${status.name}'),
            size: 18,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
