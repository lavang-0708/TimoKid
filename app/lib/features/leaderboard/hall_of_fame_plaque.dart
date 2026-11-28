/// Biển giữ chỗ "Đài vinh danh" trên bản đồ Thị trấn khi chưa có hình vẽ
/// ([hallOfFameArtReady] = false): cúp vẽ bằng code trong tấm biển bo tròn.
/// Vẽ bằng `CustomPaint` (không dùng font icon) nên hiện được cả trong test.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class HallOfFamePlaque extends StatelessWidget {
  const HallOfFamePlaque({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF9B7BBD), Color(0xFF6C4C8C)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [
          BoxShadow(
            color: Color(0x55000000),
            blurRadius: 6,
            offset: Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
      child: Column(
        children: [
          const Expanded(
            child: CustomPaint(painter: _TrophyPainter(), size: Size.infinite),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'Đài vinh danh',
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrophyPainter extends CustomPainter {
  const _TrophyPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final c = Offset(size.width / 2, size.height / 2);
    final gold = Paint()..color = const Color(0xFFF2B632);
    final dark = Paint()..color = const Color(0xFFC98A10);
    final u = s / 10;
    // Hai quai.
    final handle = Paint()
      ..color = const Color(0xFFC98A10)
      ..style = PaintingStyle.stroke
      ..strokeWidth = u * 0.8;
    canvas.drawArc(
      Rect.fromCenter(
        center: c.translate(-u * 3.3, -u * 1.6),
        width: u * 3,
        height: u * 3,
      ),
      1.57,
      3.14,
      false,
      handle,
    );
    canvas.drawArc(
      Rect.fromCenter(
        center: c.translate(u * 3.3, -u * 1.6),
        width: u * 3,
        height: u * 3,
      ),
      -1.57,
      3.14,
      false,
      handle,
    );
    // Chén.
    final cup = Path()
      ..moveTo(c.dx - u * 3.2, c.dy - u * 4)
      ..lineTo(c.dx + u * 3.2, c.dy - u * 4)
      ..quadraticBezierTo(c.dx + u * 3, c.dy + u * 1.5, c.dx, c.dy + u * 2)
      ..quadraticBezierTo(
        c.dx - u * 3,
        c.dy + u * 1.5,
        c.dx - u * 3.2,
        c.dy - u * 4,
      )
      ..close();
    canvas.drawPath(cup, gold);
    // Cuống + đế.
    canvas.drawRect(
      Rect.fromCenter(
        center: c.translate(0, u * 2.8),
        width: u * 1.2,
        height: u * 1.6,
      ),
      dark,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: c.translate(0, u * 4.2),
          width: u * 4.6,
          height: u * 1.4,
        ),
        Radius.circular(u * 0.5),
      ),
      gold,
    );
    // Ngôi sao nhỏ trên chén.
    final star = Path();
    final sc = c.translate(0, -u * 1.4);
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? u * 1.5 : u * 0.65;
      final a = -1.5708 + i * 0.62832;
      final p = Offset(sc.dx + r * math.cos(a), sc.dy + r * math.sin(a));
      i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
    }
    star.close();
    canvas.drawPath(star, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
