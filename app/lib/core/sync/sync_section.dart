/// Mục "Đồng bộ" dùng chung cho hộp Cài đặt và Cài đặt của bố/mẹ: lần đồng
/// bộ cuối, trạng thái bằng tiếng Việt và nút "Đồng bộ ngay".
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'sync_engine.dart' show SyncOutcome;
import 'sync_providers.dart';

/// "14:05 28/11" (giờ máy).
String formatSyncShort(DateTime t) {
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(t.hour)}:${p(t.minute)} ${p(t.day)}/${p(t.month)}';
}

/// Tên bước lỗi cho người đọc (`push:attempts` -> "bài làm").
String syncStepLabelVi(String step) {
  final name = step.contains(':') ? step.split(':').last : step;
  return switch (name) {
    'attempts' => 'bài làm',
    'wallet_ledger' => 'xu/kim cương',
    'skill_progress' => 'tiến độ kỹ năng',
    'review_queue' || 'review_tombstones' => 'sổ ôn tập',
    'daily_sets' => 'đề ngày',
    'inventory' => 'đồ đã mua',
    'pets' => 'thú cưng',
    'arena_attempts' => 'đấu trường',
    'settings' => 'cài đặt',
    'children' => 'hồ sơ bé',
    'messages' => 'thư',
    'custom_questions' => 'câu hỏi tự soạn',
    _ => step,
  };
}

/// Thông điệp lỗi ngắn bằng tiếng Việt.
String syncShortErrorVi(String? raw) {
  final m = (raw ?? '').trim();
  final hasVi = RegExp(
    r'[àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ]',
    caseSensitive: false,
  ).hasMatch(m);
  if (hasVi) return m.length > 80 ? '${m.substring(0, 80)}…' : m;
  return 'máy chủ báo lỗi, sẽ thử lại sau';
}

/// Dòng trạng thái: "Ổn" / "Đồng bộ một phần: ..." / "Lỗi: ..." / ...
String syncStatusLineVi(SyncState s) => switch (s.status) {
  SyncStatus.synced => 'Ổn',
  SyncStatus.syncing => 'Đang đồng bộ...',
  SyncStatus.partial =>
    'Đồng bộ một phần: ${[for (final x in s.failedSteps.map(syncStepLabelVi).toSet()) x].join(', ')}',
  SyncStatus.offline => 'Không có mạng',
  SyncStatus.needsLogin => 'Cần đăng nhập lại',
  SyncStatus.error => 'Lỗi: ${syncShortErrorVi(s.message)}',
  SyncStatus.signedOut => 'Chưa đăng nhập',
};

class SyncSection extends ConsumerWidget {
  const SyncSection({super.key, this.keyPrefix = 'settings'});

  /// Tiền tố khóa: `<prefix>-sync-section|last|status|now`.
  final String keyPrefix;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncControllerProvider);
    final signedIn = ref.watch(authProvider.select((a) => a.signedIn));
    final busy = sync.status == SyncStatus.syncing;
    final last = sync.lastSyncedAt;
    return Column(
      key: Key('$keyPrefix-sync-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 8, 4, 2),
          child: Text(
            'Đồng bộ',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            last == null
                ? 'Chưa đồng bộ'
                : 'Đồng bộ lần cuối: ${formatSyncShort(last)}',
            key: Key('$keyPrefix-sync-last'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 4, 6),
          child: Text(
            syncStatusLineVi(sync),
            key: Key('$keyPrefix-sync-status'),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: ElevatedButton.icon(
            key: Key('$keyPrefix-sync-now'),
            onPressed: !signedIn || busy
                ? null
                : () async {
                    final r = await ref
                        .read(syncControllerProvider.notifier)
                        .syncNow();
                    if (!context.mounted) return;
                    final text = switch (r.outcome) {
                      SyncOutcome.ok => 'Đã đồng bộ xong.',
                      SyncOutcome.partial => 'Đồng bộ một phần.',
                      SyncOutcome.offline => 'Không có mạng.',
                      SyncOutcome.needsLogin => 'Cần đăng nhập lại.',
                      SyncOutcome.notSignedIn => 'Chưa đăng nhập.',
                      SyncOutcome.error => 'Đồng bộ lỗi.',
                      SyncOutcome.takenOver => '',
                    };
                    ScaffoldMessenger.maybeOf(context)
                        ?.showSnackBar(SnackBar(content: Text(text)));
                  },
            icon: busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync_rounded),
            label: Text(busy ? 'Đang đồng bộ...' : 'Đồng bộ ngay'),
          ),
        ),
      ],
    );
  }
}
