// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'catalog.dart' show FavoritesPage;
import 'gamification_widgets.dart';
import 'konni_icons.dart';
import 'member_screens.dart';
import 'order_history_ui.dart' show OrderGroup, orderGroup;
import 'order_lookup_page.dart';
import 'purchase_ui.dart';
import 'shop.dart';
import 'zalo_bridge.dart';

const _bgBand = Color(0xfff4f5f7);
const _hairline = Color(0xffe5e7eb);
const _charcoal = Color(0xff111827);
const _subText = Color(0xff6b7280);

class AccountPage extends StatefulWidget {
  const AccountPage({
    super.key,
    required this.shop,
    this.onOpenOrders,
  });

  final Shop shop;
  final void Function([OrderGroup? group])? onOpenOrders;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  Shop get shop => widget.shop;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(shop.refreshMember());
    });
  }

  Future<void> _lookup(BuildContext context) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => OrderLookupPage(shop: shop),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Đăng xuất tài khoản?'),
        content: const Text(
            'Bạn có thể đăng nhập lại bằng số điện thoại. Giỏ hàng hiện tại trên máy vẫn được giữ.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(backgroundColor: brand),
              child: const Text('Đăng xuất')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await shop.logoutMember();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã đăng xuất.')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Map<String, int> _orderCounts() {
    final s = shop.memberOrdersSummary;
    if (s != null) {
      return {
        'pending': s['pending'] is int ? s['pending'] as int : 0,
        'processing': s['processing'] is int ? s['processing'] as int : 0,
        'shipping': s['shipping'] is int ? s['shipping'] as int : 0,
        'completed': s['completed'] is int ? s['completed'] as int : 0,
      };
    }
    int pending = 0, processing = 0, shipping = 0, completed = 0;
    for (final o in shop.recentOrders) {
      switch (orderGroup(o)) {
        case OrderGroup.pending:
          pending++;
        case OrderGroup.processing:
          processing++;
        case OrderGroup.shipping:
          shipping++;
        case OrderGroup.delivered:
          completed++;
        case OrderGroup.all:
        case OrderGroup.cancelled:
        case null:
          break;
      }
    }
    return {
      'pending': pending,
      'processing': processing,
      'shipping': shipping,
      'completed': completed,
    };
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: shop,
      builder: (context, _) {
        final signedIn = shop.isMemberSignedIn;
        final customer = shop.memberCustomer ?? const <String, dynamic>{};
        final loyalty = shop.memberLoyalty ?? const <String, dynamic>{};
        final points = loyalty['pointsBalance'] is int
            ? loyalty['pointsBalance'] as int
            : 0;
        final tierName = str(object(loyalty['tier'])['name']).isEmpty
            ? 'Thành viên'
            : str(object(loyalty['tier'])['name']);
        final counts = _orderCounts();
        final promoCount = shop.catalog?.promotions.length ?? 0;
        final favCount = shop.favorites.length;
        final refObj = object(shop.memberGamification?['referral']);
        final refPts = integer(refObj['referrerPoints']) > 0
            ? integer(refObj['referrerPoints'])
            : 30;
        final refRewardLabel = '+${refPts}K / lượt';
        final supportPhone = shop.catalog?.supportPhone ?? '0906 50 01 04';
        final storeAddress = str(shop.catalog?.cms['address']).isNotEmpty
            ? str(shop.catalog?.cms['address'])
            : (shop.catalog?.storeAddress.isNotEmpty == true
                ? shop.catalog!.storeAddress
                : 'Hệ thống siêu thị Konni Mart');

        return Container(
          color: _bgBand,
          child: RefreshIndicator(
            color: brand,
            onRefresh: () => Future.wait([
              shop.refreshMember(),
              shop.refreshHomeContext(),
            ]),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 28),
                  children: [
                    _profileHeader(
                      context,
                      signedIn: signedIn,
                      fullName: str(customer['fullName']),
                      phone: str(customer['phone']),
                      tierName: tierName,
                      points: points,
                      promoCount: promoCount,
                      favCount: favCount,
                    ),
                    if (signedIn) ...[
                      const SizedBox(height: 8),
                      MemberTierProgressSection(
                        shop: shop,
                        onTapCard: () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                              builder: (_) => LoyaltyPage(shop: shop)),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    DailyCheckinSection(shop: shop),
                    const SizedBox(height: 8),
                    _orderStatusSection(context, counts),
                    const SizedBox(height: 8),
                    _flatSection([
                      _rowTile(
                        key: const Key('account-member-card-tile'),
                        icon: Icons.qr_code_2_rounded,
                        badgeKind: KonniIconKind.qrBarcode,
                        title: 'Thẻ thành viên quét tại cửa hàng',
                        value: signedIn
                            ? (str(customer['memberCode']).isNotEmpty
                                ? str(customer['memberCode'])
                                : 'Mở mã vạch')
                            : 'Đăng nhập',
                        valueColor: brand,
                        onTap: () => showMemberBarcodeSheet(context, shop),
                      ),
                      _rowTile(
                        key: const Key('account-referral-tile'),
                        icon: Icons.card_giftcard_outlined,
                        badgeKind: KonniIconKind.gift,
                        title: 'Giới thiệu bạn bè nhận quà',
                        value: refRewardLabel,
                        valueColor: const Color(0xff16794f),
                        onTap: () {
                          if (!signedIn) {
                            showPhoneAuthSheet(context, shop);
                            return;
                          }
                          Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                                builder: (_) => ReferralPage(shop: shop)),
                          );
                        },
                      ),
                      _rowTile(
                        key: const Key('account-loyalty-tile'),
                        icon: Icons.workspace_premium_outlined,
                        badgeKind: KonniIconKind.loyaltyMedal,
                        title: 'Tích điểm & Hạng thành viên',
                        value: signedIn ? '$tierName · $points điểm' : '+50 điểm',
                        valueColor: brand,
                        onTap: () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                              builder: (_) => LoyaltyPage(shop: shop)),
                        ),
                      ),
                      _rowTile(
                        key: const Key('account-addresses-tile'),
                        icon: Icons.location_on_outlined,
                        badgeKind: KonniIconKind.locationPin,
                        title: 'Sổ địa chỉ giao hàng',
                        value: shop.memberAddressesCount > 0
                            ? '${shop.memberAddressesCount} địa chỉ'
                            : null,
                        onTap: () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                              builder: (_) => AddressBookPage(shop: shop)),
                        ),
                      ),
                      _rowTile(
                        key: const Key('account-promos-tile'),
                        icon: Icons.confirmation_number_outlined,
                        badgeKind: KonniIconKind.ticket,
                        title: 'Ưu đãi & Mã giảm giá',
                        value: promoCount > 0 ? '$promoCount mã' : null,
                        onTap: () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                              builder: (_) => PromotionsPage(shop: shop)),
                        ),
                      ),
                      _rowTile(
                        icon: Icons.favorite_border_rounded,
                        badgeKind: KonniIconKind.heartRed,
                        title: 'Sản phẩm yêu thích',
                        value: favCount > 0 ? '$favCount' : null,
                        onTap: () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                              builder: (_) => FavoritesPage(shop: shop)),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    _flatSection([
                      _rowTile(
                        icon: Icons.search_rounded,
                        title: 'Tra cứu đơn hàng',
                        onTap: () => _lookup(context),
                      ),
                      _rowTile(
                        icon: Icons.description_outlined,
                        title: 'Chính sách cửa hàng',
                        onTap: () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                              builder: (_) => PolicyPage(
                                  future: shop.api.request('/policies'))),
                        ),
                      ),
                      _rowTile(
                        icon: Icons.phone_outlined,
                        title: 'Hotline hỗ trợ',
                        value: supportPhone,
                        onTap: () async {
                          await Clipboard.setData(
                              ClipboardData(text: supportPhone));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text('Đã sao chép $supportPhone')),
                            );
                          }
                        },
                      ),
                      _rowTile(
                        key: const Key('account-zalo-oa-tile'),
                        icon: Icons.notifications_active_outlined,
                        title: 'Quan tâm Zalo OA Konni Mart',
                        value: customer['zaloFollowedOa'] == true
                            ? 'Đã quan tâm'
                            : 'Nhận ưu đãi',
                        valueColor: customer['zaloFollowedOa'] == true
                            ? const Color(0xff16794f)
                            : const Color(0xff0068ff),
                        onTap: () async {
                          final oaId =
                              str(shop.catalog?.zaloMiniApp['oaId']);
                          if (oaId.isNotEmpty && isZaloMiniAppRuntime()) {
                            final res = await followZaloOfficialAccount(oaId);
                            if (res.ok) {
                              await shop.markZaloOaFollowed();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                        'Cảm ơn bạn đã quan tâm Zalo OA Konni Mart!'),
                                  ),
                                );
                              }
                              return;
                            }
                          }
                          final cleanPhone =
                              supportPhone.replaceAll(RegExp(r'\s+'), '');
                          await Clipboard.setData(
                              ClipboardData(text: cleanPhone));
                          if (oaId.isNotEmpty) {
                            openExternalUrl('https://zalo.me/$oaId');
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  oaId.isNotEmpty
                                      ? 'Đang mở Zalo OA Konni Mart (đã sao chép Zalo $cleanPhone)'
                                      : 'Đã sao chép Zalo OA $cleanPhone — tìm Konni Mart trên Zalo',
                                ),
                              ),
                            );
                          }
                        },
                      ),
                    ]),
                    if (signedIn) ...[
                      const SizedBox(height: 8),
                      _flatSection([
                        _rowTile(
                          key: const Key('account-logout-tile'),
                          icon: Icons.logout_rounded,
                          title: 'Đăng xuất',
                          onTap: () => _confirmLogout(context),
                        ),
                      ]),
                    ],
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
                      child: Text(
                        '${shop.catalog?.storeName.isNotEmpty == true ? shop.catalog!.storeName : 'Konni Mart'} · $storeAddress',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 11.5, color: Color(0xff6b7280)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _profileHeader(
    BuildContext context, {
    required bool signedIn,
    required String fullName,
    required String phone,
    required String tierName,
    required int points,
    required int promoCount,
    required int favCount,
  }) {
    final initial = fullName.isNotEmpty
        ? fullName.trim().substring(0, 1).toUpperCase()
        : 'K';
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;

    return Container(
      color: Colors.white,
      child: Column(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  KonniColors.brandHero,
                  KonniColors.brandHeroDark,
                ],
              ),
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
                  child: signedIn
                      ? Row(
                          children: [
                            CircleAvatar(
                              radius: 25,
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.18),
                              child: Text(
                                initial,
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    fullName.isEmpty
                                        ? 'Thành viên Konni Mart'
                                        : fullName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${phone.isNotEmpty ? '$phone · ' : ''}$tierName · $points điểm',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color:
                                          Colors.white.withValues(alpha: 0.86),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              key: const Key('account-edit-profile-btn'),
                              tooltip: 'Chỉnh sửa hồ sơ',
                              onPressed: () =>
                                  showMemberProfileSheet(context, shop),
                              icon: Icon(
                                Icons.edit_outlined,
                                size: 19,
                                color: Colors.white.withValues(alpha: 0.9),
                              ),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.16),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.person_outline_rounded,
                                    size: 22,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Khách mua hàng',
                                        style: TextStyle(
                                          fontSize: 16.5,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Đăng nhập SĐT để tích điểm & lưu địa chỉ',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: Colors.white
                                              .withValues(alpha: 0.85),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                key: const Key('account-login-btn'),
                                onPressed: () =>
                                    showPhoneAuthSheet(context, shop),
                                style: FilledButton.styleFrom(
                                  elevation: 0,
                                  backgroundColor: Colors.white,
                                  foregroundColor: KonniColors.brand,
                                  minimumSize: const Size(0, 46),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 10),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                        KonniRadius.control),
                                  ),
                                ),
                                child: const Text(
                                  'Đăng nhập / Đăng ký SĐT',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
                Container(
                  height: 16,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(KonniRadius.sheetLarge),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!largeText) ...[
            IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: _metricCell(
                      label: 'Điểm tích lũy',
                      value: signedIn ? '$points' : '0',
                      onTap: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                            builder: (_) => LoyaltyPage(shop: shop)),
                      ),
                    ),
                  ),
                  const VerticalDivider(
                      width: 1, indent: 10, endIndent: 10, color: _hairline),
                  Expanded(
                    child: _metricCell(
                      label: 'Ưu đãi',
                      value: '$promoCount',
                      onTap: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                            builder: (_) => PromotionsPage(shop: shop)),
                      ),
                    ),
                  ),
                  const VerticalDivider(
                      width: 1, indent: 10, endIndent: 10, color: _hairline),
                  Expanded(
                    child: _metricCell(
                      label: 'Yêu thích',
                      value: '$favCount',
                      onTap: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                            builder: (_) => FavoritesPage(shop: shop)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _metricCell({
    required String label,
    required String value,
    required VoidCallback onTap,
  }) =>
      InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value,
                style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _charcoal),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, color: _subText),
              ),
            ],
          ),
        ),
      );

  Widget _orderStatusSection(BuildContext context, Map<String, int> counts) {
    final items = [
      (
        KonniIconKind.receipt,
        'Chờ xác nhận',
        counts['pending'] ?? 0,
        OrderGroup.pending,
      ),
      (
        KonniIconKind.packageBox,
        'Chuẩn bị',
        counts['processing'] ?? 0,
        OrderGroup.processing,
      ),
      (
        KonniIconKind.truck,
        'Đang giao',
        counts['shipping'] ?? 0,
        OrderGroup.shipping,
      ),
      (
        KonniIconKind.checkBadge,
        'Hoàn tất',
        counts['completed'] ?? 0,
        OrderGroup.delivered,
      ),
    ];
    return Material(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                const Text(
                  'Đơn hàng của tôi',
                  style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: _charcoal),
                ),
                InkWell(
                  onTap: () => widget.onOpenOrders?.call(OrderGroup.all),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text('Lịch sử đơn',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: _subText)),
                      ),
                      Icon(Icons.chevron_right_rounded,
                          size: 17, color: _subText),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            LayoutBuilder(builder: (context, constraints) {
              final twoRows =
                  MediaQuery.textScalerOf(context).scale(14) > 20 ||
                      constraints.maxWidth < 300;
              Widget tile((KonniIconKind, String, int, OrderGroup) item) => InkWell(
                    onTap: () => widget.onOpenOrders?.call(item.$4),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Badge(
                            isLabelVisible: item.$3 > 0,
                            backgroundColor: brand,
                            label: Text('${item.$3}'),
                            child: Konni3dBadge(
                              kind: item.$1,
                              size: 40,
                              radius: 12,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            item.$2,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 11.5, color: _charcoal),
                          ),
                        ],
                      ),
                    ),
                  );
              if (twoRows) {
                return Column(
                  children: [
                    Row(children: [
                      Expanded(child: tile(items[0])),
                      Expanded(child: tile(items[1])),
                    ]),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(child: tile(items[2])),
                      Expanded(child: tile(items[3])),
                    ]),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final item in items) Expanded(child: tile(item)),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _flatSection(List<Widget> children) => Material(
        color: Colors.white,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                const Divider(
                    height: 1, indent: 50, endIndent: 16, color: _hairline),
              children[i],
            ],
          ],
        ),
      );

  Widget _rowTile({
    Key? key,
    required IconData icon,
    KonniIconKind? badgeKind,
    required String title,
    String? value,
    Color? iconColor,
    Color? titleColor,
    Color? valueColor,
    bool showChevron = true,
    required VoidCallback onTap,
  }) =>
      Builder(
        builder: (context) {
          final showValue = value != null &&
              value.isNotEmpty &&
              MediaQuery.textScalerOf(context).scale(14) <= 21;
          return ListTile(
            key: key,
            onTap: onTap,
            dense: true,
            minLeadingWidth: badgeKind != null ? 34 : 24,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            leading: badgeKind != null
                ? Konni3dBadge(kind: badgeKind, size: 34, radius: 10)
                : Icon(icon, size: 21, color: iconColor ?? _charcoal),
            title: Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: titleColor ?? _charcoal,
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showValue) ...[
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 140),
                    child: Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: valueColor != null
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: valueColor ?? _subText,
                      ),
                    ),
                  ),
                  if (showChevron) const SizedBox(width: 4),
                ],
                if (showChevron)
                  const Icon(Icons.chevron_right_rounded,
                      size: 19, color: Color(0xff9ca3af)),
              ],
            ),
          );
        },
      );
}

