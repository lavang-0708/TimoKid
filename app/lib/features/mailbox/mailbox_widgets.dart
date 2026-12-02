/// Giao diện hộp thư (T3-06): nút trên HUD Phòng có chấm đỏ, danh sách
/// thư, và thư có hiệu ứng mở quà.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../character/kid_assets.dart';
import '../character/kid_look_service.dart';
import '../onboarding/onboarding_service.dart';
import '../shop/shop_catalog.dart';
import '../shop/shop_screen.dart' show ShopItemArt;
import '../sound/sound_service.dart';
import '../../core/database/app_database.dart';
import '../../core/database/database_provider.dart';
import '../../core/sync/sync_providers.dart';
import '../../core/widgets/game_ui.dart';
import 'mailbox_service.dart';

/// Nút hộp thư trên HUD; [showDot] vẽ chấm đỏ khi còn thư chưa mở.
class MailHudButton extends StatelessWidget {
  const MailHudButton({
    super.key,
    required this.onPressed,
    required this.showDot,
  });

  final VoidCallback onPressed;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GameRoundButton(
          icon: Icons.mail_rounded,
          color: const Color(0xFF4FA3E0),
          label: 'Hộp thư',
          tooltip: 'Hộp thư',
          onPressed: onPressed,
        ),
        if (showDot)
          Positioned(
            right: 0,
            top: 0,
            child: Container(
              key: const Key('mail-red-dot'),
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: const Color(0xFFE53935),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
      ],
    );
  }
}

/// Mở hộp thư của bé; xong (đóng) thì chạy tiếp để HUD tải lại số dư/chấm đỏ.
Future<void> showMailboxDialog(BuildContext context, String childId) =>
    showDialog<void>(
      context: context,
      builder: (_) => MailboxDialog(childId: childId),
    );

class MailboxDialog extends ConsumerStatefulWidget {
  const MailboxDialog({super.key, required this.childId});

  final String childId;

  @override
  ConsumerState<MailboxDialog> createState() => _MailboxDialogState();
}

class _MailboxDialogState extends ConsumerState<MailboxDialog> {
  List<Message>? _letters;

  MailboxService get _service => MailboxService(
    db: ref.read(databaseProvider),
    client: ref.read(neonClientProvider),
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await _service.list(widget.childId);
    if (mounted) setState(() => _letters = list);
  }

