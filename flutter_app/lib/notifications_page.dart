// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'catalog.dart';
import 'konni_icons.dart';
import 'member_screens.dart' show LoyaltyPage;
import 'order_history_ui.dart' show OrderGroup;
import 'orders.dart';
import 'purchase_ui.dart';
import 'shop.dart';

enum _NotifTab {
  featured('Nổi bật'),
  promo('Khuyến mãi'),
  loyalty('Điểm & Quà'),
  store('Tin Konni');

  const _NotifTab(this.label);
  final String label;
}

class _OrderNotifEntry {
  const _OrderNotifEntry({
    required this.nid,
    required this.orderIdValue,
    required this.title,
    required this.subtitle,
    required this.timestamp,
    required this.iconKind,
    this.imageUrl = '',
    this.orderData,
  });

  final String nid;
  final String orderIdValue;
  final String title;
  final String subtitle;
  final String timestamp;
  final KonniIconKind iconKind;
  final String imageUrl;
  final Json? orderData;
}

class _FeedNotifEntry {
  const _FeedNotifEntry({
    required this.nid,
    required this.tab,
    required this.title,
    required this.body,
    required this.timestamp,
    required this.iconKind,
    this.promoCode = '',
    this.onTap,
  });

  final String nid;
  final _NotifTab tab;
  final String title;
  final String body;
  final String timestamp;
  final KonniIconKind iconKind;
  final String promoCode;
  final VoidCallback? onTap;
}

String _formatVnNotifTime(Object? raw) {
  final text = str(raw).trim();
  if (text.isEmpty) return '';
  final dt = DateTime.tryParse(text);
  if (dt == null) return '';
  final vn = dt.toUtc().add(const Duration(hours: 7));
  final hh = vn.hour.toString().padLeft(2, '0');
  final mm = vn.minute.toString().padLeft(2, '0');
  final dd = vn.day.toString().padLeft(2, '0');
  final mo = vn.month.toString().padLeft(2, '0');
  return '$hh:$mm $dd-$mo-${vn.year}';
}

