/// Màn chờ vui sau đăng nhập: "Đang vào Thị trấn…" khi app tải dữ liệu của
/// bé từ máy chủ. Nền là ảnh Thị trấn, logo nảy nhẹ, ba chấm chạy. Không có
/// ảnh mới; hiệu ứng lặp chỉ chạy khi [AnimationGate] bật (test tắt).
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/animation/animation_gate.dart';
import '../../core/widgets/game_ui.dart';

class TownLoading extends StatefulWidget {
  const TownLoading({super.key});

  @override
  State<TownLoading> createState() => _TownLoadingState();
}

class _TownLoadingState extends State<TownLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void initState() {
    super.initState();
    if (AnimationGate.enabled) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      key: const Key('town-loading'),
      fit: StackFit.expand,
      children: [
        Image.asset(
          'assets/images/backgrounds/town_v3.webp',
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const ColoredBox(color: Color(0xFF9ED8F5)),
        ),
        const ColoredBox(color: Color(0x66FFFFFF)),
        Center(
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final t = _c.value * 2 * math.pi;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform.translate(
                    offset: Offset(0, -10 * math.sin(t).abs()),
                    child: Transform.rotate(
                      angle: 0.06 * math.sin(t),
                      child: Image.asset(
                        '$uiArt/ui_logo.webp',
                        height: 90,
                        errorBuilder: (_, _, _) =>
                            const Icon(Icons.pets_rounded, size: 64),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Đang vào Thị trấn…',
                    key: Key('login-restoring'),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF4A2A5C),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < 3; i++)
                        Container(
                          width: 10,
                          height: 10,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF8A80),
                            shape: BoxShape.circle,
                          ),
                          transform: Matrix4.translationValues(
                            0,
                            -6 * math.max(0, math.sin(t - i * 0.8)),
                            0,
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
