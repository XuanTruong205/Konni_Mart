// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'about_shop_page.dart';
import 'api.dart';
import 'catalog.dart' show FavoritesPage;
import 'chat_page.dart' show openShopChat;
import 'gamification_widgets.dart';
import 'konni_icons.dart';
import 'member_screens.dart';
import 'motion_ui.dart'
    show KonniShimmer, KonniSkeletonBox, KonniSpringTap, KonniStaggerIn;
import 'order_history_ui.dart' show OrderGroup, orderGroup;
import 'order_lookup_page.dart';
import 'purchase_ui.dart';
import 'shop.dart';
import 'zalo_bridge.dart';

String _formatAccountPhone(String raw) {
  var digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.length == 11 && digits.startsWith('84')) {
    digits = '0${digits.substring(2)}';
  }
  if (digits.length == 10 && digits.startsWith('0')) {
    return '${digits.substring(0, 4)} ${digits.substring(4, 7)} ${digits.substring(7)}';
  }
  return raw.trim();
}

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
        backgroundColor: KonniColors.canvas,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KonniRadius.card + 4),
        ),
        title: const Text(
          'Đăng xuất tài khoản?',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: KonniColors.ink,
          ),
        ),
        content: const Text(
          'Bạn có thể đăng nhập lại bằng số điện thoại. Giỏ hàng hiện tại trên máy vẫn được giữ.',
          style: TextStyle(
            fontSize: 14,
            height: 1.45,
            color: KonniColors.inkSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            style: TextButton.styleFrom(
              foregroundColor: KonniColors.inkSecondary,
              minimumSize: const Size(72, 44),
              visualDensity: VisualDensity.standard,
              shape: const StadiumBorder(),
            ),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: KonniColors.brand,
              foregroundColor: Colors.white,
              minimumSize: const Size(96, 44),
              visualDensity: VisualDensity.standard,
              shape: const StadiumBorder(),
            ),
            child: const Text('Đăng xuất'),
          ),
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
        'pending': integer(s['pending']),
        'processing': integer(s['processing']),
        'shipping': integer(s['shipping']),
        'completed': integer(s['completed']),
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
        final points = integer(loyalty['pointsBalance']);
        final tierName = str(object(loyalty['tier'])['name']).isEmpty
            ? 'Thành viên'
            : str(object(loyalty['tier'])['name']);
        final memberName = str(customer['fullName']).trim().isNotEmpty
            ? str(customer['fullName']).trim()
            : str(customer['name']).trim();
        final memberCardCode =
            str(object(shop.memberGamification?['memberCard'])['memberCode'])
                .trim();
        final memberCode = memberCardCode.isNotEmpty
            ? memberCardCode
            : str(customer['memberCode']).trim();
        final counts = _orderCounts();
        final promoCount = shop.catalog?.promotions.length ?? 0;
        final favCount = shop.favorites.length;
        final refObj = object(shop.memberGamification?['referral']);
        final refPts = integer(refObj['referrerPoints']) > 0
            ? integer(refObj['referrerPoints'])
            : 30;
        final refRewardLabel = '+${refPts}K / lượt';
        final supportPhone = shop.catalog?.supportPhone ?? '0906 50 01 04';
        final storeName = shop.catalog?.storeName.isNotEmpty == true
            ? shop.catalog!.storeName
            : 'Konni Mart';
        final storeAddress = str(shop.catalog?.cms['address']).isNotEmpty
            ? str(shop.catalog?.cms['address'])
            : (shop.catalog?.storeAddress.isNotEmpty == true
                ? shop.catalog!.storeAddress
                : 'Hệ thống siêu thị Konni Mart');
        final hasTierProgress = signedIn && loyalty['enabled'] == true;
        final gamificationSettings =
            object(shop.memberGamification?['settings']);
        final hasCheckin = gamificationSettings['checkinEnabled'] != false;
        final bottomInset = MediaQuery.paddingOf(context).bottom;

        return ColoredBox(
          color: KonniColors.canvas,
          child: RefreshIndicator(
            color: KonniColors.brand,
            backgroundColor: KonniColors.canvas,
            onRefresh: () => Future.wait([
              shop.refreshMember(),
              shop.refreshHomeContext(),
            ]),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  cacheExtent: 450,
                  padding: EdgeInsets.only(top: 10, bottom: bottomInset + 24),
                  children: [
                    KonniStaggerIn(
                      key: const ValueKey('account-hero-section'),
                      index: 0,
                      offsetY: 12,
                      child: _profileHeader(
                        context,
                        signedIn: signedIn,
                        fullName: memberName,
                        phone: str(customer['phone']),
                        tierName: tierName,
                        points: points,
                      ),
                    ),
                    if (!signedIn) ...[
                      const SizedBox(
                        key: ValueKey('account-metrics-gap'),
                        height: 10,
                      ),
                      KonniStaggerIn(
                        key: const ValueKey('account-metrics-section'),
                        index: 1,
                        offsetY: 12,
                        child: _metricsStrip(
                          context,
                          signedIn: signedIn,
                          points: points,
                          promoCount: promoCount,
                          favCount: favCount,
                        ),
                      ),
                    ],
                    if (hasTierProgress) ...[
                      const SizedBox(
                        key: ValueKey('account-tier-gap'),
                        height: 10,
                      ),
                      KonniStaggerIn(
                        key: const ValueKey('account-tier-section'),
                        index: 2,
                        offsetY: 12,
                        child: MemberTierProgressSection(
                          shop: shop,
                          onTapCard: () => Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => LoyaltyPage(shop: shop),
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (hasCheckin) ...[
                      const SizedBox(
                        key: ValueKey('account-checkin-gap'),
                        height: 10,
                      ),
                      KonniStaggerIn(
                        key: const ValueKey('account-checkin-section'),
                        index: 3,
                        offsetY: 12,
                        child: DailyCheckinSection(shop: shop),
                      ),
                    ],
                    const SizedBox(
                      key: ValueKey('account-orders-gap'),
                      height: 10,
                    ),
                    KonniStaggerIn(
                      key: const ValueKey('account-orders-section'),
                      index: 4,
                      offsetY: 12,
                      child: _orderStatusSection(context, counts),
                    ),
                    const SizedBox(
                      key: ValueKey('account-utilities-gap'),
                      height: 14,
                    ),
                    KonniStaggerIn(
                      key: const ValueKey('account-utilities-section'),
                      index: 5,
                      offsetY: 12,
                      child: _groupedSection(
                        title: 'Tiện ích thành viên',
                        children: [
                          _rowTile(
                            key: const Key('account-member-card-tile'),
                            icon: Icons.qr_code_2_rounded,
                            badgeKind: KonniIconKind.qrBarcode,
                            title: 'Thẻ thành viên quét tại cửa hàng',
                            value: signedIn
                                ? (memberCode.isNotEmpty
                                    ? memberCode
                                    : 'Mở mã vạch')
                                : 'Đăng nhập',
                            valueColor: KonniColors.brand,
                            onTap: () => showMemberBarcodeSheet(context, shop),
                          ),
                          _rowTile(
                            key: const Key('account-referral-tile'),
                            icon: Icons.card_giftcard_outlined,
                            badgeKind: KonniIconKind.gift,
                            title: 'Giới thiệu bạn bè nhận quà',
                            value: refRewardLabel,
                            valueColor: KonniColors.success,
                            onTap: () {
                              if (!signedIn) {
                                showPhoneAuthSheet(context, shop);
                                return;
                              }
                              Navigator.push<void>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ReferralPage(shop: shop),
                                ),
                              );
                            },
                          ),
                          _rowTile(
                            key: const Key('account-loyalty-tile'),
                            icon: Icons.workspace_premium_outlined,
                            badgeKind: KonniIconKind.loyaltyMedal,
                            title: 'Tích điểm & Hạng thành viên',
                            value: signedIn
                                ? '$tierName · $points điểm'
                                : '+50 điểm',
                            valueColor: KonniColors.brand,
                            onTap: () => Navigator.push<void>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => LoyaltyPage(shop: shop),
                              ),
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
                                builder: (_) => AddressBookPage(shop: shop),
                              ),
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
                                builder: (_) => PromotionsPage(shop: shop),
                              ),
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
                                builder: (_) => FavoritesPage(shop: shop),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(
                      key: ValueKey('account-support-gap'),
                      height: 18,
                    ),
                    KonniStaggerIn(
                      key: const ValueKey('account-support-section'),
                      index: 6,
                      offsetY: 12,
                      child: _groupedSection(
                        title: 'Hỗ trợ & Thông tin',
                        children: [
                          _rowTile(
                            key: const Key('account-about-shop-tile'),
                            icon: Icons.storefront_outlined,
                            title: 'Giới thiệu về Konni Mart',
                            onTap: () => Navigator.push<void>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => AboutShopPage(shop: shop),
                              ),
                            ),
                          ),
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
                                ClipboardData(text: supportPhone),
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Đã sao chép $supportPhone'),
                                  ),
                                );
                              }
                            },
                          ),
                          _rowTile(
                            key: const Key('account-zalo-oa-tile'),
                            icon: Icons.notifications_active_outlined,
                            iconColor: const Color(0xff0068ff),
                            title: 'Quan tâm Zalo OA Konni Mart',
                            value: customer['zaloFollowedOa'] == true
                                ? 'Đã quan tâm'
                                : 'Nhận ưu đãi',
                            valueColor: customer['zaloFollowedOa'] == true
                                ? KonniColors.success
                                : const Color(0xff0068ff),
                            onTap: () async {
                              final oaId =
                                  str(shop.catalog?.zaloMiniApp['oaId']);
                              if (oaId.isNotEmpty && isZaloMiniAppRuntime()) {
                                final res =
                                    await followZaloOfficialAccount(oaId);
                                if (res.ok) {
                                  final followRes =
                                      await shop.markZaloOaFollowed();
                                  final pts =
                                      integer(followRes['pointsAwarded']);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          pts > 0
                                              ? 'Đã quan tâm Zalo OA! +$pts điểm thưởng đã vào tài khoản.'
                                              : 'Cảm ơn bạn đã quan tâm Zalo OA Konni Mart!',
                                        ),
                                      ),
                                    );
                                  }
                                  return;
                                }
                              }
                              final cleanPhone =
                                  supportPhone.replaceAll(RegExp(r'\s+'), '');
                              await Clipboard.setData(
                                ClipboardData(text: cleanPhone),
                              );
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
                        ],
                      ),
                    ),
                    if (signedIn) ...[
                      const SizedBox(
                        key: ValueKey('account-logout-gap'),
                        height: 14,
                      ),
                      KonniStaggerIn(
                        key: const ValueKey('account-logout-section'),
                        index: 7,
                        offsetY: 12,
                        child: _groupedSection(
                          children: [
                            _rowTile(
                              key: const Key('account-logout-tile'),
                              icon: Icons.logout_rounded,
                              iconColor: KonniColors.danger,
                              titleColor: KonniColors.danger,
                              title: 'Đăng xuất',
                              showChevron: false,
                              onTap: () => _confirmLogout(context),
                            ),
                          ],
                        ),
                      ),
                    ],
                    Padding(
                      key: const ValueKey('account-store-footer'),
                      padding: const EdgeInsets.fromLTRB(20, 22, 20, 4),
                      child: Column(
                        children: [
                          Text(
                            storeName,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: KonniColors.inkSecondary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            storeAddress,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 11.5,
                              height: 1.4,
                              color: KonniColors.inkMuted,
                            ),
                          ),
                        ],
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
  }) {
    final trimmedName = fullName.trim();
    final initial = trimmedName.isNotEmpty
        ? trimmedName.characters.first.toUpperCase()
        : 'K';
    final formattedPhone = _formatAccountPhone(phone);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(KonniRadius.banner),
        child: DecoratedBox(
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
          child: Material(
            type: MaterialType.transparency,
            child: Stack(
            children: [
              Positioned(
                right: -34,
                top: -28,
                child: IgnorePointer(
                  child: Container(
                    width: 146,
                    height: 146,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: -26,
                bottom: -44,
                child: IgnorePointer(
                  child: Container(
                    width: 116,
                    height: 116,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.05),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
                child: signedIn
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Container(
                                width: 46,
                                height: 46,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withValues(alpha: 0.16),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.34),
                                    width: 1.2,
                                  ),
                                ),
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
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 17.5,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.25,
                                        height: 1.22,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        if (formattedPhone.isNotEmpty)
                                          Text(
                                            formattedPhone,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w500,
                                              color: Colors.white
                                                  .withValues(alpha: 0.86),
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white
                                                .withValues(alpha: 0.18),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.workspace_premium_rounded,
                                                size: 13,
                                                color: Colors.white,
                                              ),
                                              const SizedBox(width: 4),
                                              Flexible(
                                                child: Text(
                                                  tierName,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 4),
                              KonniSpringTap(
                                child: IconButton(
                                  key: const Key('account-edit-profile-btn'),
                                  tooltip: 'Chỉnh sửa hồ sơ',
                                  constraints: const BoxConstraints(
                                    minWidth: 44,
                                    minHeight: 44,
                                  ),
                                  onPressed: () =>
                                      showMemberProfileSheet(context, shop),
                                  icon: Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white
                                          .withValues(alpha: 0.15),
                                      border: Border.all(
                                        color: Colors.white
                                            .withValues(alpha: 0.24),
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.edit_outlined,
                                      size: 17,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Divider(
                            height: 1,
                            color: Colors.white.withValues(alpha: 0.16),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            runSpacing: 10,
                            children: [
                              InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => Navigator.push<void>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => LoyaltyPage(shop: shop),
                                  ),
                                ),
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(minHeight: 44),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 2,
                                      horizontal: 2,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Điểm khả dụng',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w500,
                                            color: Colors.white
                                                .withValues(alpha: 0.78),
                                          ),
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          '$points',
                                          style: const TextStyle(
                                            fontSize: 21,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: -0.3,
                                            height: 1.2,
                                            color: Colors.white,
                                            fontFeatures: [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              KonniSpringTap(
                                child: OutlinedButton.icon(
                                  key: const Key('account-hero-barcode-btn'),
                                  onPressed: () =>
                                      showMemberBarcodeSheet(context, shop),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    backgroundColor:
                                        Colors.white.withValues(alpha: 0.16),
                                    side: BorderSide(
                                      color: Colors.white
                                          .withValues(alpha: 0.3),
                                    ),
                                    minimumSize: const Size(0, 44),
                                    visualDensity: VisualDensity.standard,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                    shape: const StadiumBorder(),
                                  ),
                                  icon: const Icon(
                                    Icons.qr_code_2_rounded,
                                    size: 18,
                                  ),
                                  label: const Text(
                                    'Mã thẻ quét',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(2.5),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withValues(alpha: 0.16),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.36),
                                  ),
                                ),
                                child: ClipOval(
                                  child: Image.asset(
                                    'assets/konni-mart-logo.jpg',
                                    width: 42,
                                    height: 42,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                      width: 42,
                                      height: 42,
                                      color:
                                          Colors.white.withValues(alpha: 0.16),
                                      child: const Icon(
                                        Icons.person_outline_rounded,
                                        color: Colors.white,
                                        size: 22,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'THÀNH VIÊN KONNI MART',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.7,
                                        color: Colors.white
                                            .withValues(alpha: 0.8),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    const Text(
                                      'Tích điểm & ưu đãi mỗi đơn',
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.3,
                                        height: 1.22,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Đăng nhập bằng số điện thoại để lưu sổ địa chỉ, theo dõi đơn hàng và nhận quà thành viên.',
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.45,
                              color: Colors.white.withValues(alpha: 0.86),
                            ),
                          ),
                          const SizedBox(height: 13),
                          Wrap(
                            spacing: 8,
                            runSpacing: 7,
                            children: [
                              _heroBenefitPill(
                                Icons.stars_rounded,
                                '+50 điểm chào mừng',
                              ),
                              _heroBenefitPill(
                                Icons.location_on_outlined,
                                'Lưu địa chỉ',
                              ),
                              _heroBenefitPill(
                                Icons.qr_code_2_rounded,
                                'Thẻ quét tại quầy',
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: KonniSpringTap(
                              child: FilledButton(
                                key: const Key('account-login-btn'),
                                onPressed: () =>
                                    showPhoneAuthSheet(context, shop),
                                style: FilledButton.styleFrom(
                                  elevation: 0,
                                  backgroundColor: Colors.white,
                                  foregroundColor: KonniColors.brandHero,
                                  minimumSize: const Size(0, 48),
                                  visualDensity: VisualDensity.standard,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 12,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                child: const Text(
                                  'Đăng nhập / Đăng ký SĐT',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
          ),
        ),
      ),
    );
  }

  Widget _heroBenefitPill(IconData icon, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: Colors.white.withValues(alpha: 0.94)),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: 0.95),
                ),
              ),
            ),
          ],
        ),
      );

  Widget _metricsStrip(
    BuildContext context, {
    required bool signedIn,
    required int points,
    required int promoCount,
    required int favCount,
  }) {
    final cells = [
      (
        label: 'Điểm tích lũy',
        value: signedIn ? '$points' : '0',
        onTap: () => Navigator.push<void>(
          context,
          MaterialPageRoute(builder: (_) => LoyaltyPage(shop: shop)),
        ),
      ),
      (
        label: 'Ưu đãi',
        value: '$promoCount',
        onTap: () => Navigator.push<void>(
          context,
          MaterialPageRoute(builder: (_) => PromotionsPage(shop: shop)),
        ),
      ),
      (
        label: 'Yêu thích',
        value: '$favCount',
        onTap: () => Navigator.push<void>(
          context,
          MaterialPageRoute(builder: (_) => FavoritesPage(shop: shop)),
        ),
      ),
    ];

    final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: KonniColors.surfaceStage,
        borderRadius: BorderRadius.circular(KonniRadius.card),
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final stacked = largeText || constraints.maxWidth < 270;
            if (stacked) {
              return Column(
                children: [
                  for (var i = 0; i < cells.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        indent: 16,
                        endIndent: 16,
                        color: KonniColors.border.withValues(alpha: 0.7),
                      ),
                    _metricRow(
                      label: cells[i].label,
                      value: cells[i].value,
                      onTap: cells[i].onTap,
                    ),
                  ],
                ],
              );
            }
            return IntrinsicHeight(
              child: Row(
                children: [
                  for (var i = 0; i < cells.length; i++) ...[
                    if (i > 0)
                      VerticalDivider(
                        width: 1,
                        indent: 14,
                        endIndent: 14,
                        color: KonniColors.border.withValues(alpha: 0.8),
                      ),
                    Expanded(
                      child: _metricCell(
                        label: cells[i].label,
                        value: cells[i].value,
                        onTap: cells[i].onTap,
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _metricCell({
    required String label,
    required String value,
    required VoidCallback onTap,
  }) =>
      Semantics(
        container: true,
        button: true,
        excludeSemantics: true,
        label: '$label: $value',
        child: KonniSpringTap(
          pressScale: 0.96,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 62),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: KonniColors.ink,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: KonniColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  Widget _metricRow({
    required String label,
    required String value,
    required VoidCallback onTap,
  }) =>
      Semantics(
        container: true,
        button: true,
        excludeSemantics: true,
        label: '$label: $value',
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: KonniColors.inkSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: KonniColors.ink,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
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

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(KonniRadius.card),
          boxShadow: konniCardShadow,
        ),
        child: Material(
          key: const Key('account-orders-card'),
          color: KonniColors.canvas,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KonniRadius.card),
            side: const BorderSide(color: KonniColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 12, 10),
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
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.15,
                        color: KonniColors.ink,
                      ),
                    ),
                    Semantics(
                      container: true,
                      button: true,
                      excludeSemantics: true,
                      label: 'Xem lịch sử đơn hàng',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => widget.onOpenOrders?.call(OrderGroup.all),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 44),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 8,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    'Lịch sử đơn',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: KonniColors.inkMuted,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 17,
                                  color: KonniColors.inkMuted,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final twoRows =
                          MediaQuery.textScalerOf(context).scale(14) > 18 ||
                              constraints.maxWidth < 305;
                      Widget tile(
                        (KonniIconKind, String, int, OrderGroup) item,
                      ) =>
                          Semantics(
                            container: true,
                            button: true,
                            excludeSemantics: true,
                            label: item.$3 > 0
                                ? '${item.$2}, ${item.$3} đơn hàng'
                                : item.$2,
                            child: KonniSpringTap(
                              pressScale: 0.94,
                              child: InkWell(
                                onTap: () =>
                                    widget.onOpenOrders?.call(item.$4),
                                borderRadius:
                                    BorderRadius.circular(KonniRadius.control),
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(minHeight: 72),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                      horizontal: 4,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Badge(
                                          isLabelVisible: item.$3 > 0,
                                          backgroundColor: KonniColors.brand,
                                          textStyle: const TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            fontFeatures: [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                          label: Text(
                                            item.$3 > 99 ? '99+' : '${item.$3}',
                                          ),
                                          child: Konni3dBadge(
                                            kind: item.$1,
                                            size: 42,
                                            radius: 13,
                                          ),
                                        ),
                                        const SizedBox(height: 7),
                                        Text(
                                          item.$2,
                                          textAlign: TextAlign.center,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: item.$3 > 0
                                                ? FontWeight.w600
                                                : FontWeight.w500,
                                            color: item.$3 > 0
                                                ? KonniColors.ink
                                                : KonniColors.inkSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                      if (twoRows) {
                        return Column(
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: tile(items[0])),
                                const SizedBox(width: 6),
                                Expanded(child: tile(items[1])),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: tile(items[2])),
                                const SizedBox(width: 6),
                                Expanded(child: tile(items[3])),
                              ],
                            ),
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final item in items) Expanded(child: tile(item)),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _groupedSection({
    String? title,
    required List<Widget> children,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null && title.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.1,
                    color: KonniColors.inkMuted,
                  ),
                ),
              ),
            Material(
              color: KonniColors.surfaceStage,
              borderRadius: BorderRadius.circular(KonniRadius.card),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < children.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        indent: 62,
                        endIndent: 14,
                        color: KonniColors.border.withValues(alpha: 0.72),
                      ),
                    children[i],
                  ],
                ],
              ),
            ),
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
          final hasValue = value != null && value.isNotEmpty;
          final stackValue =
              hasValue && MediaQuery.textScalerOf(context).scale(14) > 21;
          final semanticLabel = hasValue ? '$title, $value' : title;
          final effectiveIconColor = iconColor ?? KonniColors.inkSecondary;

          return Semantics(
            container: true,
            button: true,
            excludeSemantics: true,
            label: semanticLabel,
            child: InkWell(
              key: key,
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 54),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (badgeKind != null)
                        Konni3dBadge(kind: badgeKind, size: 36, radius: 10)
                      else
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: KonniColors.canvas,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: KonniColors.border.withValues(alpha: 0.8),
                            ),
                          ),
                          child: Icon(
                            icon,
                            size: 19,
                            color: effectiveIconColor,
                          ),
                        ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                height: 1.35,
                                color: titleColor ?? KonniColors.ink,
                              ),
                            ),
                            if (stackValue) ...[
                              const SizedBox(height: 2),
                              Text(
                                value,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: valueColor != null
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: valueColor ?? KonniColors.inkMuted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (hasValue && !stackValue) ...[
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 140),
                          child: Text(
                            value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: valueColor != null
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: valueColor ?? KonniColors.inkMuted,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                      if (showChevron) ...[
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 19,
                          color: KonniColors.inkSubtle,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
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
    Widget bar(double width, double height, {double radius = 6}) =>
        KonniSkeletonBox(
          width: width,
          height: height,
          borderRadius: BorderRadius.circular(radius),
        );

    return KonniShimmer(
      child: Center(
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
      ),
    );
  }
}