/// Full-screen Shopee-style Notifications Center backed 100% by real API data.
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({
    super.key,
    required this.shop,
    this.onOpenOrders,
    this.onOpenCart,
  });

  final Shop shop;
  final void Function([OrderGroup? group])? onOpenOrders;
  final VoidCallback? onOpenCart;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  _NotifTab _selectedTab = _NotifTab.featured;

  Shop get shop => widget.shop;

  @override
  void initState() {
    super.initState();
    unawaited(shop.refreshSupportNotifications());
    unawaited(shop.refreshHomeContext());
  }

  Future<void> _refreshAll() => Future.wait([
        shop.refresh(),
        shop.refreshMember(),
        shop.refreshHomeContext(),
        shop.refreshSupportNotifications(),
      ]);

  String _firstOrderImage(Json order) {
    final lines = rows(order['lines'] ?? order['items']);
    for (final line in lines) {
      final direct = str(line['imageUrl'] ?? line['image_url']);
      if (direct.isNotEmpty) return direct;
      final pid = str(line['productId'] ?? line['product_id']);
      final prod = shop.product(pid);
      if (prod != null && prod.image.isNotEmpty) return prod.image;
    }
    return '';
  }

  List<_OrderNotifEntry> _buildOrderEntries() {
    final out = <_OrderNotifEntry>[];
    final activeOrders =
        shop.recentOrders.where((order) => !orderIsClosed(order)).toList();

    for (final order in activeOrders) {
      final oid = orderId(order);
      if (oid.isEmpty) continue;
      final st = str(object(order['statuses'])['order'] ?? order['status']);
      final ful = str(object(order['statuses'])['fulfillment']);
      final needsConfirm = st == 'awaiting_customer_confirmation';
      out.add(_OrderNotifEntry(
        nid: 'order:$oid:$st:$ful',
        orderIdValue: oid,
        title: orderStatus(order),
        subtitle:
            'Đơn $oid${needsConfirm ? ' · Cần bạn xác nhận thay thế / cân lại.' : ' · Theo dõi hành trình giao hàng của bạn.'}',
        timestamp: _formatVnNotifTime(order['updatedAt'] ?? order['createdAt']),
        iconKind: needsConfirm
            ? KonniIconKind.warningAlert
            : KonniIconKind.truck,
        imageUrl: _firstOrderImage(order),
        orderData: order,
      ));
    }

    for (final ticket in shop.notificationTickets) {
      final tid = str(ticket['id']);
      final oid = str(ticket['orderId']);
      if (tid.isEmpty) continue;
      final reply = str(ticket['latestStaffReply']);
      out.add(_OrderNotifEntry(
        nid: 'ticket:$tid:${str(ticket['status'])}:${str(ticket['updatedAt'])}',
        orderIdValue: oid,
        title: reply.isNotEmpty
            ? 'CSKH vừa phản hồi ($oid)'
            : (str(ticket['subject']).isNotEmpty
                ? str(ticket['subject'])
                : 'Hỗ trợ đơn $oid'),
        subtitle: reply.isNotEmpty
            ? reply
            : 'Trạng thái: ${statusLabel(ticket['status'])}',
        timestamp: _formatVnNotifTime(ticket['updatedAt']),
        iconKind: KonniIconKind.supportHeadset,
      ));
    }

    for (final ret in shop.notificationReturns) {
      final rid = str(ret['id']);
      final oid = str(ret['orderId']);
      final st = str(ret['status']);
      if (rid.isEmpty) continue;
      final label = switch (st) {
        'approved' => 'Đã duyệt đổi trả / hoàn tiền cho đơn $oid.',
        'completed' || 'refunded' => 'Đã hoàn tiền cho đơn $oid thành công.',
        _ => 'Cập nhật yêu cầu đổi trả: ${statusLabel(st)}.',
      };
      out.add(_OrderNotifEntry(
        nid: 'return:$rid:$st:${str(ret['updatedAt'])}',
        orderIdValue: oid,
        title: 'Đổi trả đơn $oid',
        subtitle: label,
        timestamp: _formatVnNotifTime(ret['updatedAt']),
        iconKind: KonniIconKind.packageBox,
      ));
    }

    for (final order in shop.reviewableCompletedOrders) {
      final oid = orderId(order);
      if (oid.isEmpty) continue;
      out.add(_OrderNotifEntry(
        nid: 'review:$oid',
        orderIdValue: oid,
        title: 'Đã hoàn tất đơn',
        subtitle:
            'Đơn $oid đã giao xong. Chia sẻ cảm nhận của bạn ngay nhé!',
        timestamp: _formatVnNotifTime(order['updatedAt'] ?? order['createdAt']),
        iconKind: KonniIconKind.shoppingBags,
        imageUrl: _firstOrderImage(order),
        orderData: order,
      ));
    }

    return out;
  }

  List<_FeedNotifEntry> _buildFeedEntries() {
    final entries = <_FeedNotifEntry>[];
    final catalog = shop.catalog;

    if (catalog != null && !catalog.acceptingOrders) {
      entries.add(_FeedNotifEntry(
        nid: 'pause:${catalog.pauseReason}',
        tab: _NotifTab.store,
        title: 'Tạm ngưng nhận đơn',
        body: catalog.pauseReason.isEmpty
            ? 'Cửa hàng đang tạm ngưng nhận đơn mới.'
            : catalog.pauseReason,
        timestamp: '',
        iconKind: KonniIconKind.warningAlert,
      ));
    }

    final announcement = str(catalog?.cms['announcement']).trim();
    if (announcement.isNotEmpty) {
      entries.add(_FeedNotifEntry(
        nid: 'announcement:${announcement.hashCode}',
        tab: _NotifTab.store,
        title: 'Tin từ Konni Mart',
        body: announcement,
        timestamp: '',
        iconKind: KonniIconKind.megaphone,
      ));
    }

    for (final b in catalog?.broadcastNotifications ?? const <Json>[]) {
      final bid = str(b['id']);
      if (bid.isEmpty) continue;
      final cat = str(b['category']).toLowerCase();
      final isPromo =
          cat.isEmpty || cat == 'promo' || cat == 'promotion' || cat == 'flash_sale';
      final target = str(b['actionTarget']);
      entries.add(_FeedNotifEntry(
        nid: 'broadcast:$bid',
        tab: isPromo ? _NotifTab.promo : _NotifTab.store,
        title: str(b['title']),
        body: str(b['body']),
        timestamp: _formatVnNotifTime(b['startsAt']),
        iconKind: switch (cat) {
          'restock' => KonniIconKind.packageBox,
          'holiday' => KonniIconKind.gift,
          'order' => KonniIconKind.truck,
          _ => KonniIconKind.ticket,
        },
        onTap: target.startsWith('product:')
            ? () {
                final p = shop.product(target.substring(8));
                if (p != null) pushProduct(context, shop, p);
              }
            : null,
      ));
    }

    for (final item in shop.backInStockFavorites) {
      entries.add(_FeedNotifEntry(
        nid: 'restock:${item.id}',
        tab: _NotifTab.store,
        title: '${item.name} đã có hàng lại',
        body: 'Món bạn yêu thích vừa về kho Konni Mart · ${vnd(item.price)}',
        timestamp: '',
        iconKind: KonniIconKind.packageBox,
        onTap: () {
          shop.dismissBackInStock(item.id);
          pushProduct(context, shop, item);
        },
      ));
    }

    for (final entry in rows(shop.memberLoyalty?['ledger']).take(3)) {
      final lid = str(entry['id']);
      if (lid.isEmpty) continue;
      final delta = entry['pointsDelta'] is int
          ? entry['pointsDelta'] as int
          : integer(entry['points_delta']);
      final reason = str(entry['reason']);
      entries.add(_FeedNotifEntry(
        nid: 'loyalty:$lid',
        tab: _NotifTab.loyalty,
        title: '${delta >= 0 ? '+' : ''}$delta điểm thành viên',
        body: reason.isEmpty ? 'Biến động điểm Konni Member' : reason,
        timestamp: _formatVnNotifTime(entry['createdAt'] ?? entry['created_at']),
        iconKind: delta >= 0 ? KonniIconKind.loyaltyMedal : KonniIconKind.ticket,
        onTap: () => Navigator.push<void>(
          context,
          MaterialPageRoute(builder: (_) => LoyaltyPage(shop: shop)),
        ),
      ));
    }

    for (final promo in catalog?.promotions ?? const <Json>[]) {
      final code = str(promo['code']).trim().toUpperCase();
      if (code.isEmpty) continue;
      final minOrder = integer(
          promo['minimum'] ?? promo['min_subtotal_vnd'] ?? promo['minOrder']);
      final maxCap = integer(promo['maximum'] ?? promo['max_discount_vnd']);
      final title = str(promo['title']).isNotEmpty
          ? str(promo['title'])
          : str(promo['name']);
      final detail = minOrder > 0
          ? 'Mã $code · Đơn từ ${vnd(minOrder)}${maxCap > 0 ? ' · Tối đa ${vnd(maxCap)}' : ''}'
          : 'Mã $code · Áp dụng cho mọi đơn hàng';
      entries.add(_FeedNotifEntry(
        nid: 'promo:$code',
        tab: _NotifTab.promo,
        title: title.isNotEmpty ? title : 'Ưu đãi mã $code',
        body: detail,
        timestamp: '',
        iconKind: KonniIconKind.ticket,
        promoCode: code,
      ));
    }

    return entries;
  }

  int _unreadForTab(_NotifTab tab) => switch (tab) {
        _NotifTab.featured => shop.featuredUnreadCount,
        _NotifTab.promo => shop.promoUnreadCount,
        _NotifTab.loyalty => shop.loyaltyUnreadCount,
        _NotifTab.store => shop.storeUnreadCount,
      };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: shop,
      builder: (context, _) {
        final orderEntries = _buildOrderEntries();
        final allFeed = _buildFeedEntries();
        final visibleFeed = _selectedTab == _NotifTab.featured
            ? allFeed
            : allFeed.where((e) => e.tab == _selectedTab).toList();
        final orderUnread = shop.orderUnreadCount;
        final totalUnread = shop.unreadNotificationCount;

        return Scaffold(
          backgroundColor: KonniColors.canvas,
          appBar: AppBar(
            toolbarHeight: 56,
            title: const Text(
              'Thông báo',
              style: TextStyle(
                fontSize: 17.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
                color: KonniColors.ink,
              ),
            ),
            centerTitle: false,
            backgroundColor: KonniColors.canvas,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            foregroundColor: KonniColors.ink,
            actions: [
              IconButton(
                tooltip: 'Giỏ hàng',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: Badge(
                  isLabelVisible: shop.count > 0,
                  backgroundColor: KonniColors.brand,
                  label: Text(
                    '${shop.count > 99 ? '99+' : shop.count}',
                    style: const TextStyle(
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  child: const Icon(
                    Icons.shopping_cart_outlined,
                    color: KonniColors.ink,
                  ),
                ),
                onPressed: () {
                  Navigator.pop(context);
                  widget.onOpenCart?.call();
                },
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: SafeArea(
            top: false,
            child: RefreshIndicator(
              color: KonniColors.brand,
              onRefresh: _refreshAll,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 28),
                    children: [
                      if (shop.error != null) _buildErrorBanner(),
                      _buildOrderUpdatesSection(orderEntries, orderUnread),
                      const SizedBox(
                        height: 8,
                        child: ColoredBox(color: KonniColors.surfaceStage),
                      ),
                      _buildLatestUpdatesSection(visibleFeed, totalUnread),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildErrorBanner() {
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
    final retryBtn = TextButton(
      onPressed: shop.loading ? null : _refreshAll,
      style: TextButton.styleFrom(
        foregroundColor: KonniColors.brand,
        minimumSize: const Size(44, 44),
        visualDensity: VisualDensity.standard,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textStyle: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      child: const Text('Thử lại'),
    );
    const msgRow = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(
            Icons.wifi_off_rounded,
            size: 18,
            color: KonniColors.danger,
          ),
        ),
        SizedBox(width: 10),
        Expanded(
          child: Text(
            'Chưa làm mới được thông báo. Kéo xuống hoặc thử lại.',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              color: KonniColors.inkSecondary,
            ),
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: KonniColors.dangerSoft,
          borderRadius: BorderRadius.circular(14),
        ),
        child: largeText
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  msgRow,
                  const SizedBox(height: 6),
                  Align(alignment: Alignment.centerRight, child: retryBtn),
                ],
              )
            : Row(
                children: [
                  const Expanded(child: msgRow),
                  const SizedBox(width: 8),
                  retryBtn,
                ],
              ),
      ),
    );
  }

  Widget _buildOrderUpdatesSection(
    List<_OrderNotifEntry> entries,
    int orderUnread,
  ) {
    final topTwo = entries.take(2).toList();
    return Container(
      color: KonniColors.canvas,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Flexible(
                      child: Text(
                        'Cập nhật đơn hàng',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: KonniColors.ink,
                        ),
                      ),
                    ),
                    if (orderUnread > 0) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: KonniColors.brand,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$orderUnread',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onOpenOrders?.call(OrderGroup.all);
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: KonniColors.inkMuted,
                    minimumSize: const Size(44, 44),
                    visualDensity: VisualDensity.standard,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Xem thêm',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: KonniColors.inkMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: KonniColors.inkMuted,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (topTwo.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              decoration: BoxDecoration(
                color: KonniColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: KonniColors.surfaceMuted,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.local_shipping_outlined,
                      size: 20,
                      color: KonniColors.inkMuted,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Chưa có cập nhật đơn hàng mới. Đặt hàng để theo dõi trạng thái tại đây.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: KonniColors.inkMuted,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            for (var i = 0; i < topTwo.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _orderCard(topTwo[i]),
            ],
        ],
      ),
    );
  }

  Widget _orderCard(_OrderNotifEntry entry) {
    final isUnread = !shop.readNotificationIds.contains(entry.nid);
    return Semantics(
      button: true,
      label:
          '${isUnread ? 'Chưa đọc. ' : ''}${entry.title}. ${entry.subtitle}${entry.timestamp.isNotEmpty ? '. ${entry.timestamp}' : ''}',
      child: Material(
        color: isUnread
            ? KonniColors.brandSoft.withValues(alpha: 0.45)
            : KonniColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            shop.markNotificationRead(entry.nid);
            if (entry.orderIdValue.isNotEmpty) {
              Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => OrderDetailPage(
                    shop: shop,
                    id: entry.orderIdValue,
                    initial: entry.orderData,
                  ),
                ),
              );
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (isUnread)
                            Container(
                              width: 7,
                              height: 7,
                              margin: const EdgeInsets.only(right: 6),
                              decoration: const BoxDecoration(
                                color: KonniColors.brand,
                                shape: BoxShape.circle,
                              ),
                            ),
                          Expanded(
                            child: Text(
                              entry.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: KonniColors.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        entry.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: KonniColors.inkSecondary,
                        ),
                      ),
                      if (entry.timestamp.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          entry.timestamp,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: KonniColors.inkMuted,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: entry.imageUrl.isNotEmpty
                      ? SizedBox(
                          width: 52,
                          height: 52,
                          child: ProductImage(src: entry.imageUrl),
                        )
                      : Konni3dBadge(
                          kind: entry.iconKind,
                          size: 52,
                          radius: 12,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLatestUpdatesSection(
    List<_FeedNotifEntry> visibleFeed,
    int totalUnread,
  ) {
    return Container(
      color: KonniColors.canvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Cập nhật mới nhất',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: KonniColors.ink,
                    ),
                  ),
                ),
                TextButton(
                  onPressed:
                      totalUnread > 0 ? shop.markAllNotificationsRead : null,
                  style: TextButton.styleFrom(
                    foregroundColor: KonniColors.brand,
                    disabledForegroundColor: KonniColors.inkSubtle,
                    minimumSize: const Size(44, 44),
                    visualDensity: VisualDensity.standard,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: const StadiumBorder(),
                  ),
                  child: const Text(
                    'Đọc Tất Cả',
                    style:
                        TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          _categoryTabs(),
          const SizedBox(height: 8),
          if (visibleFeed.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: const BoxDecoration(
                      color: KonniColors.surfaceMuted,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.notifications_none_rounded,
                      size: 30,
                      color: KonniColors.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Chưa có thông báo trong mục ${_selectedTab.label}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: KonniColors.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Khuyến mãi, biến động điểm thành viên và tin mới từ Konni Mart sẽ hiển thị tại đây.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: KonniColors.inkMuted,
                    ),
                  ),
                ],
              ),
            )
          else
            for (var i = 0; i < visibleFeed.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  indent: 72,
                  endIndent: 16,
                  color: KonniColors.border.withValues(alpha: 0.55),
                ),
              _feedRow(visibleFeed[i]),
            ],
        ],
      ),
    );
  }

  Widget _categoryTabs() {
    IconData iconFor(_NotifTab tab) => switch (tab) {
          _NotifTab.featured => Icons.thumb_up_alt_outlined,
          _NotifTab.promo => Icons.local_offer_outlined,
          _NotifTab.loyalty => Icons.workspace_premium_outlined,
          _NotifTab.store => Icons.storefront_outlined,
        };

    final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
    Widget tabItem(_NotifTab tab) {
      final selected = _selectedTab == tab;
      final unread = _unreadForTab(tab);
      return Semantics(
        button: true,
        selected: selected,
        label: '${tab.label}${unread > 0 ? ', $unread chưa đọc' : ''}',
        child: Material(
          key: Key('notif-tab-${tab.name}'),
          color: selected ? KonniColors.brandSoft : KonniColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => setState(() => _selectedTab = tab),
            borderRadius: BorderRadius.circular(14),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Badge(
                      isLabelVisible: unread > 0,
                      backgroundColor: KonniColors.brand,
                      label: tab == _NotifTab.featured
                          ? Text(
                              '${unread > 99 ? '99+' : unread}',
                              style: const TextStyle(
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            )
                          : null,
                      child: Icon(
                        iconFor(tab),
                        size: 20,
                        color: selected
                            ? KonniColors.brand
                            : KonniColors.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      tab.label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.2,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color:
                            selected ? KonniColors.brand : KonniColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (largeText) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < _NotifTab.values.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                ConstrainedBox(
                  constraints:
                      const BoxConstraints(minWidth: 108, maxWidth: 160),
                  child: tabItem(_NotifTab.values[i]),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < _NotifTab.values.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(child: tabItem(_NotifTab.values[i])),
            ],
          ],
        ),
      ),
    );
  }

  Widget _feedRow(_FeedNotifEntry entry) {
    final isUnread = !shop.readNotificationIds.contains(entry.nid);
    final isPromo = entry.promoCode.isNotEmpty;
    final saved = isPromo && shop.isVoucherSaved(entry.promoCode);
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;

    final saveButton = isPromo
        ? TextButton(
            onPressed: shop.checkoutLocked || saved
                ? null
                : () async {
                    await shop.markNotificationRead(entry.nid);
                    await shop.saveVoucher(entry.promoCode);
                    if (!mounted) return;
                    showAppToast(
                      context,
                      message:
                          'Đã lưu mã ${entry.promoCode} — tự áp khi thanh toán',
                      icon: Icons.confirmation_number_outlined,
                    );
                  },
            style: TextButton.styleFrom(
              foregroundColor: KonniColors.brand,
              backgroundColor:
                  saved ? KonniColors.surfaceMuted : KonniColors.brandSoft,
              disabledForegroundColor: KonniColors.inkMuted,
              disabledBackgroundColor: KonniColors.surfaceMuted,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              minimumSize: const Size(64, 44),
              visualDensity: VisualDensity.standard,
              shape: const StadiumBorder(),
            ),
            child: Text(
              saved ? 'Đã lưu' : 'Lưu mã',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          )
        : null;

    return Material(
      color: isUnread
          ? KonniColors.brandSoft.withValues(alpha: 0.28)
          : KonniColors.canvas,
      child: InkWell(
        onTap: () {
          shop.markNotificationRead(entry.nid);
          entry.onTap?.call();
        },
        child: Semantics(
          container: true,
          label: isUnread ? 'Thông báo chưa đọc' : null,
          child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Konni3dBadge(kind: entry.iconKind, size: 44, radius: 12),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (isUnread)
                          Container(
                            width: 6.5,
                            height: 6.5,
                            margin: const EdgeInsets.only(right: 6),
                            decoration: const BoxDecoration(
                              color: KonniColors.brand,
                              shape: BoxShape.circle,
                            ),
                          ),
                        Expanded(
                          child: Text(
                            entry.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: KonniColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (entry.body.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        entry.body,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: KonniColors.inkSecondary,
                        ),
                      ),
                    ],
                    if (entry.timestamp.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        entry.timestamp,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: KonniColors.inkMuted,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                    if (largeText && saveButton != null) ...[
                      const SizedBox(height: 8),
                      saveButton,
                    ],
                  ],
                ),
              ),
              if (!largeText && saveButton != null) ...[
                const SizedBox(width: 8),
                saveButton,
              ],
            ],
          ),
        ),
        ),
      ),
    );
  }
}
