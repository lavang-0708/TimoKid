/// Màn khởi động (góp ý 21/11): mở app thì hiện logo + thanh tải nhanh
/// (~1,8 giây) rồi mới vào màn đầu (mở đầu / nở trứng / Phòng), như game.
///
/// Hiệu ứng là một lượt rồi dừng (không lặp) nên `pumpAndSettle` vẫn
/// dừng được; khi cổng [AnimationGate] tắt (test) thì chuyển ngay.
/// Logo và nền là ảnh lô 6 (`ui_logo.webp`, `ui_splash_bg.webp`).
library;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/animation/animation_gate.dart';
import '../../core/widgets/game_ui.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.next});

  static const String route = '/splash';

  /// Route đi tiếp sau màn khởi động.
  final String next;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void initState() {
    super.initState();
    if (!AnimationGate.enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _go());
      return;
    }
    // Chưa chạy hoạt ảnh ngay: chờ khung hình ngang thật (xem [build]).
    // Nạp trước ảnh nền Phòng/Thị trấn trong lúc chờ để vào màn sau mượt.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final p in [
        'assets/images/backgrounds/room_v3.webp',
        'assets/images/backgrounds/town_v3.webp',
      ]) {
        precacheImage(AssetImage(p), context, onError: (_, _) {});
      }
    });
  }

  void _go() {
    if (!mounted) return;
    context.go(widget.next);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Đã bắt đầu đếm 1,8 giây chưa.
  bool _started = false;

  @override
  Widget build(BuildContext context) {
    // Máy tính bảng (góp ý 22/11, ảnh chụp): lúc mở app, khung hình đầu
    // còn kích thước DỌC trong khi màn đã xoay NGANG — màn chờ vẽ theo
    // khung dọc nên chỉ phủ một phần, phần còn lại trắng. Chưa ngang thì
    // chỉ phủ màu nền; khi kích thước ngang về mới vẽ logo và bắt đầu
    // đếm giờ.
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width >= size.height;
    if (landscape && !_started && AnimationGate.enabled) {
      _started = true;
      _c.forward().whenComplete(_go);
    }
    if (!landscape) {
      return const ColoredBox(
        key: Key('splash-screen'),
        color: Color(0xFFFFE3F0),
        child: SizedBox.expand(),
      );
    }
    return Scaffold(
      key: const Key('splash-screen'),
      backgroundColor: const Color(0xFFFFE3F0),
      // Góp ý 24/11 (máy tính bảng, "màn chia 2, nửa hồng"): Container có
      // con là Column chỉ rộng bằng con rộng nhất (logo), nên ảnh nền chỉ
      // phủ một dải giữa. Ép phủ kín màn.
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          color: Color(0xFFFFE3F0),
          image: DecorationImage(
            image: AssetImage('$uiArt/ui_splash_bg.webp'),
            fit: BoxFit.cover,
          ),
        ),
        child: SafeArea(
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final t = _c.value;
              final pop = Curves.elasticOut.transform((t / 0.45).clamp(0, 1));
              return Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Spacer(),
                  Transform.scale(scale: 0.6 + 0.4 * pop, child: const _Logo()),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: 220,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        key: const Key('splash-progress'),
                        value: AnimationGate.enabled ? t : 1,
                        minHeight: 12,
                        backgroundColor: const Color(0x66FFFFFF),
                        color: const Color(0xFFFF9EB5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('Đang vào thị trấn…', style: gameOutlinedText(14)),
                  const Spacer(),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Logo TimoKid (ảnh lô 6: chữ + bé gái, bé trai, 3 pet) + khẩu hiệu.
class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          '$uiArt/ui_logo.webp',
          key: const Key('splash-title'),
          height: 190,
          semanticLabel: 'TimoKid',
        ),
        Text('Học toán TIMO mà chơi', style: gameOutlinedText(16)),
      ],
    );
  }
}
