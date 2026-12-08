// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'catalog.dart' show FavoritesPage;
import 'member_screens.dart';
import 'orders.dart' show OrderDetailPage;
import 'purchase_ui.dart';
import 'shop.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({
    super.key,
    required this.shop,
    this.onOpenOrders,
  });

  final Shop shop;
  final VoidCallback? onOpenOrders;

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
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => _OrderLookupSheet(shop: shop),
    );
  }

  Future<void> _chooseDeliveryArea(BuildContext context) async {
    final zones = (shop.catalog?.deliveryZones ?? [])
        .where((z) => z['active'] != false)
        .toList();
    if (zones.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Danh sách khu vực giao hàng đang được cập nhật.')),
      );
      return;
    }
    final currentId = str(shop.deliveryPreference?['id']);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text(
                'Chọn khu vực giao hàng',
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w800, color: inkDark),
              ),
            ),
            for (final zone in zones)
              ListTile(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                leading: Icon(
                  str(zone['id']) == currentId
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: brand,
                ),
                title: Text(str(zone['name']),
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: str(zone['eta_text']).isNotEmpty
                    ? Text('Dự kiến ${str(zone['eta_text'])}')
                    : null,
                onTap: () async {
                  await shop.selectDeliveryArea(zone);
                  if (context.mounted) Navigator.pop(context);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Đăng xuất tài khoản thành viên?'),
        content: const Text(
            'Bạn có thể đăng nhập lại bất cứ lúc nào bằng số điện thoại. Giỏ hàng hiện tại trên máy vẫn được giữ.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Quay lại')),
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
          const SnackBar(content: Text('Đã đăng xuất tài khoản thành viên.')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Future<void> _confirmClearDevice(BuildContext context) async {
    final verified = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa dữ liệu trên thiết bị?'),
        content: const Text(
            'Giỏ hàng, yêu thích và phiên mua hàng trên thiết bị sẽ bị xóa.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Quay lại')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(backgroundColor: brand),
              child: const Text('Xóa dữ liệu')),
        ],
      ),
    );
    if (verified != true) return;
    try {
      await shop.clearDevice();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã xóa dữ liệu mua hàng trên thiết bị.')),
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
      final st = str(o['status']);
      if (['pending_payment', 'pending_confirm', 'awaiting_customer_confirmation']
          .contains(st)) {
        pending++;
      } else if (['confirmed', 'picking', 'packed'].contains(st)) {
        processing++;
      } else if (['out_for_delivery', 'shipping'].contains(st)) {
        shipping++;
      } else if (['delivered', 'completed'].contains(st)) {
        completed++;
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
        final areaName = str(shop.deliveryPreference?['name']);
        final supportPhone = shop.catalog?.supportPhone ?? '0906 50 01 04';
        final storeAddress = str(shop.catalog?.cms['address']).isNotEmpty
            ? str(shop.catalog?.cms['address'])
            : '35 Đường 22/8, P. Cam Linh, TP. Cam Ranh';

        return RefreshIndicator(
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
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: [
                  _memberHeroCard(
                    context,
                    signedIn: signedIn,
                    fullName: str(customer['fullName']),
                    phone: str(customer['phone']),
                    tierName: tierName,
                    points: points,
                  ),
                  const SizedBox(height: 14),
                  _orderStatusCard(context, counts),
                  const SizedBox(height: 14),
                  _sectionLabel('Tiện ích thành viên'),
                  _cardGroup([
                    _menuTile(
                      key: const Key('account-loyalty-tile'),
                      icon: Icons.stars_rounded,
                      title: 'Tích điểm & Hạng thành viên',
                      subtitle: signedIn
                          ? '$tierName · $points điểm'
                          : 'Nhận +50 điểm chào mừng khi đăng nhập',
                      badge: signedIn ? '$points điểm' : '+50đ',
                      onTap: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                            builder: (_) => LoyaltyPage(shop: shop)),
                      ),
                    ),
                    _menuTile(
                      key: const Key('account-addresses-tile'),
                      icon: Icons.location_on_outlined,
                      title: 'Sổ địa chỉ giao hàng',
                      subtitle: signedIn
                          ? (shop.memberAddressesCount > 0
                              ? '${shop.memberAddressesCount} địa chỉ đã lưu'
                              : 'Thêm địa chỉ nhận hàng nhanh')
                          : 'Đăng nhập SĐT để lưu nhiều địa chỉ',
                      badge: shop.memberAddressesCount > 0
                          ? '${shop.memberAddressesCount}'
                          : null,
                      onTap: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                            builder: (_) => AddressBookPage(shop: shop)),
                      ),
                    ),
                    _menuTile(
                      icon: Icons.local_shipping_outlined,
                      title: 'Khu vực giao hàng',
                      subtitle: areaName.isNotEmpty
                          ? areaName
                          : 'Chọn phường / xã để tính phí & giờ giao',
                      onTap: () => _chooseDeliveryArea(context),
                    ),
                    _menuTile(
                      key: const Key('account-promos-tile'),
                      icon: Icons.confirmation_number_outlined,
                      title: 'Ưu đãi & Mã giảm giá',
                      subtitle: promoCount > 0
                          ? '$promoCount chương trình đang mở'
                          : 'Xem ưu đãi cửa hàng',
                      badge: promoCount > 0 ? '$promoCount' : null,
                      onTap: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                            builder: (_) => PromotionsPage(shop: shop)),
                      ),
                    ),
                    _menuTile(
                      icon: Icons.favorite_border_rounded,
                      title: 'Sản phẩm yêu thích',
                      subtitle: favCount > 0
                          ? '$favCount sản phẩm đã lưu'
                          : 'Lưu món hay mua cho mẹ & bé',
                      badge: favCount > 0 ? '$favCount' : null,
                      onTap: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                            builder: (_) => FavoritesPage(shop: shop)),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  _sectionLabel('Hỗ trợ & Cửa hàng'),
                  _cardGroup([
                    _menuTile(
                      icon: Icons.manage_search_rounded,
                      title: 'Tra cứu đơn hàng',
                      subtitle: 'Tra nhanh bằng mã đơn KM... và SĐT nhận',
                      onTap: () => _lookup(context),
                    ),
                    _menuTile(
                      icon: Icons.policy_outlined,
                      title: 'Chính sách cửa hàng',
                      subtitle: 'Giao hàng, đổi trả & cam kết hàng nội địa Nhật',
                      onTap: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                            builder: (_) => PolicyPage(
                                future: shop.api.request('/policies'))),
                      ),
                    ),
                    _menuTile(
                      icon: Icons.storefront_outlined,
                      title: 'Konni Mart Cam Ranh',
                      subtitle: '$storeAddress\nHotline / Zalo: $supportPhone',
                      trailing: IconButton(
                        tooltip: 'Sao chép số hotline',
                        onPressed: () async {
                          await Clipboard.setData(
                              ClipboardData(text: supportPhone));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text(
                                      'Đã sao chép Hotline $supportPhone')),
                            );
                          }
                        },
                        icon: const Icon(Icons.copy_rounded,
                            size: 18, color: brand),
                      ),
                      onTap: () async {
                        await Clipboard.setData(
                            ClipboardData(text: supportPhone));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content:
                                    Text('Đã sao chép Hotline $supportPhone')),
                          );
                        }
                      },
                    ),
                  ]),
                  const SizedBox(height: 14),
                  _sectionLabel('Phiên & Thiết bị'),
                  _cardGroup([
                    if (signedIn)
                      _menuTile(
                        key: const Key('account-logout-tile'),
                        icon: Icons.logout_rounded,
                        title: 'Đăng xuất tài khoản thành viên',
                        subtitle: 'Giữ nguyên giỏ hàng hiện tại trên máy',
                        onTap: () => _confirmLogout(context),
                      ),
                    _menuTile(
                      icon: Icons.delete_sweep_outlined,
                      iconColor: brand,
                      titleColor: brand,
                      title: 'Xóa dữ liệu mua hàng trên thiết bị',
                      subtitle: 'Xóa giỏ hàng, yêu thích và phiên thiết bị',
                      onTap: () => _confirmClearDevice(context),
                    ),
                  ]),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _memberHeroCard(
    BuildContext context, {
    required bool signedIn,
    required String fullName,
    required String phone,
    required String tierName,
    required int points,
  }) {
    if (signedIn) {
      final initial =
          fullName.isNotEmpty ? fullName.trim().substring(0, 1).toUpperCase() : 'K';
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xffc8102e), Color(0xff990c24)],
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x24c8102e),
              blurRadius: 14,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: Colors.white.withValues(alpha: .22),
                  child: Text(
                    initial,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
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
                        fullName.isEmpty ? 'Thành viên Konni Mart' : fullName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        phone.isNotEmpty ? phone : 'Đã xác thực SĐT',
                        style: const TextStyle(
                            fontSize: 12.5, color: Color(0xffffdfe5)),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: const Key('account-edit-profile-btn'),
                  tooltip: 'Chỉnh sửa hồ sơ',
                  onPressed: () => showMemberProfileSheet(context, shop),
                  icon: const Icon(Icons.edit_outlined,
                      size: 20, color: Colors.white),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                InkWell(
                  onTap: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(builder: (_) => LoyaltyPage(shop: shop)),
                  ),
                  borderRadius: BorderRadius.circular(99),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .18),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.workspace_premium_rounded,
                            size: 15, color: Color(0xffffdc73)),
                        const SizedBox(width: 5),
                        Text(
                          '$tierName · $points điểm',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xfff2dce1)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0a2b151a),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(
                  color: Color(0xfffdecef),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.person_outline_rounded,
                    color: brand, size: 25),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Khách mua hàng',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: inkDark,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Đăng nhập SĐT để nhận +50 điểm & lưu sổ địa chỉ',
                      style: TextStyle(fontSize: 12.5, color: inkMuted),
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
              onPressed: () => showPhoneAuthSheet(context, shop),
              style: FilledButton.styleFrom(
                backgroundColor: brand,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 44),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (MediaQuery.textScalerOf(context).scale(14) <= 21) ...[
                    const Icon(Icons.phone_iphone_rounded, size: 18),
                    const SizedBox(width: 6),
                  ],
                  const Flexible(
                    child: Text(
                      'Đăng nhập / Đăng ký SĐT',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _orderStatusCard(BuildContext context, Map<String, int> counts) {
    final items = [
      (Icons.receipt_long_outlined, 'Chờ xác nhận', counts['pending'] ?? 0),
      (Icons.inventory_2_outlined, 'Đang chuẩn bị', counts['processing'] ?? 0),
      (Icons.local_shipping_outlined, 'Đang giao', counts['shipping'] ?? 0),
      (Icons.task_alt_rounded, 'Hoàn tất', counts['completed'] ?? 0),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xfff1e8ea), width: 0.8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x082b151a),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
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
                    color: inkDark),
              ),
              TextButton(
                onPressed: widget.onOpenOrders,
                style: TextButton.styleFrom(
                  foregroundColor: brand,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text('Xem tất cả',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w600)),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 17),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, constraints) {
            final twoRows =
                MediaQuery.textScalerOf(context).scale(14) > 20 ||
                    constraints.maxWidth < 300;
            Widget tile((IconData, String, int) item) => InkWell(
                  onTap: widget.onOpenOrders,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Badge(
                          isLabelVisible: item.$3 > 0,
                          backgroundColor: brand,
                          label: Text('${item.$3}'),
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: const BoxDecoration(
                              color: Color(0xfffff2f5),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(item.$1, size: 19, color: brand),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.$2,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: inkDark),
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
    );
  }

  Widget _sectionLabel(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: Color(0xff7d7376),
            letterSpacing: 0.2,
          ),
        ),
      );

  Widget _cardGroup(List<Widget> children) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [
            BoxShadow(
              color: Color(0x082b151a),
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xfff1e8ea), width: 0.8),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0)
                  const Divider(
                      height: 1,
                      indent: 58,
                      endIndent: 14,
                      color: Color(0xfff4ecee)),
                children[i],
              ],
            ],
          ),
        ),
      );

  Widget _menuTile({
    Key? key,
    required IconData icon,
    required String title,
    String? subtitle,
    String? badge,
    Color? iconColor,
    Color? titleColor,
    Widget? trailing,
    required VoidCallback onTap,
  }) =>
      Builder(
        builder: (context) {
          final showBadge = badge != null &&
              MediaQuery.textScalerOf(context).scale(14) <= 21;
          return ListTile(
            key: key,
            onTap: onTap,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
            leading: Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: Color(0xfffff2f5),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 19, color: iconColor ?? brand),
            ),
            title: Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: titleColor ?? inkDark,
              ),
            ),
            subtitle: subtitle != null
                ? Text(
                    subtitle,
                    style: const TextStyle(fontSize: 12, color: inkMuted),
                  )
                : null,
            trailing: trailing ??
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (showBadge) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xfffdecef),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          badge,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: brand,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    const Icon(Icons.chevron_right_rounded,
                        size: 20, color: Color(0xff9a8f92)),
                  ],
                ),
          );
        },
      );
}

