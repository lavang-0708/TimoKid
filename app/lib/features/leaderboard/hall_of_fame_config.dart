/// Cấu hình Đài vinh danh (Bảng vinh danh): cờ hình vẽ + vị trí trên bản
/// đồ Thị trấn (khung 1600x900).
///
/// Khi [hallOfFameArtReady] = false, bản đồ vẽ một biển cúp bằng code
/// (rect [hallOfFamePlaque*]) và màn Bảng vinh danh dùng nền kem trơn.
/// Khi họa sĩ giao `hall_of_fame_building.webp` (1024x640, trong suốt, chân
/// tòa y≈600) và `hall_of_fame_bg.webp` (1600x900), bật cờ và chỉnh lại các
/// hằng `hallOfFameTown*` (vị trí còn TBD, chưa ghép thử trên bản đồ).
library;

/// Hình Đài vinh danh đã vẽ xong chưa.
const bool hallOfFameArtReady = false;

/// Ảnh nền màn Bảng vinh danh (1600x900), chỉ dùng khi [hallOfFameArtReady].
const String hallOfFameBackgroundAsset =
    'assets/images/backgrounds/hall_of_fame_bg.webp';

/// Ảnh công trình trên bản đồ (1024x640), chỉ dùng khi [hallOfFameArtReady].
const String hallOfFameBuildingAsset =
    'assets/images/town/hall_of_fame_building.webp';

/// Biển giữ chỗ (khi chưa có hình): bãi cỏ giữa khối sân chơi, dưới Hội chợ
/// (hết y 380) và trên Đấu trường (từ y 536), không đè công trình hay đường.
const double hallOfFamePlaqueLeft = 1105;
const double hallOfFamePlaqueTop = 395;
const double hallOfFamePlaqueWidth = 150;
const double hallOfFamePlaqueHeight = 110;

/// TBD: khung ảnh công trình thật trên bản đồ (khung 1600x900), tỉ lệ
/// 1024x640 thu 0,32. Chỉnh sau khi ghép thử với ảnh thật.
const double hallOfFameTownLeft = 1040;
const double hallOfFameTownTop = 320;
const double hallOfFameTownWidth = 328;
const double hallOfFameTownHeight = 205;

/// TBD: tâm biển tên khi có hình thật.
const double hallOfFameTownSignX = 1204;
const double hallOfFameTownSignY = 505;

/// Icon nút "Vinh danh" trên Thị trấn. Tạm dùng huy chương vàng; khi họa sĩ
/// giao `ui_icon_leaderboard.webp` thì đổi đường dẫn này (một chỗ duy nhất).
const String leaderboardIconAsset = 'assets/images/ui/medal_gold.webp';
