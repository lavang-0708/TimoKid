/// Nút bánh răng ở HUD Phòng/Thị trấn + hộp "Cài đặt": thẻ tài khoản
/// (tên nhân vật, email, Đăng xuất / Đăng nhập lại) và hai công tắc "Âm
/// thanh", "Nhạc nền" (lưu vào settings). Mở thẳng, không qua cổng phụ
/// huynh.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/database_provider.dart';
import '../../core/sync/sync_providers.dart';
import '../../core/sync/sync_section.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/game_ui.dart';
import '../auth/login_screen.dart';
import '../auth/logout_flow.dart';
import '../onboarding/onboarding_service.dart';
import '../sound/music_service.dart';
import '../sound/sound_service.dart';

/// Nút bánh răng tròn (key đặt ở nơi dùng: `settings-button`).
class SettingsHudButton extends ConsumerWidget {
  const SettingsHudButton({super.key, this.asRoundButton = false});

  /// Dùng kiểu [GameRoundButton] có nhãn "Cài đặt" (cột trái Thị trấn).
  final bool asRoundButton;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (asRoundButton) {
      return GameRoundButton(
        icon: Icons.settings_rounded,
        color: AppTheme.plum,
        label: 'Cài đặt',
        tooltip: 'Cài đặt',
        onPressed: () {
          ref.read(soundServiceProvider).playSwoosh();
          showSettingsDialog(context);
        },
      );
    }
    return Tooltip(
      message: 'Cài đặt',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          ref.read(soundServiceProvider).playSwoosh();
          showSettingsDialog(context);
        },
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: AppTheme.plum,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
          ),
          child: const Icon(
            Icons.settings_rounded,
            color: Colors.white,
            size: 26,
          ),
        ),
      ),
    );
  }
}

Future<void> showSettingsDialog(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const SettingsDialog());

class SettingsDialog extends ConsumerStatefulWidget {
  const SettingsDialog({super.key});

  @override
  ConsumerState<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends ConsumerState<SettingsDialog> {
  bool? _sfx;
  bool? _music;
  String? _characterName;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sfx = await ref.read(soundServiceProvider).isEnabled();
    final music = await ref.read(musicServiceProvider).storedEnabled();
    final db = ref.read(databaseProvider);
    final childId = await db.activeChildId();
    String? name;
    if (childId != null) {
      name =
          (await OnboardingService(db: db).loadProfile(childId))?.name ??
          (await db.childrenDao.getAllChildren())
              .where((c) => c.id == childId)
              .map((c) => c.name)
              .firstOrNull;
    }
    if (!mounted) return;
    setState(() {
      _sfx = sfx;
      _music = music;
      _characterName = name;
    });
  }

  Future<void> _setSfx(bool v) async {
    setState(() => _sfx = v);
    final sound = ref.read(soundServiceProvider);
    await sound.setEnabled(v);
    if (v) sound.playTap(); // nghe thử
  }

  Future<void> _setMusic(bool v) async {
    setState(() => _music = v);
    await ref.read(musicServiceProvider).setEnabled(v);
  }

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đăng xuất?'),
        content: const Text(
          'Dữ liệu và tiến độ sẽ được lưu lên máy chủ trước khi đăng xuất. '
          'Đăng nhập lại để tải về và tiếp tục chơi.',
        ),
        actions: [
          TextButton(
            key: const Key('settings-logout-cancel'),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            key: const Key('settings-logout-confirm'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (!await saveThenSignOut(context, ref) || !mounted) return;
    final router = GoRouter.of(context);
    Navigator.of(context).pop(); // đóng hộp Cài đặt
    router.go('${LoginScreen.route}?out=1');
  }

  void _relogin() {
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    router.push(LoginScreen.route);
  }

  Widget _accountCard() {
    final auth = ref.watch(authProvider);
    final expired =
        auth.signedIn &&
        ref.watch(syncControllerProvider.select((s) => s.status)) ==
            SyncStatus.needsLogin;
    final name = (_characterName ?? '').trim();
    return Container(
      key: const Key('settings-account-card'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const CircleAvatar(
            key: Key('settings-avatar'),
            radius: 22,
            backgroundColor: Color(0xFFE9DDF3),
            child: Icon(Icons.person_rounded, color: AppTheme.plum, size: 28),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name.isEmpty ? 'Nhân vật' : name,
                  key: const Key('settings-character-name'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.plum,
                  ),
                ),
                Text(
                  'Tài khoản: ${auth.email ?? ''}',
                  key: const Key('settings-email'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: Colors.black54),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            key: Key(expired ? 'settings-relogin' : 'settings-logout'),
            onPressed: expired ? _relogin : _logout,
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFD64545),
              side: const BorderSide(color: Color(0xFFD64545), width: 2),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 38),
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
            child: Text(expired ? 'Đăng nhập lại' : 'Đăng xuất'),
          ),
        ],
      ),
    );
  }

  Widget _switch(
    Key key,
    IconData icon,
    String title,
    bool? value,
    ValueChanged<bool> onChanged,
  ) => SwitchListTile(
    key: key,
    dense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
    secondary: Icon(icon, color: AppTheme.plum),
    title: Text(
      title,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
    ),
    value: value ?? true,
    onChanged: value == null ? null : onChanged,
  );

  @override
  Widget build(BuildContext context) {
    return Dialog(
      key: const Key('settings-dialog'),
      backgroundColor: AppTheme.cream,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Cài đặt',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.plum,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('settings-close'),
                    tooltip: 'Đóng',
                    icon: const Icon(Icons.close_rounded),
                    color: AppTheme.plum,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              _accountCard(),
              const SizedBox(height: 6),
              _switch(
                const Key('toggle-sfx'),
                Icons.music_note_rounded,
                'Âm thanh',
                _sfx,
                _setSfx,
              ),
              _switch(
                const Key('toggle-music'),
                Icons.library_music_rounded,
                'Nhạc nền',
                _music,
                _setMusic,
              ),
              const SyncSection(),
            ],
          ),
        ),
      ),
    );
  }
}