IconData _iconForPolicyType(String type) {
  switch (type.trim()) {
    case 'delivery':
      return Icons.local_shipping_outlined;
    case 'weight_substitution':
      return Icons.swap_horiz_rounded;
    case 'return_refund':
      return Icons.assignment_return_outlined;
    case 'privacy':
      return Icons.shield_outlined;
    default:
      return Icons.policy_outlined;
  }
}

String _formatPolicyDate(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return '';
  final dt = DateTime.tryParse(text)?.toLocal();
  if (dt == null) return '';
  final dd = dt.day.toString().padLeft(2, '0');
  final mm = dt.month.toString().padLeft(2, '0');
  return '$dd/$mm/${dt.year}';
}

List<InlineSpan> _buildInlineBoldSpans(String text, TextStyle base) {
  final spans = <InlineSpan>[];
  var cursor = 0;
  final matches = RegExp(r'\*\*(.+?)\*\*').allMatches(text);
  for (final m in matches) {
    if (m.start > cursor) {
      spans.add(TextSpan(text: text.substring(cursor, m.start), style: base));
    }
    spans.add(
      TextSpan(
        text: m.group(1) ?? '',
        style: base.copyWith(fontWeight: FontWeight.w700, color: _charcoal),
      ),
    );
    cursor = m.end;
  }
  if (cursor < text.length) {
    spans.add(TextSpan(text: text.substring(cursor), style: base));
  }
  return spans;
}