class _OrderLookupSheet extends StatefulWidget {
  const _OrderLookupSheet({required this.shop});
  final Shop shop;

  @override
  State<_OrderLookupSheet> createState() => _OrderLookupSheetState();
}

class _OrderLookupSheetState extends State<_OrderLookupSheet> {
  final _idCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _idCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final id = _idCtrl.text.trim().toUpperCase();
    final phone = _phoneCtrl.text.trim();
    if (!RegExp(r'^KM\d{6}-\d+$').hasMatch(id)) {
      setState(() => _error = 'Nhập đúng định dạng mã đơn (VD: KM261208-0001).');
      return;
    }
    if (phone.length < 10) {
      setState(() => _error = 'Vui lòng nhập số điện thoại người nhận (10 số).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = object(await widget.shop.api.request(
        '/orders/lookup-verify',
        body: {'orderId': id, 'recipientPhone': phone},
        buyer: true,
      ));
      final order = object(response['order'] ?? response);
      if (!mounted) return;
      if (orderId(order).isEmpty) {
        throw const ApiError('Chưa xác minh được đơn hàng.');
      }
      Navigator.pop(context);
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => OrderDetailPage(
            shop: widget.shop,
            id: orderId(order),
            initial: order,
          ),
        ),
      );
    } on ApiError catch (err) {
      if (mounted) setState(() => _error = err.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Chưa tra cứu được đơn hàng. Hãy thử lại.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final recent = widget.shop.recentOrders.take(3).toList();
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(
                    color: Color(0xfffdecef),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.manage_search_rounded,
                      color: brand, size: 22),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tra cứu đơn hàng',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: inkDark),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Nhập mã đơn KM... và SĐT người nhận để xem trạng thái',
                        style: TextStyle(fontSize: 12.5, color: inkMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (recent.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text(
                'Đơn gần đây trên thiết bị',
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: inkMuted),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final ord in recent)
                    ActionChip(
                      backgroundColor: const Color(0xfffff2f5),
                      side: const BorderSide(color: Color(0xfff2dce1)),
                      label: Text(
                        orderId(ord),
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: brand),
                      ),
                      onPressed: () {
                        Navigator.pop(context);
                        Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => OrderDetailPage(
                              shop: widget.shop,
                              id: orderId(ord),
                              initial: ord,
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: _idCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: 'Mã đơn hàng',
                hintText: 'VD: KM261208-0001',
                filled: true,
                fillColor: const Color(0xfffaf5f7),
                prefixIcon:
                    const Icon(Icons.receipt_long_outlined, color: brand),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xfff1dce1)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xfff1dce1)),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'Số điện thoại người nhận',
                hintText: 'VD: 0906500104',
                filled: true,
                fillColor: const Color(0xfffaf5f7),
                prefixIcon:
                    const Icon(Icons.phone_iphone_rounded, color: brand),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xfff1dce1)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xfff1dce1)),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!,
                  style: const TextStyle(
                      fontSize: 13, color: brand, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor: brand,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Tra cứu đơn hàng',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}

class PolicyPage extends StatelessWidget {
  const PolicyPage({super.key, required this.future});
  final Future<dynamic> future;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xfffaf7f8),
        appBar: AppBar(
          title: const Text('Chính sách cửa hàng',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
        ),
        body: FutureBuilder(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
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
              padding: const EdgeInsets.all(16),
              children: [
                if (policies.isEmpty)
                  const Text('Cửa hàng chưa công bố chính sách.'),
                for (final item in policies)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Material(
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: Color(0xfff1e8ea)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ExpansionTile(
                        shape: const Border(),
                        title: Text(str(item['title']),
                            style: const TextStyle(
                                fontSize: 14.5, fontWeight: FontWeight.w700)),
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                            child: SelectableText(
                              str(item['contentMarkdown'] ??
                                  item['content_markdown']),
                              style:
                                  const TextStyle(fontSize: 13.5, height: 1.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      );
}
