/// Định nghĩa 5 khu của Thị trấn Diệu Kỳ (T1-12) + bản đồ v2 (A2)
/// + bản đồ v3b (C).
///
/// Tên khu theo DESIGN.md ("Phòng và thị trấn"); thứ tự khu = thứ tự
/// chặng trong đề ngày ([Strand.all]: Lôgic, Số học, Con số, Hình học,
/// Tổ hợp).
///
/// Hình khu là file SVG vẽ mới cùng phong cách pastel mềm, viền trắng
/// kiểu sticker (PLAN điểm (k)) — từ A2, màn Thị trấn dùng bản đồ
/// phong cách v2/v3b nên SVG không còn hiện trên màn (công trình trên
/// nền là hình nhận diện); 5 file SVG + dòng manifest giữ nguyên để
/// sau dùng lại nếu cần, không xóa.
///
/// Từ A2, mỗi khu gắn với MỘT công trình trên nền thị trấn
/// (khung 1600x900): vùng bấm là hình chữ nhật của công trình đó
/// (tọa độ tỉ lệ 0..1 so với khung nền, xem `docs/ASSETS.md`).
/// Nhà hồng là nhà của bé — bấm vào thì về Phòng, không phải một
/// khu toán.
///
/// Map mảng ↔ công trình (v3b, giữ nguyên như A2):
/// - Lôgic → Lâu đài Lôgic (xanh đá, có cờ);
///   Số học → Tiệm bánh Số học (vàng, biển bánh sừng bò);
///   Hình học → Vườn Hình học (bồn cây + đồ chơi khối).
/// - Con số → Tháp Con số (vàng, đồng hồ) và Tổ hợp → Hội chợ
///   Tổ hợp (lều sọc + vòng quay): ở v2 hai chỗ này là CHƯA CHẮC
///   (trong ảnh v2 không có tháp hay hội chợ nên tạm map Con số →
///   cửa hàng thú cưng, Tổ hợp → tiệm quần áo). Bản v3b đã vẽ
///   đúng 2 công trình này nên map trên là map trực tiếp theo tên
///   công trình — không còn là loại trừ nữa. Nếu chủ dự án đổi ý
///   thì đổi ở đây, không đổi code.
library;

import 'dart:ui';

import '../../core/database/tables.dart';

/// Một khu trong Thị trấn: công trình trên bản đồ dẫn vào chặng
/// tương ứng của đề ngày.
class TownArea {
  const TownArea({
    required this.strand,
    required this.name,
    required this.asset,
    required this.color,
    required this.lot,
  });

  /// Mảng của khu (cũng là mảng của chặng cùng vị trí trong đề ngày).
  final String strand;

  /// Tên khu, hiện trên nhãn dán ở công trình.
  final String name;

  /// Đường dẫn asset SVG của biểu tượng khu (T1-12; từ A2 không còn
  /// hiện trên màn Thị trấn — công trình trên nền là hình nhận diện).
  final String asset;

  /// Màu pastel của khu (giá trị màu ARGB): dùng làm viền nhãn dán
  /// trên bản đồ.
  final int color;

  /// Đa giác vùng bấm: ôm đúng ô đất của công trình (kể cả phần mái,
  /// chóp nhô lên trên ô đất), KHÔNG lấn ra mặt đường hay ô đất bên
  /// cạnh. Tọa độ px trên khung nền 1600x900, theo chiều kim đồng hồ.
  final List<Offset> lot;

  /// Hình chữ nhật bao [lot], tọa độ tỉ lệ 0..1 so với khung nền
  /// 1600x900 (left, top, width, height).
  Rect get building => lotBounds(lot);
}

/// Hình chữ nhật bao đa giác [lot] (px khung 1600x900), đổi về tỉ lệ
/// 0..1 của khung.
Rect lotBounds(List<Offset> lot) {
  var l = double.infinity, t = double.infinity;
  var r = -double.infinity, b = -double.infinity;
  for (final p in lot) {
    if (p.dx < l) l = p.dx;
    if (p.dy < t) t = p.dy;
    if (p.dx > r) r = p.dx;
    if (p.dy > b) b = p.dy;
  }
  return Rect.fromLTRB(l / 1600, t / 900, r / 1600, b / 900);
}

/// Điểm [p] (px khung 1600x900) có nằm trong đa giác [lot] không
/// (thuật toán tia, biên tính là trong).
bool lotContains(List<Offset> lot, Offset p) {
  var inside = false;
  for (var i = 0, j = lot.length - 1; i < lot.length; j = i++) {
    final a = lot[i], c = lot[j];
    if ((a.dy > p.dy) != (c.dy > p.dy) &&
        p.dx < (c.dx - a.dx) * (p.dy - a.dy) / (c.dy - a.dy) + a.dx) {
      inside = !inside;
    }
  }
  return inside;
}