class _PolicyMarkdownBody extends StatelessWidget {
  const _PolicyMarkdownBody({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    const bodyStyle = TextStyle(
      fontSize: 13.5,
      height: 1.55,
      color: _subText,
    );
    final lines = text
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty) {
      return const Text('Chưa có nội dung chi tiết.', style: bodyStyle);
    }
    final widgets = <Widget>[];
    for (var idx = 0; idx < lines.length; idx += 1) {
      final line = lines[idx];
      if (line.startsWith('### ') || line.startsWith('## ')) {
        final heading = line.replaceFirst(RegExp(r'^#{2,3}\s+'), '').trim();
        widgets.add(
          Padding(
            padding: EdgeInsets.only(top: idx == 0 ? 0 : 8, bottom: 3),
            child: RichText(
              text: TextSpan(
                children: _buildInlineBoldSpans(
                  heading,
                  const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    height: 1.45,
                    color: _charcoal,
                  ),
                ),
              ),
            ),
          ),
        );
      } else if (RegExp(r'^[-*•]\s+').hasMatch(line)) {
        final bullet = line.replaceFirst(RegExp(r'^[-*•]\s+'), '');
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '•  ',
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.55,
                    fontWeight: FontWeight.w700,
                    color: brand,
                  ),
                ),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      children: _buildInlineBoldSpans(bullet, bodyStyle),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: RichText(
              text: TextSpan(
                children: _buildInlineBoldSpans(line, bodyStyle),
              ),
            ),
          ),
        );
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }
}

