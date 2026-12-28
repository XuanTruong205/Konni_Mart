// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'catalog.dart' show FavoritesPage;
import 'chat_page.dart' show openShopChat;
import 'gamification_widgets.dart';
import 'konni_icons.dart';
import 'member_screens.dart';
import 'motion_ui.dart' show KonniSpringTap, KonniStaggerIn;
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
                  padding: const EdgeInsets.only(bottom: 98),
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
                              future: shop.api.request('/policies'),
                              shop: shop,
                              onRetry: () => shop.api.request('/policies'),
                            ),
                          ),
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
  switch (type.trim().toLowerCase()) {
    case 'delivery':
      return Icons.local_shipping_outlined;
    case 'weight_substitution':
      return Icons.swap_horiz_rounded;
    case 'return_refund':
      return Icons.assignment_return_outlined;
    case 'privacy':
      return Icons.shield_outlined;
    case 'inspection':
    case 'check_goods':
    case 'checking':
      return Icons.fact_check_outlined;
    case 'warranty':
      return Icons.verified_outlined;
    case 'payment':
      return Icons.payments_outlined;
    default:
      return Icons.policy_outlined;
  }
}

String _labelForPolicyType(String type, String title) {
  switch (type.trim().toLowerCase()) {
    case 'delivery':
      return 'Giao hàng';
    case 'weight_substitution':
      return 'Hết hàng';
    case 'return_refund':
      return 'Đổi trả';
    case 'privacy':
      return 'Bảo mật';
    case 'inspection':
    case 'check_goods':
    case 'checking':
      return 'Kiểm hàng';
    case 'warranty':
      return 'Bảo hành';
    case 'payment':
      return 'Thanh toán';
    default:
      final cleaned = title
          .trim()
          .replaceFirst(
            RegExp(r'^chính sách\s+', caseSensitive: false),
            '',
          )
          .trim();
      if (cleaned.isEmpty) return 'Khác';
      final short = cleaned.split(RegExp(r'\s*[&–\-|]\s*')).first.trim();
      return short.length > 18 ? '${short.substring(0, 17).trim()}…' : short;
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

String _friendlyPolicyError(Object error) {
  if (error is ApiError && error.message.trim().isNotEmpty) {
    return error.message.trim();
  }
  final raw = error.toString().trim();
  if (raw.isEmpty ||
      raw.startsWith('Instance of ') ||
      raw.contains('SocketException') ||
      raw.contains('ClientException')) {
    return 'Không kết nối được với cửa hàng. Vui lòng kiểm tra mạng và thử lại.';
  }
  return raw;
}

class _PolicyEntry {
  const _PolicyEntry({
    required this.key,
    required this.groupKey,
    required this.typeLabel,
    required this.icon,
    required this.title,
    required this.contentMarkdown,
    required this.version,
    required this.effectiveDateRaw,
    required this.effectiveDateLabel,
    required this.isDefault,
  });

  final String key;
  final String groupKey;
  final String typeLabel;
  final IconData icon;
  final String title;
  final String contentMarkdown;
  final int version;
  final String effectiveDateRaw;
  final String effectiveDateLabel;
  final bool isDefault;

  factory _PolicyEntry.fromJson(Json json, int index) {
    final rawType = str(json['policy_type'] ?? json['policyType']).trim();
    final groupKey = rawType.isEmpty ? 'other' : rawType.toLowerCase();
    final title = str(json['title']).trim().isEmpty
        ? 'Chính sách cửa hàng'
        : str(json['title']).trim();
    final rawVer = json['version_number'] ?? json['versionNumber'];
    final version =
        rawVer is num ? rawVer.toInt() : int.tryParse(str(rawVer)) ?? 0;
    final dateRaw = str(json['effective_from'] ?? json['effectiveFrom']).trim();
    final isDefault = (json['is_default'] ?? json['isDefault']) == true;
    return _PolicyEntry(
      key: '$groupKey#$index',
      groupKey: groupKey,
      typeLabel: rawType.isEmpty ? 'Khác' : _labelForPolicyType(rawType, title),
      icon: _iconForPolicyType(rawType),
      title: title,
      contentMarkdown: str(json['contentMarkdown'] ?? json['content_markdown']),
      version: version,
      effectiveDateRaw: dateRaw,
      effectiveDateLabel: _formatPolicyDate(dateRaw),
      isDefault: isDefault,
    );
  }
}

class _PolicyCategory {
  const _PolicyCategory({
    required this.key,
    required this.label,
    required this.count,
  });

  final String key;
  final String label;
  final int count;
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
        style: base.copyWith(
          fontWeight: FontWeight.w700,
          color: KonniColors.ink,
        ),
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
      fontSize: 14,
      height: 1.6,
      color: KonniColors.inkSecondary,
    );
    const headingStyle = TextStyle(
      fontSize: 14.5,
      fontWeight: FontWeight.w700,
      height: 1.4,
      letterSpacing: -0.1,
      color: KonniColors.ink,
    );
    final lines = text
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty) {
      return const Text(
        'Chưa có nội dung chi tiết cho chính sách này.',
        style: TextStyle(
          fontSize: 14,
          height: 1.55,
          color: KonniColors.inkMuted,
        ),
      );
    }
    final bulletTop = ((MediaQuery.textScalerOf(context).scale(14.0) * 1.6) - 5) / 2;
    final widgets = <Widget>[];
    for (var idx = 0; idx < lines.length; idx += 1) {
      final line = lines[idx];
      if (RegExp(r'^#{1,6}\s+').hasMatch(line)) {
        final heading = line.replaceFirst(RegExp(r'^#{1,6}\s+'), '').trim();
        widgets.add(
          Padding(
            padding: EdgeInsets.only(top: idx == 0 ? 0 : 14, bottom: 6),
            child: Text.rich(
              TextSpan(children: _buildInlineBoldSpans(heading, headingStyle)),
            ),
          ),
        );
      } else if (RegExp(r'^[-*•]\s+').hasMatch(line)) {
        final bullet = line.replaceFirst(RegExp(r'^[-*•]\s+'), '').trim();
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.only(top: bulletTop, right: 10),
                  child: const SizedBox(
                    width: 5,
                    height: 5,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: KonniColors.brand,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: _buildInlineBoldSpans(bullet, bodyStyle),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      } else if (RegExp(r'^\d+\.\s+').hasMatch(line)) {
        final match = RegExp(r'^(\d+\.)\s+(.*)$').firstMatch(line);
        final marker = match?.group(1) ?? '';
        final content = (match?.group(2) ?? line).trim();
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    marker,
                    style: bodyStyle.copyWith(
                      fontWeight: FontWeight.w700,
                      color: KonniColors.brand,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: _buildInlineBoldSpans(content, bodyStyle),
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
            padding: const EdgeInsets.only(bottom: 8),
            child: Text.rich(
              TextSpan(children: _buildInlineBoldSpans(line, bodyStyle)),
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

class PolicyPage extends StatefulWidget {
  const PolicyPage({
    super.key,
    required this.future,
    this.shop,
    this.onRetry,
  });

  final Future<dynamic> future;
  final Shop? shop;
  final Future<dynamic> Function()? onRetry;

  @override
  State<PolicyPage> createState() => _PolicyPageState();
}

class _PolicyPageState extends State<PolicyPage> {
  static const _fallbackHotline = '0906 50 01 04';

  bool _loading = true;
  String? _error;
  List<_PolicyEntry> _entries = const [];
  String _selectedType = 'all';
  final Set<String> _expandedKeys = <String>{};
  bool _didInitExpansion = false;
  int _requestSeq = 0;

  bool get _canRetry => widget.onRetry != null || widget.shop != null;

  @override
  void initState() {
    super.initState();
    _consumeFuture(widget.future, silent: false, syncState: false);
  }

  @override
  void didUpdateWidget(covariant PolicyPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.future != oldWidget.future) {
      _consumeFuture(widget.future, silent: false);
    }
  }

  Future<void> _consumeFuture(
    Future<dynamic> future, {
    required bool silent,
    bool syncState = true,
  }) async {
    final seq = ++_requestSeq;
    if (!silent) {
      if (syncState) {
        setState(() {
          _loading = true;
          _error = null;
        });
      } else {
        _loading = true;
        _error = null;
      }
    }
    try {
      final data = await future;
      if (!mounted || seq != _requestSeq) return;
      final parsed = rows(object(data)['policies']);
      final nextEntries = [
        for (var i = 0; i < parsed.length; i += 1)
          _PolicyEntry.fromJson(parsed[i], i),
      ];
      setState(() {
        _entries = nextEntries;
        _loading = false;
        _error = null;
        if (nextEntries.isNotEmpty) {
          final validKeys = nextEntries.map((e) => e.key).toSet();
          _expandedKeys.removeWhere((k) => !validKeys.contains(k));
          if (!_didInitExpansion) {
            _expandedKeys.add(nextEntries.first.key);
            _didInitExpansion = true;
          }
          if (_selectedType != 'all' &&
              !nextEntries.any((e) => e.groupKey == _selectedType)) {
            _selectedType = 'all';
          }
        } else {
          _expandedKeys.clear();
          _selectedType = 'all';
        }
      });
    } catch (error) {
      if (!mounted || seq != _requestSeq) return;
      final message = _friendlyPolicyError(error);
      if (silent && _entries.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      } else {
        setState(() {
          _loading = false;
          _error = message;
        });
      }
    }
  }

  Future<void> _reload({required bool silent}) {
    final loader = widget.onRetry;
    if (loader != null) {
      return _consumeFuture(Future<dynamic>.sync(loader), silent: silent);
    }
    final shop = widget.shop;
    if (shop != null) {
      return _consumeFuture(
        Future<dynamic>.sync(() => shop.api.request('/policies')),
        silent: silent,
      );
    }
    return Future<void>.value();
  }

  List<_PolicyCategory> _buildCategories() {
    final byKey = <String, _PolicyCategory>{};
    for (final entry in _entries) {
      final existing = byKey[entry.groupKey];
      if (existing == null) {
        byKey[entry.groupKey] = _PolicyCategory(
          key: entry.groupKey,
          label: entry.typeLabel,
          count: 1,
        );
      } else {
        byKey[entry.groupKey] = _PolicyCategory(
          key: existing.key,
          label: existing.label,
          count: existing.count + 1,
        );
      }
    }
    return byKey.values.toList(growable: false);
  }

  String _latestUpdatedLabel() {
    DateTime? latest;
    for (final entry in _entries) {
      final dt = DateTime.tryParse(entry.effectiveDateRaw)?.toLocal();
      if (dt != null && (latest == null || dt.isAfter(latest))) {
        latest = dt;
      }
    }
    if (latest == null) return '';
    final dd = latest.day.toString().padLeft(2, '0');
    final mm = latest.month.toString().padLeft(2, '0');
    return '$dd/$mm/${latest.year}';
  }

  String _resolveSupportPhone() {
    final raw = widget.shop?.catalog?.supportPhone.trim() ?? '';
    return raw.isNotEmpty ? raw : _fallbackHotline;
  }

  String _resolveStoreAddress() {
    final catalog = widget.shop?.catalog;
    if (catalog == null) return '';
    final cmsAddr = str(catalog.cms['address']).trim();
    if (cmsAddr.isNotEmpty) return cmsAddr;
    return catalog.storeAddress.trim();
  }

  String _resolveStoreName() {
    final name = widget.shop?.catalog?.storeName.trim() ?? '';
    return name.isNotEmpty ? name : 'Konni Mart';
  }

  String _resolveOaId() =>
      str(widget.shop?.catalog?.zaloMiniApp['oaId']).trim();

  Future<void> _copyHotline() async {
    final phone = _resolveSupportPhone();
    await Clipboard.setData(ClipboardData(text: phone));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Đã sao chép Hotline $phone')),
    );
  }

  Future<void> _openZaloSupport() async {
    final oaId = _resolveOaId();
    final cleanPhone = _resolveSupportPhone().replaceAll(RegExp(r'\s+'), '');
    if (oaId.isNotEmpty && isZaloMiniAppRuntime()) {
      final res = await followZaloOfficialAccount(oaId);
      if (res.ok) {
        final shop = widget.shop;
        if (shop != null) await shop.markZaloOaFollowed();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Đã kết nối Zalo OA Konni Mart.'),
            ),
          );
        }
        return;
      }
    }
    await Clipboard.setData(ClipboardData(text: cleanPhone));
    final opened =
        oaId.isNotEmpty && openExternalUrl('https://zalo.me/$oaId');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          opened
              ? 'Đang mở Zalo OA Konni Mart (đã sao chép Zalo $cleanPhone)'
              : 'Đã sao chép Zalo $cleanPhone — tìm Konni Mart trên Zalo',
        ),
      ),
    );
  }

  void _selectCategory(String key) {
    if (_selectedType == key) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectedType = key;
      if (key != 'all') {
        for (final entry in _entries) {
          if (entry.groupKey == key) {
            _expandedKeys.add(entry.key);
          }
        }
      }
    });
  }

  void _toggleEntry(String key) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_expandedKeys.contains(key)) {
        _expandedKeys.remove(key);
      } else {
        _expandedKeys.add(key);
      }
    });
  }

  Widget _buildFilterPill({
    required String keyId,
    required String label,
    required bool selected,
    required VoidCallback onTap,
    int? count,
  }) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      excludeSemantics: true,
      label: count != null ? '$label, $count chính sách' : label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('policy-filter-$keyId'),
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: AnimatedContainer(
            duration: reduceMotion ? Duration.zero : KonniMotion.fast,
            curve: KonniMotion.curve,
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? KonniColors.brand : KonniColors.surfaceMuted,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : KonniColors.ink,
                    height: 1.2,
                  ),
                ),
                if (count != null) ...[
                  const SizedBox(width: 6),
                  Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? Colors.white.withValues(alpha: 0.9)
                          : KonniColors.inkMuted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      height: 1.2,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEditorialLead() {
    final storeName = _resolveStoreName();
    final updated = _latestUpdatedLabel();
    final subtitleParts = <String>[
      '${_entries.length} chính sách đang áp dụng',
      if (updated.isNotEmpty) 'Cập nhật $updated',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: KonniColors.brandSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.verified_user_outlined,
              size: 20,
              color: KonniColors.brand,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cam kết minh bạch tại $storeName',
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    height: 1.3,
                    color: KonniColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitleParts.join(' · '),
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: KonniColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPolicySection(
    _PolicyEntry entry, {
    required bool expanded,
    required bool showDivider,
  }) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion ? Duration.zero : KonniMotion.normal;
    final hasVersion = entry.version > 0;
    final metaChips = <String>[
      if (hasVersion) 'Phiên bản v${entry.version}' else 'Tiêu chuẩn cửa hàng',
      if (entry.effectiveDateLabel.isNotEmpty)
        'Hiệu lực ${entry.effectiveDateLabel}',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          container: true,
          button: true,
          expanded: expanded,
          excludeSemantics: true,
          label: [entry.title, ...metaChips].join(', '),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: Key('policy-section-toggle-${entry.key}'),
              borderRadius: BorderRadius.circular(12),
              onTap: () => _toggleEntry(entry.key),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        margin: const EdgeInsets.only(top: 1),
                        decoration: BoxDecoration(
                          color: expanded
                              ? KonniColors.brandSoft
                              : KonniColors.surfaceStage,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          entry.icon,
                          size: 19,
                          color: expanded
                              ? KonniColors.brand
                              : KonniColors.inkSecondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.title,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.15,
                                height: 1.35,
                                color: KonniColors.ink,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                for (final label in metaChips)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: KonniColors.surfaceStage,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      label,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        height: 1.3,
                                        color: KonniColors.inkMuted,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: AnimatedRotation(
                          turns: expanded ? 0.5 : 0.0,
                          duration: duration,
                          curve: KonniMotion.curve,
                          child: const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 22,
                            color: KonniColors.inkMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (reduceMotion)
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 20),
              child: _PolicyMarkdownBody(text: entry.contentMarkdown),
            )
          else
            const SizedBox.shrink()
        else
          AnimatedSize(
            duration: duration,
            curve: KonniMotion.curve,
            alignment: Alignment.topCenter,
            child: expanded
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 20),
                    child: _PolicyMarkdownBody(text: entry.contentMarkdown),
                  )
                : const SizedBox(width: double.infinity, height: 0),
          ),
        if (showDivider)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Divider(height: 1, thickness: 1, color: KonniColors.border),
          ),
      ],
    );
  }

  Widget _buildSupportCard() {
    final phone = _resolveSupportPhone();
    final address = _resolveStoreAddress();
    final oaId = _resolveOaId();
    final shop = widget.shop;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 36),
      child: Container(
        key: const Key('policy-support-card'),
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: KonniColors.surfaceStage,
          borderRadius: BorderRadius.circular(KonniRadius.card),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Cần hỗ trợ thêm về chính sách?',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.15,
                color: KonniColors.ink,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              address.isNotEmpty
                  ? 'Liên hệ trực tiếp để được tư vấn đơn hàng, đổi trả và kiểm tra hạn sử dụng tại $address.'
                  : 'Liên hệ trực tiếp để được tư vấn đơn hàng, đổi trả và kiểm tra hạn sử dụng sản phẩm.',
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.5,
                color: KonniColors.inkMuted,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                if (shop != null)
                  KonniSpringTap(
                    child: FilledButton.icon(
                      key: const Key('policy-support-chat'),
                      onPressed: () => openShopChat(context, shop),
                      style: FilledButton.styleFrom(
                        backgroundColor: KonniColors.brand,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(148, 46),
                        visualDensity: VisualDensity.standard,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 11,
                        ),
                        shape: const StadiumBorder(),
                        textStyle: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      icon: const Icon(Icons.chat_bubble_outline_rounded,
                          size: 18),
                      label: const Text('Nhắn tin hỗ trợ'),
                    ),
                  ),
                KonniSpringTap(
                  child: OutlinedButton.icon(
                    key: const Key('policy-support-hotline'),
                    onPressed: _copyHotline,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: KonniColors.ink,
                      backgroundColor: KonniColors.canvas,
                      side: const BorderSide(color: KonniColors.borderStrong),
                      minimumSize: const Size(148, 46),
                      visualDensity: VisualDensity.standard,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 11,
                      ),
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    icon: const Icon(Icons.phone_outlined, size: 18),
                    label: Text('Hotline $phone'),
                  ),
                ),
                if (oaId.isNotEmpty)
                  KonniSpringTap(
                    child: OutlinedButton.icon(
                      key: const Key('policy-support-zalo'),
                      onPressed: _openZaloSupport,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xff0068ff),
                        backgroundColor: KonniColors.canvas,
                        side: const BorderSide(color: Color(0xffbfdbfe)),
                        minimumSize: const Size(116, 46),
                        visualDensity: VisualDensity.standard,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 11,
                        ),
                        shape: const StadiumBorder(),
                        textStyle: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      icon: const Icon(Icons.support_agent_rounded, size: 18),
                      label: const Text('Zalo OA'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadError() => KonniStaggerIn(
        index: 0,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 44, 24, 16),
          child: Column(
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: const BoxDecoration(
                  color: KonniColors.surfaceStage,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.wifi_off_rounded,
                  size: 32,
                  color: KonniColors.inkMuted,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Chưa tải được chính sách',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.25,
                  color: KonniColors.ink,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(
                  _error ?? 'Vui lòng kiểm tra kết nối mạng và thử tải lại.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: KonniColors.inkMuted,
                    height: 1.5,
                  ),
                ),
              ),
              if (_canRetry) ...[
                const SizedBox(height: 22),
                KonniSpringTap(
                  child: FilledButton.icon(
                    key: const Key('policy-retry-load'),
                    onPressed: () => _reload(silent: false),
                    style: FilledButton.styleFrom(
                      backgroundColor: KonniColors.brand,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(168, 48),
                      visualDensity: VisualDensity.standard,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 19),
                    label: const Text('Thử lại'),
                  ),
                ),
              ],
            ],
          ),
        ),
      );

  Widget _buildEmptyState() => KonniStaggerIn(
        index: 0,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 44, 24, 16),
          child: Column(
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: const BoxDecoration(
                  color: KonniColors.surfaceStage,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.description_outlined,
                  size: 32,
                  color: KonniColors.inkMuted,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Chưa có chính sách công bố',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.25,
                  color: KonniColors.ink,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 310),
                child: const Text(
                  'Cửa hàng đang cập nhật nội dung chính sách. Bạn có thể liên hệ trực tiếp bên dưới để được giải đáp ngay.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: KonniColors.inkMuted,
                    height: 1.5,
                  ),
                ),
              ),
              if (_canRetry) ...[
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  key: const Key('policy-empty-refresh'),
                  onPressed: () => _reload(silent: false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: KonniColors.ink,
                    side: const BorderSide(color: KonniColors.borderStrong),
                    minimumSize: const Size(148, 46),
                    visualDensity: VisualDensity.standard,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 11,
                    ),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Tải lại'),
                ),
              ],
            ],
          ),
        ),
      );

  Widget _buildBody(BuildContext context) {
    final categories = _buildCategories();
    final visibleEntries = _selectedType == 'all'
        ? _entries
        : _entries.where((e) => e.groupKey == _selectedType).toList();

    final bodyContent = _loading
        ? const _PolicySkeleton()
        : Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                children: [
                  if (_error != null)
                    _buildLoadError()
                  else if (_entries.isEmpty)
                    _buildEmptyState()
                  else ...[
                    KonniStaggerIn(
                      index: 0,
                      child: _buildEditorialLead(),
                    ),
                    if (categories.length > 1)
                      KonniStaggerIn(
                        index: 1,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Row(
                            children: [
                              _buildFilterPill(
                                keyId: 'all',
                                label: 'Tất cả',
                                count: _entries.length,
                                selected: _selectedType == 'all',
                                onTap: () => _selectCategory('all'),
                              ),
                              for (final cat in categories) ...[
                                const SizedBox(width: 8),
                                _buildFilterPill(
                                  keyId: cat.key,
                                  label: cat.label,
                                  count: cat.count > 1 ? cat.count : null,
                                  selected: _selectedType == cat.key,
                                  onTap: () => _selectCategory(cat.key),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: Divider(
                        height: 1,
                        thickness: 1,
                        color: KonniColors.border,
                      ),
                    ),
                    for (var i = 0; i < visibleEntries.length; i += 1)
                      KonniStaggerIn(
                        key: ValueKey('policy-item-${visibleEntries[i].key}'),
                        index: i + 2,
                        child: _buildPolicySection(
                          visibleEntries[i],
                          expanded:
                              _expandedKeys.contains(visibleEntries[i].key),
                          showDivider: i < visibleEntries.length - 1,
                        ),
                      ),
                  ],
                  KonniStaggerIn(
                    index: _entries.isEmpty ? 1 : visibleEntries.length + 2,
                    child: _buildSupportCard(),
                  ),
                ],
              ),
            ),
          );

    return _canRetry
        ? RefreshIndicator(
            color: KonniColors.brand,
            onRefresh: () => _reload(silent: _entries.isNotEmpty),
            child: bodyContent,
          )
        : bodyContent;
  }

  @override
  Widget build(BuildContext context) {
    final shop = widget.shop;
    return Scaffold(
      backgroundColor: KonniColors.canvas,
      appBar: AppBar(
        backgroundColor: KonniColors.canvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: ModalRoute.of(context)?.canPop == true ? 4 : 16,
        title: const Text(
          'Chính sách cửa hàng',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.25,
            color: KonniColors.ink,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: shop != null
            ? ListenableBuilder(
                listenable: shop,
                builder: (context, _) => _buildBody(context),
              )
            : _buildBody(context),
      ),
    );
  }
}

class _PolicySkeleton extends StatelessWidget {
  const _PolicySkeleton();

  @override
  Widget build(BuildContext context) {
    Widget bar(double width, double height, {double radius = 6}) => Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: KonniColors.surfaceMuted,
            borderRadius: BorderRadius.circular(radius),
          ),
        );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bar(40, 40, radius: 999),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      bar(210, 18),
                      const SizedBox(height: 8),
                      bar(150, 13),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                bar(86, 44, radius: 999),
                const SizedBox(width: 8),
                bar(88, 44, radius: 999),
                const SizedBox(width: 8),
                bar(76, 44, radius: 999),
              ],
            ),
            const SizedBox(height: 18),
            const Divider(height: 1, thickness: 1, color: KonniColors.border),
            for (var i = 0; i < 3; i += 1) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    bar(38, 38, radius: 999),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          bar(i == 0 ? 220 : 190, 16),
                          const SizedBox(height: 8),
                          bar(130, 20, radius: 999),
                          if (i == 0) ...[
                            const SizedBox(height: 18),
                            bar(double.infinity, 13),
                            const SizedBox(height: 8),
                            bar(double.infinity, 13),
                            const SizedBox(height: 8),
                            bar(200, 13),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (i < 2)
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: KonniColors.border,
                ),
            ],
          ],
        ),
      ),
    );
  }
}
