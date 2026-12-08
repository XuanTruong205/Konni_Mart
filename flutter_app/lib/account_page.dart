// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'catalog.dart' show FavoritesPage;
import 'gamification_widgets.dart';
import 'member_screens.dart';
import 'orders.dart' show OrderDetailPage;
import 'purchase_ui.dart';
import 'shop.dart';

const _bgBand = Color(0xfff4f2f3);
const _hairline = Color(0xffece7e9);
const _fieldFill = Color(0xfff7f5f6);
const _fieldBorder = Color(0xffe4dde0);
const _charcoal = Color(0xff231c1e);
const _subText = Color(0xff756b6e);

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
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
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
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text(
                'Khu vực giao hàng',
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: _charcoal),
              ),
            ),
            for (final zone in zones)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: Icon(
                  str(zone['id']) == currentId
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: str(zone['id']) == currentId ? brand : _subText,
                  size: 20,
                ),
                title: Text(str(zone['name']),
                    style: const TextStyle(
                        fontSize: 14.5, fontWeight: FontWeight.w500)),
                subtitle: str(zone['eta_text']).isNotEmpty
                    ? Text('Dự kiến ${str(zone['eta_text'])}',
                        style: const TextStyle(fontSize: 12, color: _subText))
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
              child: const Text('Hủy')),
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
          const SnackBar(content: Text('Đã xóa dữ liệu trên thiết bị.')),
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
                        title: 'Giới thiệu bạn bè nhận quà',
                        value: '+30K / lượt',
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
                        icon: Icons.local_shipping_outlined,
                        title: 'Khu vực giao hàng',
                        value: areaName.isNotEmpty ? areaName : 'Chưa chọn',
                        onTap: () => _chooseDeliveryArea(context),
                      ),
                      _rowTile(
                        key: const Key('account-promos-tile'),
                        icon: Icons.confirmation_number_outlined,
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
                    ]),
                    const SizedBox(height: 8),
                    _flatSection([
                      if (signedIn)
                        _rowTile(
                          key: const Key('account-logout-tile'),
                          icon: Icons.logout_rounded,
                          title: 'Đăng xuất',
                          onTap: () => _confirmLogout(context),
                        ),
                      _rowTile(
                        icon: Icons.delete_outline_rounded,
                        iconColor: _subText,
                        title: 'Xóa dữ liệu trên thiết bị',
                        titleColor: _subText,
                        showChevron: false,
                        onTap: () => _confirmClearDevice(context),
                      ),
                    ]),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
                      child: Text(
                        'Konni Mart Cam Ranh · $storeAddress',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 11.5, color: Color(0xff9a8f92)),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: signedIn
                ? Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: const Color(0xfffdecef),
                        child: Text(
                          initial,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: brand,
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
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: _charcoal,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${phone.isNotEmpty ? '$phone · ' : ''}$tierName · $points điểm',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 12.5, color: _subText),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: const Key('account-edit-profile-btn'),
                        tooltip: 'Chỉnh sửa hồ sơ',
                        onPressed: () => showMemberProfileSheet(context, shop),
                        icon: const Icon(Icons.edit_outlined,
                            size: 19, color: _subText),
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
                            decoration: const BoxDecoration(
                              color: _fieldFill,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.person_outline_rounded,
                                size: 22, color: _charcoal),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Khách mua hàng',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: _charcoal,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Đăng nhập SĐT để tích điểm & lưu địa chỉ',
                                  style: TextStyle(
                                      fontSize: 12.5, color: _subText),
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
                            elevation: 0,
                            backgroundColor: brand,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text(
                            'Đăng nhập / Đăng ký SĐT',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
          if (!largeText) ...[
            const Divider(height: 1, color: _hairline),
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
      (Icons.receipt_long_outlined, 'Chờ xác nhận', counts['pending'] ?? 0),
      (Icons.inventory_2_outlined, 'Chuẩn bị', counts['processing'] ?? 0),
      (Icons.local_shipping_outlined, 'Đang giao', counts['shipping'] ?? 0),
      (Icons.check_circle_outline_rounded, 'Hoàn tất', counts['completed'] ?? 0),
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
                  onTap: widget.onOpenOrders,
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
              Widget tile((IconData, String, int) item) => InkWell(
                    onTap: widget.onOpenOrders,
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
                            child: Icon(item.$1, size: 23, color: _charcoal),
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
            minLeadingWidth: 24,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            leading: Icon(icon, size: 21, color: iconColor ?? _charcoal),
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
                      size: 19, color: Color(0xffaba2a5)),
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

  InputDecoration _input(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 14, color: Color(0xff9e9497)),
        filled: true,
        fillColor: _fieldFill,
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _fieldBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _fieldBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _charcoal, width: 1.2),
        ),
      );

  Future<void> _submit() async {
    final id = _idCtrl.text.trim().toUpperCase();
    final phone = _phoneCtrl.text.trim();
    if (!RegExp(r'^KM\d{6}-\d+$').hasMatch(id)) {
      setState(() => _error = 'Nhập đúng định dạng mã đơn (VD: KM261208-0001).');
      return;
    }
    if (phone.length < 10) {
      setState(() => _error = 'Vui lòng nhập đủ 10 số điện thoại người nhận.');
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
        padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Tra cứu đơn hàng',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: _charcoal),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.maybePop(context),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints.tightFor(width: 32, height: 32),
                  icon:
                      const Icon(Icons.close_rounded, size: 20, color: _subText),
                ),
              ],
            ),
            if (recent.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'Đơn gần đây',
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w600, color: _subText),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final ord in recent)
                    ActionChip(
                      backgroundColor: _fieldFill,
                      side: const BorderSide(color: _fieldBorder),
                      label: Text(
                        orderId(ord),
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _charcoal),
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
            const SizedBox(height: 16),
            const Text('Mã đơn hàng',
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xff4a4144))),
            const SizedBox(height: 6),
            TextField(
              controller: _idCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: _input('VD: KM261208-0001'),
            ),
            const SizedBox(height: 14),
            const Text('Số điện thoại người nhận',
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xff4a4144))),
            const SizedBox(height: 6),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: _input('0906 500 104'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(fontSize: 13, color: brand)),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _busy ? null : _submit,
              style: FilledButton.styleFrom(
                elevation: 0,
                backgroundColor: brand,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Tra cứu',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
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
        backgroundColor: _bgBand,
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
              children: [
                if (policies.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Cửa hàng chưa công bố chính sách.'),
                  )
                else
                  Material(
                    color: Colors.white,
                    child: Column(
                      children: [
                        for (var i = 0; i < policies.length; i++) ...[
                          if (i > 0)
                            const Divider(height: 1, color: _hairline),
                          ExpansionTile(
                            shape: const Border(),
                            title: Text(str(policies[i]['title']),
                                style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    color: _charcoal)),
                            children: [
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 16),
                                child: SelectableText(
                                  str(policies[i]['contentMarkdown'] ??
                                      policies[i]['content_markdown']),
                                  style: const TextStyle(
                                      fontSize: 13.5,
                                      height: 1.55,
                                      color: _subText),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      );
}