/// 5 khu theo đúng thứ tự chặng của đề ngày.
///
/// Vùng bấm mỗi khu là đa giác [TownArea.lot] ôm đúng ô đất đang hiển
/// thị trên nền v3b (đo 29/11 trên `town_v3.webp` 1600x900): bấm ra mặt
/// đường hay ô đất bên cạnh thì không vào khu nào.
const List<TownArea> townAreas = [
  TownArea(
    strand: Strand.logic,
    name: 'Lâu đài Lôgic',
    asset: 'assets/images/area_logic.svg',
    color: 0xFFC9B8F0,
    // Lô Lâu đài xanh đá (tường thành + chóp tháp).
    lot: [
      Offset(148, 172),
      Offset(300, 60),
      Offset(330, 10),
      Offset(560, 10),
      Offset(640, 110),
      Offset(662, 152),
      Offset(375, 300),
    ],
  ),
  TownArea(
    strand: Strand.arith,
    name: 'Tiệm bánh Số học',
    asset: 'assets/images/area_arith.svg',
    color: 0xFFFFD9C0,
    // Lô Tiệm bánh vàng (cả vườn cây bên trái tiệm).
    lot: [
      Offset(85, 430),
      Offset(320, 330),
      Offset(360, 305),
      Offset(600, 310),
      Offset(695, 480),
      Offset(470, 618),
    ],
  ),
  TownArea(
    strand: Strand.number,
    name: 'Tháp Con số',
    asset: 'assets/images/area_number.svg',
    color: 0xFFBFE0F5,
    // Lô Tháp vàng có đồng hồ (cả sân chơi trong rào). V2 map
    // tạm sang cửa hàng thú cưng (CHƯA CHẮC); v3b có tháp thật
    // nên map trực tiếp — xem chú thích đầu file.
    lot: [
      Offset(575, 305),
      Offset(700, 225),
      Offset(715, 10),
      Offset(815, 10),
      Offset(830, 165),
      Offset(880, 155),
      Offset(1055, 245),
      Offset(745, 398),
    ],
  ),
  TownArea(
    strand: Strand.geo,
    name: 'Vườn Hình học',
    asset: 'assets/images/area_geo.svg',
    color: 0xFFBFE8CF,
    // Lô Vườn: bồn cây + đồ chơi khối lập phương/kim tự tháp/cầu.
    lot: [
      Offset(513, 663),
      Offset(740, 560),
      Offset(800, 540),
      Offset(1000, 648),
      Offset(770, 785),
    ],
  ),
  TownArea(
    strand: Strand.comb,
    name: 'Hội chợ Tổ hợp',
    asset: 'assets/images/area_comb.svg',
    color: 0xFFFFD166,
    // CHỈ lô lều sọc. Lô vòng quay ngựa gỗ bên kia đường KHÔNG thuộc
    // vùng bấm (sửa 29/11 theo góp ý chủ dự án).
    // V2 map tạm sang tiệm quần áo (CHƯA CHẮC); v3b có hội chợ
    // thật nên map trực tiếp — xem chú thích đầu file.
    lot: [
      Offset(870, 92),
      Offset(1000, 20),
      Offset(1050, 0),
      Offset(1240, 0),
      Offset(1385, 115),
      Offset(1155, 215),
    ],
  ),
];

/// Nhà hồng của bé trên nền thị trấn v3b (góc trái dưới, có hàng rào
/// trắng): bấm vào thì về Phòng. Tọa độ tỉ lệ 0..1 so với khung nền
/// 1600x900, đa giác ôm lô nhà hồng (không lấn ra đường).
const List<Offset> roomBuildingLot = [
  Offset(0, 640),
  Offset(200, 560),
  Offset(350, 640),
  Offset(610, 830),
  Offset(560, 900),
  Offset(0, 900),
];

/// Hình chữ nhật bao [roomBuildingLot], tỉ lệ 0..1 khung 1600x900.
final Rect roomBuildingRect = lotBounds(roomBuildingLot);

/// Đường dẫn asset PNG nền thị trấn v3b (C, 1600x900, đường + vỉa hè
/// TRỐNG — không vẽ sẵn xe/người; app vẽ lớp động chạy theo đường).
const String townBackgroundAsset = 'assets/images/backgrounds/town_v3.webp';

/// Đường dẫn asset PNG 17 lớp động trên bản đồ thị trấn v3b (C):
/// mây ×3, xe ×4 (2 xe × 2 hướng dr/ur), người ×8 (2 người × 2
/// hướng × 2 khung bước chân a/b), cây ×2. Dùng để test golden nạp
/// trước ảnh (mẫu `room_golden_test.dart`) — phải khớp các spec
/// trong `town_map.dart`.
///
/// Xe/người chỉ hiện 1 biến thể tại một thời điểm (theo hướng đang
/// đi + khung bước chân); `ur` là góc nhìn từ sau — xem
/// `town_roads.dart`. Không còn đài phun nước (thị trấn v3b có ao,
/// không có đài phun); 4 file nhìn ngang cũ (car_01, car_02,
/// person_01, person_02) không dùng nữa — Claude git rm (xem
/// HANDOVER), town_v2.webp + fountain.webp giữ lại trong manifest
/// vì file vẫn còn (như tiền lệ town_01.jpg).
const List<String> townLayerAssets = [
  'assets/images/town/cloud_01.webp',
  'assets/images/town/cloud_02.webp',
  'assets/images/town/cloud_03.webp',
  'assets/images/town/car_01_dr.webp',
  'assets/images/town/car_01_ur.webp',
  'assets/images/town/car_02_dr.webp',
  'assets/images/town/car_02_ur.webp',
  'assets/images/town/person_01_dr_a.webp',
  'assets/images/town/person_01_dr_b.webp',
  'assets/images/town/person_01_ur_a.webp',
  'assets/images/town/person_01_ur_b.webp',
  'assets/images/town/person_02_dr_a.webp',
  'assets/images/town/person_02_dr_b.webp',
  'assets/images/town/person_02_ur_a.webp',
  'assets/images/town/person_02_ur_b.webp',
  'assets/images/town/tree_01.webp',
  'assets/images/town/tree_02.webp',
];
