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
          backgroundColor: cream,
          appBar: AppBar(
            toolbarHeight: 56,
            title: const Text(
              'Thông báo',
              style: TextStyle(
                fontSize: 17.5,
                fontWeight: FontWeight.w800,
                color: inkDark,
              ),
            ),
            centerTitle: false,
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            foregroundColor: inkDark,
            flexibleSpace: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xffffffff), cream],
                ),
              ),
            ),
            actions: [
              IconButton(
                tooltip: 'Giỏ hàng',
                icon: Badge(
                  isLabelVisible: shop.count > 0,
                  backgroundColor: brand,
                  label: Text('${shop.count > 99 ? '99+' : shop.count}'),
                  child: const Icon(Icons.shopping_cart_outlined, color: inkDark),
                ),
                onPressed: () {
                  Navigator.pop(context);
                  widget.onOpenCart?.call();
                },
              ),
              const SizedBox(width: 4),
            ],
            bottom: const PreferredSize(
              preferredSize: Size.fromHeight(1),
              child: Divider(height: 1, color: sakuraBorder),
            ),
          ),
          body: SafeArea(
            top: false,
            child: RefreshIndicator(
              color: brand,
              onRefresh: _refreshAll,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 28),
                    children: [
                      _buildOrderUpdatesSection(orderEntries, orderUnread),
                      const Divider(
                        height: 8,
                        thickness: 8,
                        color: Color(0xfff4f5f7),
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

  Widget _buildOrderUpdatesSection(
    List<_OrderNotifEntry> entries,
    int orderUnread,
  ) {
    final topTwo = entries.take(2).toList();
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Flexible(
                child: Text(
                  'Cập nhật đơn hàng',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: inkDark,
                  ),
                ),
              ),
              if (orderUnread > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: brand,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '$orderUnread',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              InkWell(
                onTap: () {
                  Navigator.pop(context);
                  widget.onOpenOrders?.call(OrderGroup.all);
                },
                borderRadius: BorderRadius.circular(6),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Xem thêm',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: inkMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 17,
                        color: inkMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (topTwo.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xfff4f5f7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: sakuraBorder),
              ),
              child: const Row(
                children: [
                  Icon(Icons.local_shipping_outlined, size: 20, color: inkMuted),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Chưa có cập nhật đơn hàng mới. Đặt hàng để theo dõi trạng thái tại đây.',
                      style: TextStyle(fontSize: 12.5, color: inkMuted),
                    ),
                  ),
                ],
              ),
            )
          else
            for (var i = 0; i < topTwo.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              _orderCard(topTwo[i]),
            ],
        ],
      ),
    );
  }

  Widget _orderCard(_OrderNotifEntry entry) {
    final isUnread = !shop.readNotificationIds.contains(entry.nid);
    return Material(
      color: isUnread ? const Color(0xffffffff) : Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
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
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isUnread ? const Color(0xffe5e7eb) : sakuraBorder,
            ),
            boxShadow: konniCardShadow,
          ),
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
                              color: brand,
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
                              color: inkDark,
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
                        height: 1.38,
                        color: inkMuted,
                      ),
                    ),
                    if (entry.timestamp.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        entry.timestamp,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xff6b7280),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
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
    );
  }

  Widget _buildLatestUpdatesSection(
    List<_FeedNotifEntry> visibleFeed,
    int totalUnread,
  ) {
    return Container(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 10, 6),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Cập nhật mới nhất',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: inkDark,
                    ),
                  ),
                ),
                TextButton(
                  onPressed:
                      totalUnread > 0 ? shop.markAllNotificationsRead : null,
                  style: TextButton.styleFrom(
                    foregroundColor: brand,
                    disabledForegroundColor: const Color(0xff9ca3af),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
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
          const Divider(height: 1, color: sakuraBorder),
          if (visibleFeed.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.notifications_none_rounded,
                    size: 36,
                    color: inkMuted,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Chưa có thông báo trong mục ${_selectedTab.label}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: inkDark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Khuyến mãi, biến động điểm thành viên và tin mới từ Konni Mart sẽ hiển thị tại đây.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: inkMuted),
                  ),
                ],
              ),
            )
          else
            for (var i = 0; i < visibleFeed.length; i++) ...[
              if (i > 0)
                const Divider(
                  height: 1,
                  indent: 68,
                  endIndent: 14,
                  color: Color(0xffe5e7eb),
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

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final tab in _NotifTab.values)
            Expanded(
              child: Builder(builder: (context) {
                final selected = _selectedTab == tab;
                final unread = _unreadForTab(tab);
                return InkWell(
                  key: Key('notif-tab-${tab.name}'),
                  onTap: () => setState(() => _selectedTab = tab),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: selected ? brand : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Badge(
                          isLabelVisible: unread > 0,
                          backgroundColor: brand,
                          label: tab == _NotifTab.featured
                              ? Text('${unread > 99 ? '99+' : unread}')
                              : null,
                          child: Icon(
                            iconFor(tab),
                            size: 21,
                            color: selected ? brand : inkMuted,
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
                            color: selected ? brand : inkDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
        ],
      ),
    );
  }

  Widget _feedRow(_FeedNotifEntry entry) {
    final isUnread = !shop.readNotificationIds.contains(entry.nid);
    final isPromo = entry.promoCode.isNotEmpty;
    final saved = isPromo && shop.isVoucherSaved(entry.promoCode);

    return Material(
      color: isUnread ? const Color(0xffffffff) : Colors.white,
      child: InkWell(
        onTap: () {
          shop.markNotificationRead(entry.nid);
          entry.onTap?.call();
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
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
                              color: brand,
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
                              color: inkDark,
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
                          color: inkMuted,
                        ),
                      ),
                    ],
                    if (entry.timestamp.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        entry.timestamp,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xff6b7280),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (isPromo) ...[
                const SizedBox(width: 8),
                TextButton(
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
                    foregroundColor: brand,
                    backgroundColor: saved
                        ? const Color(0xfff3f4f6)
                        : const Color(0xfffef3f2),
                    disabledForegroundColor: inkMuted,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  child: Text(
                    saved ? 'Đã lưu' : 'Lưu mã',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
