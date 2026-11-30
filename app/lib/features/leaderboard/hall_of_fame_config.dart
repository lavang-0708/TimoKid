/// Cấu hình Bảng vinh danh: cờ hình vẽ, icon nút và (sau này) vị trí Đài
/// vinh danh trên bản đồ Thị trấn.
library;

import 'dart:ui';

/// Màn Bảng vinh danh dùng ảnh `hall_of_fame_bg.webp` làm nền (đã giao).
const bool hallOfFameScreenArtReady = true;

/// Công trình Đài vinh danh trên bản đồ Thị trấn. CHỜ nền `town_v3.webp` mới
/// (họa sĩ đang vẽ lại, ô đất vòng quay ở góc trên phải); khi nền về thì đổi
/// thành `true`. Mã vẽ + vùng bấm đã viết đủ, chỉ bị cờ này tắt.
const bool hallOfFameArtReady = true;

/// Ảnh nền màn Bảng vinh danh (1600x900), chỉ dùng khi
/// [hallOfFameScreenArtReady].
const String hallOfFameBackgroundAsset =
    'assets/images/backgrounds/hall_of_fame_bg.webp';

/// Ảnh Đài vinh danh trên bản đồ (1024x640, trong suốt; phần có hình
/// x 186–839, y 42–601, chân bục y ≈ 600), chỉ dùng khi [hallOfFameArtReady].
const String hallOfFameBuildingAsset =
    'assets/images/town/hall_of_fame_building.webp';

/// Icon nút "Vinh danh" trên Thị trấn.
const String leaderboardIconAsset = 'assets/images/ui/ui_icon_leaderboard.webp';

/// Hộp phần có hình của [hallOfFameBuildingAsset] (px trong ảnh 1024x640).
const Rect hallOfFameBuildingArt = Rect.fromLTRB(186, 42, 839, 601);

/// Hình chữ nhật mà phần có hình của Đài phải phủ đúng trên khung thị trấn
/// 1600x900 (x, y, rộng, cao): tỉ lệ 215/653 ≈ 0,40.
const Rect hallOfFameTownArtRect = Rect.fromLTWH(1385, 100, 215, 185);

/// Tỉ lệ thu của ảnh Đài (px khung / px ảnh).
const double hallOfFameTownScale = 215 / 653;

/// Khung CẢ ảnh `hall_of_fame_building.webp` trên khung thị trấn (px).
const double hallOfFameTownLeft = 1385 - 186 * hallOfFameTownScale;
const double hallOfFameTownTop = 100 - 42 * hallOfFameTownScale;
const double hallOfFameTownWidth = 1024 * hallOfFameTownScale;
const double hallOfFameTownHeight = 640 * hallOfFameTownScale;

/// Vùng bấm Đài vinh danh: lô vòng quay ở góc trên phải (px khung 1600x900).
const List<Offset> hallOfFameTownLot = [
  Offset(1300, 150),
  Offset(1390, 95),
  Offset(1600, 95),
  Offset(1600, 330),
  Offset(1560, 345),
  Offset(1330, 345),
];

/// Tâm biển "Vinh danh" (khung 1600x900).
const Offset hallOfFameTownSignAnchor = Offset(1450, 300);