  Future<void> _open(Message m) async {
    final equipped = await showDialog<bool>(
      context: context,
      builder: (_) => MailLetterDialog(messageId: m.id),
    );
    if (!mounted) return;
    // Bé đã "Mặc thử ngay": đóng luôn hộp thư để Phòng hiện bộ đồ mới.
    if (equipped == true) {
      Navigator.of(context).pop();
      return;
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final letters = _letters;
    return Dialog(
      key: const Key('mailbox-dialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 360),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Hộp thư',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Flexible(
                child: letters == null
                    ? const Padding(
                        padding: EdgeInsets.all(16),
                        child: CircularProgressIndicator(),
                      )
                    : letters.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'Chưa có thư nào.',
                          key: Key('mailbox-empty'),
                        ),
                      )
                    : ListView(
                        shrinkWrap: true,
                        children: [
                          for (final m in letters)
                            _MailTile(m: m, onTap: () => _open(m)),
                        ],
                      ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: const Key('mailbox-close'),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Đóng'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Một lá thư: lời nhắn, và nếu có quà thì nút "Mở quà" với hiệu ứng mở.
class MailLetterDialog extends ConsumerStatefulWidget {
  const MailLetterDialog({super.key, required this.messageId});

  final String messageId;

  @override
  ConsumerState<MailLetterDialog> createState() => _MailLetterDialogState();
}

class _MailLetterDialogState extends ConsumerState<MailLetterDialog> {
  Message? _msg;
  bool _opening = false;
  ClaimResult? _result;
  String? _error;

  MailboxService get _service => MailboxService(
    db: ref.read(databaseProvider),
    client: ref.read(neonClientProvider),
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final service = _service;
    await service.markRead(widget.messageId);
    final m = await service.get(widget.messageId);
    if (mounted) setState(() => _msg = m);
    // Gửi trạng thái "đã mở" lên server (không chờ, không ném lỗi).
    ref.read(syncControllerProvider.notifier).syncSoon();
  }

  Future<void> _openGift() async {
    setState(() {
      _opening = true;
      _error = null;
    });
    final r = await _service.claim(widget.messageId);
    if (!mounted) return;
    if (r.status == ClaimStatus.failed) {
      setState(() {
        _opening = false;
        _error = 'Chưa mở được quà. Kiểm tra mạng rồi thử lại nhé.';
      });
      return;
    }
    final m = await _service.get(widget.messageId);
    if (!mounted) return;
    ref.read(soundServiceProvider).playGiftOpen();
    setState(() {
      _opening = false;
      _result = r;
      _msg = m;
    });
    ref.read(syncControllerProvider.notifier).syncSoon();
  }

  @override
  Widget build(BuildContext context) {
    final m = _msg;
    return Dialog(
      key: const Key('mail-letter-dialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 520),
        child: m == null
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            : Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              m.body,
                              key: const Key('mail-letter-body'),
                              style: const TextStyle(fontSize: 18),
                            ),
                            if (m.hasGift) ...[
                              const SizedBox(height: 10),
                              _giftArea(m),
                            ],
                          ],
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        key: const Key('mail-letter-close'),
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Đóng'),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _giftArea(Message m) {
    final r = _result;
    if (r != null && r.status == ClaimStatus.claimed) {
      return _GiftReveal(
        result: r,
        childId: m.childId,
        onEquipped: () => Navigator.of(context).pop(true),
        onClose: () => Navigator.of(context).pop(),
      );
    }
    if (m.claimedAt != null) {
      final itemId = m.giftItemId;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Quà đã nhận rồi.',
            key: Key('mail-gift-claimed'),
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          if (itemId != null)
            _GiftItemView(
              childId: m.childId,
              itemId: itemId,
              nameKey: const Key('mail-gift-claimed-item'),
            ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          key: const Key('mail-gift-teaser'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          decoration: BoxDecoration(
            color: _giftBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _giftAmber, width: 2),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.card_giftcard_rounded, size: 44, color: _giftAmber),
              SizedBox(width: 10),
              Text(
                'Thư có kèm quà',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          key: const Key('mail-gift-open-button'),
          style: FilledButton.styleFrom(
            backgroundColor: _giftAmber,
            foregroundColor: Colors.white,
            minimumSize: const Size(180, 48),
            textStyle: const TextStyle(
              fontFamily: 'Nunito',
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
            ),
          ),
          onPressed: _opening ? null : _openGift,
          icon: const Icon(Icons.card_giftcard_rounded),
          label: Text(_opening ? 'Đang mở...' : 'Mở quà'),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              _error!,
              key: const Key('mail-gift-error'),
              style: const TextStyle(color: Color(0xFFC62828)),
            ),
          ),
      ],
    );
  }
}

const Color _giftAmber = Color(0xFFF0A23B);
const Color _giftBg = Color(0xFFFFF4DC);

/// Một dòng thư trong danh sách. Thư có quà chưa nhận nổi bật màu hổ phách
/// và CHỈ ghi "Có quà" (không lộ quà là gì).
class _MailTile extends StatelessWidget {
  const _MailTile({required this.m, required this.onTap});

  final Message m;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final unopened = m.openedAt == null;
    final giftPending = m.hasGift && m.claimedAt == null;
    final giftClaimed = m.hasGift && m.claimedAt != null;
    final Widget leading;
    if (giftPending) {
      leading = Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _giftAmber,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.card_giftcard_rounded, color: Colors.white),
          ),
          if (unopened)
            Positioned(
              right: -3,
              top: -3,
              child: Container(
                key: Key('mail-tile-dot-${m.id}'),
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: const Color(0xFFE53935),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
        ],
      );
    } else if (giftClaimed) {
      leading = const Icon(Icons.drafts_rounded, color: Colors.grey);
    } else {
      leading = Icon(
        unopened ? Icons.mark_email_unread_rounded : Icons.drafts_rounded,
        color: unopened ? const Color(0xFFE53935) : Colors.grey,
      );
    }
    final subtitle = giftPending
        ? const Text(
            'Có quà',
            key: Key('mail-tile-gift-label'),
            style: TextStyle(
              color: Color(0xFFB36B00),
              fontWeight: FontWeight.w800,
            ),
          )
        : giftClaimed
        ? const Text('Đã nhận quà', style: TextStyle(color: Colors.grey))
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: ListTile(
        key: Key('mail-tile-${m.id}'),
        dense: !giftPending,
        tileColor: giftPending ? _giftBg : null,
        shape: giftPending
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: _giftAmber, width: 2),
              )
            : null,
        leading: leading,
        title: Text(m.body, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: subtitle,
        onTap: onTap,
      ),
    );
  }
}

/// Món đồ của quà: ảnh thật + tên tiếng Việt (tra theo dáng của bé).
class _GiftItemView extends ConsumerStatefulWidget {
  const _GiftItemView({
    required this.childId,
    required this.itemId,
    required this.nameKey,
    this.showInWardrobe = false,
    this.horizontal = false,
  });

  final String childId;
  final String itemId;
  final Key nameKey;
  final bool showInWardrobe;

  /// Hình bên trái, chữ bên phải (thẻ nhận quà, màn ngang thấp).
  final bool horizontal;

  @override
  ConsumerState<_GiftItemView> createState() => _GiftItemViewState();
}

class _GiftItemViewState extends ConsumerState<_GiftItemView> {
  String? _gender;

  @override
  void initState() {
    super.initState();
    OnboardingService(db: ref.read(databaseProvider))
        .loadProfile(widget.childId)
        .then((p) {
          if (mounted) setState(() => _gender = kidGender(p?.gender ?? 'girl'));
        });
  }