class PolicyPage extends StatelessWidget {
  const PolicyPage({super.key, required this.future});
  final Future<dynamic> future;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          title: const Text('Chính sách cửa hàng',
              style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, color: _hairline),
          ),
        ),
        body: FutureBuilder(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                  child: CircularProgressIndicator(color: brand));
            }
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(snapshot.error.toString(),
                      textAlign: TextAlign.center),
                ),
              );
            }
            final policies = rows(object(snapshot.data)['policies']);
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xfff4f5f7),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: sakuraBorder),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(
                          color: Color(0xfffef3f2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.verified_user_outlined,
                          size: 20,
                          color: brand,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Cam kết chính hãng Nhật Bản',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: _charcoal,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Konni Mart · Hệ thống Siêu thị Nhật Bản',
                              style: TextStyle(fontSize: 12, color: _subText),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (policies.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xffe5e7eb)),
                    ),
                    child: const Text(
                      'Cửa hàng chưa công bố chính sách.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _subText),
                    ),
                  )
                else
                  for (var i = 0; i < policies.length; i += 1)
                    Builder(
                      builder: (context) {
                        final policy = policies[i];
                        final policyType = str(
                            policy['policy_type'] ?? policy['policyType']);
                        final rawVer =
                            policy['version_number'] ?? policy['versionNumber'];
                        final version = rawVer is num
                            ? rawVer.toInt()
                            : int.tryParse(str(rawVer)) ?? 0;
                        final dateStr = _formatPolicyDate(str(
                            policy['effective_from'] ??
                                policy['effectiveFrom']));
                        final subtitleText = version > 0
                            ? 'Phiên bản v$version${dateStr.isNotEmpty ? ' · Hiệu lực $dateStr' : ''}'
                            : 'Chính sách tiêu chuẩn Konni Mart';
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xffe5e7eb)),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: ExpansionTile(
                            initiallyExpanded: i == 0,
                            shape: const Border(),
                            collapsedShape: const Border(),
                            tilePadding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 4),
                            leading: Container(
                              width: 34,
                              height: 34,
                              decoration: const BoxDecoration(
                                color: Color(0xfffef3f2),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _iconForPolicyType(policyType),
                                size: 18,
                                color: brand,
                              ),
                            ),
                            title: Text(
                              str(policy['title']),
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: _charcoal,
                              ),
                            ),
                            subtitle: Text(
                              subtitleText,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: _subText,
                              ),
                            ),
                            children: [
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 4, 16, 16),
                                child: _PolicyMarkdownBody(
                                  text: str(policy['contentMarkdown'] ??
                                      policy['content_markdown']),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
              ],
            );
          },
        ),
      );
}
