/// Cấu hình Bảng vinh danh: cờ hình vẽ, icon nút và (sau này) vị trí Đài
/// vinh danh trên bản đồ Thị trấn.
library;

import 'dart:ui';

/// Họa sĩ đã giao nền `hall_of_fame_bg.webp` (1600x900) chưa. Khi bật,
/// màn Bảng vinh danh dùng ảnh đó làm nền thay cho nền kem trơn.
const bool hallOfFameArtReady = false;

/// Ảnh nền màn Bảng vinh danh (1600x900), chỉ dùng khi [hallOfFameArtReady].
const String hallOfFameBackgroundAsset =
    'assets/images/backgrounds/hall_of_fame_bg.webp';

/// Icon nút "Vinh danh" trên Thị trấn. Tạm dùng huy chương vàng; khi họa sĩ
/// giao `ui_icon_leaderboard.webp` thì đổi đường dẫn này (một chỗ duy nhất).
const String leaderboardIconAsset = 'assets/images/ui/medal_gold.webp';

// TODO(hall-of-fame-map): họa sĩ đang vẽ lại bố cục bản đồ. Khi có, đặt ở
// đây đa giác ô đất (px khung 1600x900) và điểm tâm biển của Đài vinh danh
// rồi nối vào `town_map.dart` (_tapZones + _signs). CHƯA hiện gì trên bản đồ.
const List<Offset> hallOfFameTownLot = [];
const Offset hallOfFameTownSignAnchor = Offset.zero;