  @override
  Widget build(BuildContext context) {
    final gender = _gender;
    final item = gender == null ? null : shopItemById(gender, widget.itemId);
    final name = giftItemName(widget.itemId, item);
    final image = item != null && gender != null
        ? SizedBox(
            key: const Key('mail-gift-item-image'),
            width: horizontalSize.width,
            height: horizontalSize.height,
            child: ShopItemArt(item: item, gender: gender, outfit: 1),
          )
        : null;
    final texts = <Widget>[
      Text(
        name,
        key: widget.nameKey,
        textAlign: widget.horizontal ? TextAlign.start : TextAlign.center,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
      ),
      if (widget.showInWardrobe)
        const Text(
          'Đã vào Tủ đồ',
          key: Key('mail-gift-in-wardrobe'),
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
    ];
    if (widget.horizontal) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ?image,
          const SizedBox(width: 12),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: texts,
            ),
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [const SizedBox(height: 6), ?image, ...texts],
    );
  }

  Size get horizontalSize =>
      widget.horizontal ? const Size(72, 84) : const Size(96, 112);
}

/// Tên tiếng Việt của món quà theo mã `item_id`.
String giftItemName(String itemId, ShopItem? item) {
  final outfit = kidOutfitNames[itemId];
  if (outfit != null) return outfit;
  if (item != null) return item.name;
  return 'Món đồ mới';
}

/// Mặc món [itemId] cho bé [childId] (cùng logic Tủ đồ: bộ đồ lưu trong hồ
/// sơ nhân vật, phụ kiện lưu trong `settings` qua [KidLookService]).
/// Trả true nếu đã mặc được; false nếu món không mặc được (đồ khác dáng...).
Future<bool> equipGiftItem(
  AppDatabase db,
  String childId,
  String itemId,
) async {
  final profile = await OnboardingService(db: db).loadProfile(childId);
  if (profile == null) return false;
  final gender = kidGender(profile.gender);
  final looks = KidLookService(db: db);
  final outfitIndex = kidAllOutfitIds[gender]!.indexOf(itemId);
  if (outfitIndex >= 0) {
    await looks.setOutfit(childId, profile, outfitIndex + 1);
    return true;
  }
  switch (itemId) {
    case 'head_hat':
      await looks.setHeadAccessory(childId, 'hat');
    case 'head_bow':
      await looks.setHeadAccessory(childId, 'bow');
    case glassesItemId:
      await looks.setGlasses(childId, true);
    case whiteShoesItemId:
      await looks.setWhiteShoes(childId, true);
    case backpackItemId:
      await looks.setBackpack(childId, true);
    default:
      return false;
  }
  return true;
}

/// Thẻ nhận quà: bật to dần, tên món + ảnh thật, xu/kim cương, nút mặc thử.
class _GiftReveal extends ConsumerWidget {
  const _GiftReveal({
    required this.result,
    required this.childId,
    required this.onEquipped,
    required this.onClose,
  });

  final ClaimResult result;
  final String childId;
  final VoidCallback onEquipped;
  final VoidCallback onClose;

  Widget _chip(Key key, String text, IconData icon) => Container(
    key: key,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: _giftAmber, width: 1.5),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20, color: _giftAmber),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final itemId = result.itemId;
    return TweenAnimationBuilder<double>(
      key: const Key('mail-gift-reveal'),
      tween: Tween(begin: 0.6, end: 1),
      duration: const Duration(milliseconds: 600),
      curve: Curves.elasticOut,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        decoration: BoxDecoration(
          color: _giftBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _giftAmber, width: 2),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.celebration_rounded, size: 26, color: _giftAmber),
                SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Bạn nhận được quà!',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            if (itemId != null) ...[
              const SizedBox(height: 6),
              _GiftItemView(
                childId: childId,
                itemId: itemId,
                nameKey: const Key('mail-gift-item'),
                showInWardrobe: true,
                horizontal: true,
              ),
            ],
            if (result.xu > 0 || result.gems > 0) ...[
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (result.xu > 0)
                    _chip(
                      const Key('mail-gift-xu'),
                      '+${result.xu} xu',
                      Icons.monetization_on_rounded,
                    ),
                  if (result.gems > 0)
                    _chip(
                      const Key('mail-gift-gem'),
                      '+${result.gems} kim cương',
                      Icons.diamond_rounded,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            if (itemId != null)
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilledButton(
                    key: const Key('mail-gift-equip'),
                    style: FilledButton.styleFrom(
                      backgroundColor: _giftAmber,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () async {
                      final ok = await equipGiftItem(
                        ref.read(databaseProvider),
                        childId,
                        itemId,
                      );
                      if (ok) {
                        onEquipped();
                      } else {
                        onClose();
                      }
                    },
                    child: const Text('Mặc thử ngay'),
                  ),
                  TextButton(
                    key: const Key('mail-gift-later'),
                    onPressed: onClose,
                    child: const Text('Để sau'),
                  ),
                ],
              )
            else
              FilledButton(
                key: const Key('mail-gift-great'),
                style: FilledButton.styleFrom(
                  backgroundColor: _giftAmber,
                  foregroundColor: Colors.white,
                ),
                onPressed: onClose,
                child: const Text('Tuyệt quá'),
              ),
          ],
        ),
      ),
    );
  }
}
