// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'api.dart';
import 'catalog.dart' show ProductImage, ProductPage;
import 'chat_page.dart' show openShopChat;
import 'member_screens.dart' show showPhoneAuthSheet;
import 'motion_ui.dart';
import 'purchase_ui.dart';
import 'return_refund_sheet.dart';
import 'shop.dart';
import 'order_history_ui.dart';
import 'zalo_bridge.dart';

String orderStatus(Json order) {
  final statuses = object(order['statuses']);
  final state = str(statuses['order'] ?? order['status']);
  final fulfillment = str(statuses['fulfillment']);
  return statusLabel(state == 'confirmed' &&
          fulfillment.isNotEmpty &&
          fulfillment != 'unassigned'
      ? fulfillment
      : state);
}

String orderPath(String id) => '/orders/${Uri.encodeComponent(id)}';

class PendingOrderCard extends StatelessWidget {
  const PendingOrderCard({super.key, required this.shop, this.onRecovered});

  final Shop shop;
  final ValueChanged<Json>? onRecovered;

  Future<void> _check(BuildContext context,
      {bool resend = false, bool dismiss = false}) async {
    try {
      final result = await shop.recover(resend: resend, dismiss: dismiss);
      if (orderId(result).isEmpty) return;
      final callback = onRecovered;
      if (callback != null) {
        callback(result);
      } else if (context.mounted) {
        await Navigator.of(context).push<void>(MaterialPageRoute(
            builder: (_) => OrderReceiptPage(shop: shop, order: result)));
      }
    } on ApiError {
      // The card renders the result from Shop.
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: shop,
        builder: (context, _) {
          if (shop.pending == null && shop.unavailablePending == null) {
            return const SizedBox.shrink();
          }
          final status = shop.recoveryError;
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: PurchasePanel(
                color: purchaseTint,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        shop.cleanupWarning != null
                            ? 'Đơn đã được ghi nhận'
                            : 'Đang kiểm tra đơn đã gửi',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    Semantics(
                        liveRegion: true,
                        child: Text(shop.ordering
                            ? 'Đang kết nối với cửa hàng…'
                            : shop.cleanupWarning ??
                                status?.message ??
                                shop.unavailablePending ??
                                'Giỏ hàng được giữ trong lúc xác minh kết quả.')),
                    if (shop.pending != null)
                      Wrap(spacing: 8, children: [
                        OutlinedButton(
                            onPressed:
                                shop.ordering ? null : () => _check(context),
                            child: const Text('Kiểm tra trạng thái')),
                        if (shop.cleanupWarning == null &&
                            status?.code == 'MISSING')
                          FilledButton(
                              onPressed: shop.ordering
                                  ? null
                                  : () => _check(context, resend: true),
                              child: const Text('Gửi lại cùng mã')),
                        if (shop.cleanupWarning == null &&
                            status?.code == 'REJECTED')
                          TextButton(
                              onPressed: shop.ordering
                                  ? null
                                  : () => _check(context, dismiss: true),
                              child: const Text('Quay lại giỏ')),
                      ]),
                  ],
                )),
          );
        },
      );
}

class OrderReceiptPage extends StatefulWidget {
  const OrderReceiptPage({super.key, required this.shop, required this.order});

  final Shop shop;
  final Json order;

  @override
  State<OrderReceiptPage> createState() => _OrderReceiptPageState();
}

class _OrderReceiptPageState extends State<OrderReceiptPage> {
  bool _showDetails = false;

  Shop get shop => widget.shop;
  Json get order => widget.order;

  @override
  Widget build(BuildContext context) {
    final id = orderId(order);
    final recipient = object(order['recipient']);
    final pickup = order['fulfillmentMethod'] == 'counter_pickup';
    final agreed = object(object(order['amounts'])['agreed'])['payableVnd'];
    final amount = agreed is num ? agreed.toInt() : orderAmount(order);
    final lines = rows(order['lines'] ?? order['items']);
    final paymentMethod = str(order['paymentMethod']).toLowerCase();
    final isBankTransfer = paymentMethod == 'bank_transfer' ||
        paymentMethod == 'vietqr' ||
        paymentMethod == 'vietqr_sepay';
    final isOnlinePayment = isBankTransfer ||
        paymentMethod == 'credit_card' ||
        paymentMethod == 'momo' ||
        paymentMethod == 'zalopay';
    final supportPhone = shop.catalog?.supportPhone ?? '0906 50 01 04';
    const bgBand = Color(0xfff4f5f7);
    const hairline = Color(0xffe5e7eb);
    const charcoal = Color(0xff111827);
    const subText = Color(0xff6b7280);

    final paymentLabel = switch (paymentMethod) {
      'bank_transfer' || 'vietqr' || 'vietqr_sepay' => 'VietQR',
      'credit_card' => 'Thẻ tín dụng',
      'momo' => 'MoMo',
      'zalopay' => 'ZaloPay',
      'cash' => 'Tiền mặt',
      _ => 'COD',
    };
    final recipientLine = [recipient['name'], recipient['phone']]
        .map(str)
        .where((s) => s.isNotEmpty)
        .join(' · ');
    final recipientAddress = str(recipient['address']);
    const softStage = Color(0xfff6f7f8);
    const softBlush = Color(0xfffff2f4);

    if (!_showDetails) {
      final etaLine = orderWindow(order).isNotEmpty
          ? orderWindow(order)
          : (pickup
              ? 'Cửa hàng sẽ báo ngay khi đơn sẵn sàng tại quầy.'
              : 'Đơn hàng sẽ sớm được chuẩn bị và giao tận nơi.');

      return Scaffold(
        backgroundColor: softStage,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment(0, -0.1),
              colors: [softBlush, Colors.white, softStage],
              stops: [0.0, 0.42, 1.0],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  children: [
                    // Clean top utility bar aligned on the 18px card rail
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                      child: SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Semantics(
                              button: true,
                              label: 'Về trang chủ',
                              child: Tooltip(
                                message: 'Về trang chủ',
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: () {
                                    shop.goHomeTab();
                                    Navigator.of(context)
                                        .popUntil((r) => r.isFirst);
                                  },
                                  child: SizedBox(
                                    width: 44,
                                    height: 44,
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Colors.white,
                                          border: Border.all(color: hairline),
                                        ),
                                        child: const Icon(
                                          Icons.close_rounded,
                                          size: 19,
                                          color: charcoal,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () =>
                                  setState(() => _showDetails = true),
                              icon: const Icon(
                                Icons.receipt_long_rounded,
                                size: 16,
                                color: charcoal,
                              ),
                              label: Text(
                                isOnlinePayment && amount > 0
                                    ? 'Quét QR & Biên lai'
                                    : 'Xem biên lai',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: charcoal,
                                ),
                              ),
                              style: TextButton.styleFrom(
                                backgroundColor: Colors.white,
                                side: const BorderSide(color: hairline),
                                shape: const StadiumBorder(),
                                minimumSize: const Size(44, 40),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Vertically balanced hero + receipt ticket card
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) =>
                            SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: (constraints.maxHeight - 36)
                                  .clamp(0.0, double.infinity),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                            PendingOrderCard(shop: shop),
                            KonniSakuraBurst(
                              autoPlay: true,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const SizedBox(height: 6),
                                  const KonniAnimatedCheckmark(
                                    size: 76,
                                    color: KonniColors.success,
                                  ),
                                  const SizedBox(height: 8),
                                  const KonniStaggerIn(
                                    index: 1,
                                    stepMs: 140,
                                    baseMs: 520,
                                    offsetY: 14,
                                    child: Text(
                                      'Đã gửi đơn',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 25,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.4,
                                        color: charcoal,
                                        height: 1.2,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  KonniStaggerIn(
                                    index: 2,
                                    stepMs: 140,
                                    baseMs: 520,
                                    offsetY: 10,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: KonniColors.successSoft,
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(
                                          color: KonniColors.success
                                              .withValues(alpha: 0.22),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 6,
                                            height: 6,
                                            decoration: const BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: KonniColors.success,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              orderStatus(order),
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w600,
                                                color: KonniColors.success,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  KonniStaggerIn(
                                    index: 3,
                                    stepMs: 140,
                                    baseMs: 520,
                                    offsetY: 10,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12),
                                      child: Text(
                                        etaLine,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          height: 1.45,
                                          color: subText,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 22),
                            // Unified white receipt ticket card
                            KonniStaggerIn(
                              key: const ValueKey('receipt-summary-card'),
                              index: 1,
                              stepMs: 580,
                              baseMs: 560,
                              offsetY: 26,
                              scaleFrom: 0.96,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: hairline),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          charcoal.withValues(alpha: 0.04),
                                      blurRadius: 18,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    // Order code + payment chip
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 14, 16, 12),
                                      child: Wrap(
                                        alignment:
                                            WrapAlignment.spaceBetween,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: [
                                          InkWell(
                                            onTap: () =>
                                                copyOrderCode(context, id),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      vertical: 4),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      'Mã đơn #$id',
                                                      style: const TextStyle(
                                                        fontSize: 13.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: charcoal,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  const Icon(
                                                    Icons.copy_rounded,
                                                    size: 14,
                                                    color: subText,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 9, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: KonniColors.surfaceMuted,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              paymentLabel,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                                color:
                                                    KonniColors.inkSecondary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    // Subtle dashed ticket divider
                                    const Padding(
                                      padding: EdgeInsets.symmetric(
                                          horizontal: 16),
                                      child: Divider(height: 1, color: hairline),
                                    ),
                                    // Quantity & total amount
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 14, 16, 14),
                                      child: Wrap(
                                        alignment:
                                            WrapAlignment.spaceBetween,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        spacing: 12,
                                        runSpacing: 4,
                                        children: [
                                          Text(
                                            '${lines.length} sản phẩm',
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w500,
                                              color: subText,
                                            ),
                                          ),
                                          Text(
                                            vnd(amount),
                                            style: KonniText.price(
                                              fontSize: 19,
                                              color: charcoal,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (recipientLine.isNotEmpty ||
                                        recipientAddress.isNotEmpty ||
                                        pickup) ...[
                                      const Padding(
                                        padding: EdgeInsets.symmetric(
                                            horizontal: 16),
                                        child:
                                            Divider(height: 1, color: hairline),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                            16, 12, 16, 14),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Container(
                                              width: 30,
                                              height: 30,
                                              decoration: BoxDecoration(
                                                color: KonniColors.surfaceMuted,
                                                borderRadius:
                                                    BorderRadius.circular(9),
                                              ),
                                              child: Icon(
                                                pickup
                                                    ? Icons.storefront_rounded
                                                    : Icons
                                                        .location_on_outlined,
                                                size: 16,
                                                color:
                                                    KonniColors.inkSecondary,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    pickup
                                                        ? 'Nhận tại cửa hàng'
                                                        : (recipientLine
                                                                .isNotEmpty
                                                            ? recipientLine
                                                            : 'Giao hàng tận nơi'),
                                                    style: const TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: charcoal,
                                                    ),
                                                  ),
                                                  if (recipientAddress
                                                      .isNotEmpty) ...[
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      recipientAddress,
                                                      style: const TextStyle(
                                                        fontSize: 12.5,
                                                        height: 1.4,
                                                        color: subText,
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                    // Mathematically centered 3-column progress track
                                    Container(
                                      padding: const EdgeInsets.fromLTRB(
                                          12, 13, 12, 13),
                                      decoration: const BoxDecoration(
                                        color: KonniColors.surfaceSubtle,
                                        borderRadius: BorderRadius.vertical(
                                          bottom: Radius.circular(19),
                                        ),
                                        border: Border(
                                          top: BorderSide(color: hairline),
                                        ),
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Expanded(
                                            child: _ReceiptStepColumn(
                                              label: 'Đã gửi',
                                              done: true,
                                              isFirst: true,
                                              isLast: false,
                                            ),
                                          ),
                                          const Expanded(
                                            child: _ReceiptStepColumn(
                                              label: 'Soạn hàng',
                                              done: false,
                                              isFirst: false,
                                              isLast: false,
                                            ),
                                          ),
                                          Expanded(
                                            child: _ReceiptStepColumn(
                                              label: pickup
                                                  ? 'Chờ nhận'
                                                  : 'Giao hàng',
                                              done: false,
                                              isFirst: false,
                                              isLast: true,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (isOnlinePayment && amount > 0) ...[
                              const SizedBox(height: 12),
                              KonniStaggerIn(
                                index: 2,
                                stepMs: 420,
                                baseMs: 540,
                                offsetY: 18,
                                scaleFrom: 0.98,
                                child: Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: KonniColors.brandSoft,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                        color: KonniColors.brandBorder),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      const Text(
                                        'Hoàn tất thanh toán trực tuyến',
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: charcoal,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      const Text(
                                        'Mở mã QR / hướng dẫn chuyển khoản để cửa hàng ưu tiên giữ hàng và soạn đơn ngay.',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          height: 1.4,
                                          color: subText,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      FilledButton.icon(
                                        onPressed: () => setState(
                                            () => _showDetails = true),
                                        style: FilledButton.styleFrom(
                                          backgroundColor: KonniColors.brand,
                                          foregroundColor: Colors.white,
                                          minimumSize: const Size(0, 44),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                        ),
                                        icon: const Icon(
                                            Icons.qr_code_scanner_rounded,
                                            size: 18),
                                        label: const Text(
                                          'Quét mã thanh toán ngay',
                                          style: TextStyle(
                                              fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                        ),
                      ),
                    // Crisp thumb-zone bottom action dock
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        border: Border(top: BorderSide(color: hairline)),
                      ),
                      child: KonniStaggerIn(
                        key: const ValueKey('receipt-actions-row'),
                        index: 1,
                        stepMs: 700,
                        baseMs: 520,
                        offsetY: 20,
                        scaleFrom: 0.99,
                        child: Builder(
                          builder: (context) {
                            final stack = MediaQuery.textScalerOf(context)
                                        .scale(14) >
                                    21 ||
                                MediaQuery.sizeOf(context).width < 340;
                            final trackBtn = FilledButton(
                              onPressed: () => Navigator.of(context)
                                  .push<void>(MaterialPageRoute(
                                builder: (_) => OrderDetailPage(
                                  shop: shop,
                                  id: id,
                                  initial: order,
                                ),
                              )),
                              style: FilledButton.styleFrom(
                                elevation: 0,
                                backgroundColor: KonniColors.brand,
                                foregroundColor: Colors.white,
                                minimumSize: const Size(0, 48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text(
                                'Theo dõi đơn',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            );
                            final backBtn = OutlinedButton(
                              onPressed: () {
                                shop.goHomeTab();
                                Navigator.of(context)
                                    .popUntil((r) => r.isFirst);
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: charcoal,
                                backgroundColor: Colors.white,
                                side: const BorderSide(
                                    color: KonniColors.borderStrong),
                                minimumSize: const Size(0, 48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text(
                                'Tiếp tục mua sắm',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            );
                            if (stack) {
                              return Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: [
                                  trackBtn,
                                  const SizedBox(height: 8),
                                  backBtn,
                                ],
                              );
                            }
                            return Row(
                              children: [
                                Expanded(child: backBtn),
                                const SizedBox(width: 10),
                                Expanded(child: trackBtn),
                              ],
                            );
                          },
                        ),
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

    return Scaffold(
      backgroundColor: bgBand,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Quay lại',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => setState(() => _showDetails = false),
        ),
        title: const Text('Chi tiết biên lai',
            style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                color: charcoal)),
        backgroundColor: Colors.white,
        foregroundColor: charcoal,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: hairline),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 28),
            children: [
              PendingOrderCard(shop: shop),
              KonniSakuraBurst(
                autoPlay: true,
                subtle: true,
                child: Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(bottom: BorderSide(color: hairline)),
                  ),
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                  child: Column(
                    children: [
                      TweenAnimationBuilder<double>(
                        tween: Tween<double>(
                          begin: MediaQuery.disableAnimationsOf(context)
                              ? 1.0
                              : 0.45,
                          end: 1.0,
                        ),
                        duration: const Duration(milliseconds: 850),
                        curve: Curves.elasticOut,
                        builder: (_, s, child) =>
                            Transform.scale(scale: s, child: child),
                        child: Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: KonniColors.successSoft,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color:
                                  KonniColors.success.withValues(alpha: 0.28),
                              width: 1.5,
                            ),
                          ),
                          child: const Icon(Icons.check_rounded,
                              size: 28, color: KonniColors.success),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const DuoFadeSlideIn(
                        offsetY: 10,
                        child: Text(
                          'Đã gửi đơn',
                          style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                            color: charcoal,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      DuoFadeSlideIn(
                        offsetY: 8,
                        child: Text(
                          orderStatus(order),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13.5,
                            height: 1.35,
                            fontWeight: FontWeight.w600,
                            color: KonniColors.success,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      InkWell(
                        onTap: () => copyOrderCode(context, id),
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: KonniColors.surfaceMuted,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: hairline),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  'Mã đơn $id',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: charcoal,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(Icons.copy_outlined,
                                  size: 15, color: subText),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 11),
                        decoration: BoxDecoration(
                          color: KonniColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: hairline),
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            Text(
                              '${lines.length} sản phẩm · $paymentLabel',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: subText,
                              ),
                            ),
                            Text(
                              vnd(amount),
                              style: KonniText.price(
                                fontSize: 15.5,
                                color: charcoal,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      pickup ? 'Nhận tại quầy' : 'Thông tin giao hàng',
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: subText),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      [recipient['name'], recipient['phone']]
                          .map(str)
                          .where((s) => s.isNotEmpty)
                          .join(' · '),
                      style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: charcoal),
                    ),
                    if (str(recipient['address']).isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        str(recipient['address']),
                        style: const TextStyle(
                            fontSize: 13, height: 1.4, color: subText),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      orderWindow(order).isNotEmpty
                          ? orderWindow(order)
                          : (pickup
                              ? 'Theo dõi đơn để biết khi nào hàng sẵn sàng.'
                              : 'Cửa hàng sẽ xác nhận giờ giao sớm nhất.'),
                      style: const TextStyle(fontSize: 12.5, color: subText),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (lines.isNotEmpty) ...[
                      Text(
                        'Sản phẩm đã đặt (${lines.length})',
                        style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: subText),
                      ),
                      const SizedBox(height: 10),
                      for (var i = 0; i < lines.length; i++) ...[
                        if (i > 0) const Divider(height: 18, color: hairline),
                        _confirmLine(lines[i]),
                      ],
                      const Divider(height: 20, color: hairline),
                    ],
                    _OrderAmount(
                      isBankTransfer ||
                              paymentMethod == 'credit_card' ||
                              paymentMethod == 'momo' ||
                              paymentMethod == 'zalopay'
                          ? 'Thanh toán trực tuyến dự kiến'
                          : 'Thanh toán khi nhận hàng (COD)',
                      amount,
                      highlight: true,
                    ),
                  ],
                ),
              ),
              if (isBankTransfer && amount > 0) ...[
                const SizedBox(height: 8),
                _VietQrPaymentCard(
                  orderId: id,
                  amount: amount,
                  order: order,
                  shop: shop,
                ),
              ],
              if (paymentMethod == 'credit_card' && amount > 0) ...[
                const SizedBox(height: 8),
                _CreditCardPaymentCard(
                  orderId: id,
                  amount: amount,
                  shop: shop,
                ),
              ],
              if (paymentMethod == 'momo' && amount > 0) ...[
                const SizedBox(height: 8),
                _MoMoPaymentCard(
                  orderId: id,
                  amount: amount,
                  shop: shop,
                ),
              ],
              if (paymentMethod == 'zalopay' && amount > 0) ...[
                const SizedBox(height: 8),
                _ZaloPayPaymentCard(
                  orderId: id,
                  amount: amount,
                  shop: shop,
                ),
              ],
              const SizedBox(height: 8),
              Material(
                color: Colors.white,
                child: Column(
                  children: [
                    ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 2),
                      leading: const Icon(Icons.phone_outlined,
                          size: 20, color: charcoal),
                      title: Text('Cần đổi địa chỉ / giờ giao? $supportPhone',
                          style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: charcoal)),
                      trailing: const Text('Sao chép',
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: brand)),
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
                    if (!shop.isMemberSignedIn) ...[
                      const Divider(
                          height: 1, indent: 50, endIndent: 16, color: hairline),
                      ListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 2),
                        leading: const Icon(Icons.workspace_premium_outlined,
                            size: 20, color: brand),
                        title: const Text(
                          'Đăng nhập thành viên để lưu lịch sử đơn & tích điểm',
                          style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: charcoal),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded,
                            size: 19, color: subText),
                        onTap: () => showPhoneAuthSheet(context, shop),
                      ),
                    ],
                    if (shop.memberCustomer?['zaloFollowedOa'] != true) ...[
                      const Divider(
                          height: 1, indent: 50, endIndent: 16, color: hairline),
                      ListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 2),
                        leading: const Icon(Icons.notifications_active_outlined,
                            size: 20, color: Color(0xff0068ff)),
                        title: const Text(
                          'Quan tâm Zalo OA nhận thông báo đơn hàng',
                          style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: charcoal),
                        ),
                        trailing: const Text('Quan tâm',
                            style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xff0068ff))),
                        onTap: () async {
                          final oaId = str(shop.catalog?.zaloMiniApp['oaId']);
                          if (oaId.isNotEmpty && isZaloMiniAppRuntime()) {
                            final res = await followZaloOfficialAccount(oaId);
                            if (res.ok) {
                              final followRes = await shop.markZaloOaFollowed();
                              final pts = integer(followRes['pointsAwarded']);
                              if (context.mounted) {
                                showAppToast(
                                  context,
                                  message: pts > 0
                                      ? 'Đã quan tâm Zalo OA! +$pts điểm thưởng đã vào tài khoản.'
                                      : 'Đã quan tâm Zalo OA Konni Mart!',
                                  icon: Icons.check_circle_rounded,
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
                            showAppToast(
                              context,
                              message: oaId.isNotEmpty
                                  ? 'Đang mở Zalo OA Konni Mart (đã sao chép Zalo $cleanPhone)'
                                  : 'Đã sao chép Zalo OA Konni Mart $cleanPhone',
                              icon: Icons.chat_outlined,
                              iconColor: const Color(0xff0068ff),
                            );
                          }
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: hairline)),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: LayoutBuilder(builder: (context, constraints) {
              final stack = MediaQuery.textScalerOf(context).scale(14) > 21 ||
                  constraints.maxWidth < 310;
              final backBtn = OutlinedButton(
                onPressed: () {
                  shop.goHomeTab();
                  Navigator.of(context).popUntil((r) => r.isFirst);
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: charcoal,
                  side: const BorderSide(color: Color(0xffe5e7eb)),
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('Tiếp tục mua sắm',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              );
              final trackBtn = FilledButton(
                onPressed: () =>
                    Navigator.of(context).push<void>(MaterialPageRoute(
                  builder: (_) =>
                      OrderDetailPage(shop: shop, id: id, initial: order),
                )),
                style: FilledButton.styleFrom(
                  elevation: 0,
                  backgroundColor: brand,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('Theo dõi đơn',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              );
              if (stack) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    trackBtn,
                    const SizedBox(height: 8),
                    backBtn,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: backBtn),
                  const SizedBox(width: 10),
                  Expanded(child: trackBtn),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _confirmLine(Json line) {
    final agreed = object(line['agreed']);
    final qty = line['quantity'] ?? agreed['qty'];
    final total = agreed['lineTotalVnd'] ?? line['lineTotalVnd'];
    final name = str(line['name'] ?? line['productName'] ?? 'Sản phẩm');
    final sub = [
      str(line['unit'] ?? line['saleMode']),
      if (qty != null) '× $qty',
    ].where((s) => s.isNotEmpty).join(' · ');
    return Row(
      children: [
        _OrderThumbnail(line),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xff111827))),
              if (sub.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(sub,
                    style: const TextStyle(
                        fontSize: 12, color: Color(0xff6b7280))),
              ],
            ],
          ),
        ),
        if (total is num) ...[
          const SizedBox(width: 8),
          Text(vnd(total.toInt()),
              style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xff111827))),
        ],
      ],
    );
  }
}

class _ReceiptStepColumn extends StatelessWidget {
  const _ReceiptStepColumn({
    required this.label,
    required this.done,
    required this.isFirst,
    required this.isLast,
  });

  final String label;
  final bool done;
  final bool isFirst;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final lineColor = done ? KonniColors.success : KonniColors.borderStrong;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Container(
                height: 1.5,
                color: isFirst ? Colors.transparent : lineColor,
              ),
            ),
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? KonniColors.success : Colors.white,
                border: Border.all(
                  color: done ? KonniColors.success : KonniColors.borderStrong,
                  width: 1.5,
                ),
              ),
              child: done
                  ? const Icon(Icons.check_rounded,
                      size: 11, color: Colors.white)
                  : null,
            ),
            Expanded(
              child: Container(
                height: 1.5,
                color: isLast ? Colors.transparent : KonniColors.borderStrong,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            label,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.25,
              fontWeight: done ? FontWeight.w700 : FontWeight.w500,
              color: done ? KonniColors.ink : KonniColors.inkMuted,
            ),
          ),
        ),
      ],
    );
  }
}

Future<void> copyOrderCode(BuildContext context, String id) async {
  await Clipboard.setData(ClipboardData(text: id));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Đã sao chép mã đơn')),
    );
  }
}

class _OrderAmount extends StatelessWidget {
  const _OrderAmount(this.label, this.amount, {this.highlight = false});
  final String label;
  final int amount;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final largeText = MediaQuery.textScalerOf(context).scale(14) >= 19;
    final labelWidget = Text(label, style: theme.textTheme.bodyMedium);
    final valueWidget = Text(
      vnd(amount),
      textAlign: largeText ? TextAlign.left : TextAlign.right,
      style: theme.textTheme.titleSmall?.copyWith(
        color: highlight ? brand : null,
        fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: largeText
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                labelWidget,
                const SizedBox(height: 2),
                valueWidget,
              ],
            )
          : Row(children: [
              Expanded(child: labelWidget),
              const SizedBox(width: 12),
              valueWidget,
            ]),
    );
  }
}

String orderWindow(Json order) {
  final delivery = object(order['delivery']);
  final start =
      DateTime.tryParse(str(delivery['startsAt'] ?? order['scheduledStartAt']));
  final end =
      DateTime.tryParse(str(delivery['endsAt'] ?? order['scheduledEndAt']));
  if (start == null || end == null) return '';
  final vnStart = start.toUtc().add(const Duration(hours: 7));
  final vnEnd = end.toUtc().add(const Duration(hours: 7));
  String hour(DateTime time) => time.toIso8601String().substring(11, 16);
  return '${vnStart.day}/${vnStart.month} · ${hour(vnStart)} – ${hour(vnEnd)}';
}

class OrdersPage extends StatefulWidget {
  const OrdersPage({
    super.key,
    required this.shop,
    this.browse,
    this.requestedFilter,
  });
  final Shop shop;
  final VoidCallback? browse;
  final ValueNotifier<({int seq, OrderGroup group})?>? requestedFilter;
  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  late Future<List<Json>> orders;
  Future<List<Json>>? _inflight;
  int _generation = 0, _visibleCount = 20;
  String? _owner, _opening;
  String _memberId = '';
  String latestOrder = '', query = '';
  final search = TextEditingController();
  Timer? _searchTimer;
  OrderGroup filter = OrderGroup.all;
  @override
  void initState() {
    super.initState();
    filter = widget.requestedFilter?.value?.group ?? OrderGroup.all;
    orders = _request();
    latestOrder = orderId(widget.shop.lastOrder ?? {});
    _memberId = str(widget.shop.memberCustomer?['id']);
    widget.shop.addListener(_onShopChange);
    widget.requestedFilter?.addListener(_onFilterRequested);
  }

  void _onFilterRequested() {
    final req = widget.requestedFilter?.value;
    if (!mounted || req == null) return;
    setState(() {
      filter = req.group;
      _visibleCount = 20;
    });
    unawaited(_reload());
  }

  Future<List<Json>> _request() => _inflight ??= _fetch();
  Future<List<Json>> _fetch() async {
    final generation = ++_generation;
    try {
      await widget.shop.api.prepareSession();
      final owner = widget.shop.api.currentSessionFingerprint;
      _owner = owner;
      final result = await widget.shop.api.orders();
      if (generation != _generation ||
          owner != widget.shop.api.currentSessionFingerprint)
        throw const ApiError(
            'Phiên mua hàng đã thay đổi. Hãy tải lại đơn hàng.',
            code: 'SESSION_CHANGED');
      return result;
    } finally {
      if (generation == _generation) _inflight = null;
    }
  }

  void _onShopChange() {
    if (!mounted) return;
    final nextMemberId = str(widget.shop.memberCustomer?['id']);
    if ((_owner != null && _owner != widget.shop.api.currentSessionFingerprint) ||
        nextMemberId != _memberId) {
      _memberId = nextMemberId;
      _generation++;
      _inflight = null;
      setState(() {
        orders = _request();
      });
      return;
    }
    final latest = orderId(widget.shop.lastOrder ?? {});
    if (latest.isNotEmpty && latest != latestOrder) {
      latestOrder = latest;
      unawaited(_reload());
    }
  }

  Future<void> _reload() async {
    if (!mounted) return;
    final next = _request();
    setState(() {
      orders = next;
    });
    try {
      await next;
    } catch (_) {}
  }

  @override
  void dispose() {
    _generation++;
    widget.requestedFilter?.removeListener(_onFilterRequested);
    widget.shop.removeListener(_onShopChange);
    search.dispose();
    _searchTimer?.cancel();
    super.dispose();
  }

  void _clear() {
    _searchTimer?.cancel();
    search.clear();
    setState(() {
      query = '';
      filter = OrderGroup.all;
      _visibleCount = 20;
    });
  }

  Future<void> _open(Json order, {String? action}) async {
    if (_opening != null) return;
    final id = orderId(order);
    if (id.isEmpty || id.startsWith('LOCAL-')) return;
    setState(() => _opening = id);
    try {
      await Navigator.of(context).push<void>(MaterialPageRoute(
          builder: (_) => OrderDetailPage(
              shop: widget.shop,
              id: id,
              initial: order,
              initialAction: action)));
    } finally {
      if (mounted) {
        setState(() => _opening = null);
        await _reload();
      }
    }
  }

  void _browse() {
    final callback = widget.browse;
    if (callback != null)
      callback();
    else
      Navigator.of(context).popUntil((r) => r.isFirst);
  }

  bool _matchesOrderQuery(Json order) {
    if (query.isEmpty) return true;
    if (orderId(order).toUpperCase().contains(query)) return true;
    final items = rows(order['lines'] ?? order['items']);
    for (final item in items) {
      final name = str(item['name'] ?? item['productName'] ?? item['product_name_snapshot']).toUpperCase();
      if (name.contains(query)) return true;
    }
    return false;
  }

  Future<void> _openStatusFilterSheet() async {
    final chosen = await showModalBottomSheet<OrderGroup>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: KonniColors.borderStrong,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Lọc theo trạng thái đơn',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: KonniColors.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    constraints:
                        const BoxConstraints(minWidth: 44, minHeight: 44),
                    onPressed: () => Navigator.pop(c),
                    icon: const Icon(Icons.close_rounded,
                        color: KonniColors.inkMuted),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Divider(height: 1, color: KonniColors.border),
              const SizedBox(height: 6),
              for (final option in OrderGroup.values)
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  tileColor: filter == option ? KonniColors.brandSoft : null,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  leading: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: filter == option
                          ? Colors.white
                          : KonniColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      orderGroupIcon(option),
                      size: 18,
                      color: filter == option
                          ? KonniColors.brand
                          : KonniColors.inkSecondary,
                    ),
                  ),
                  title: Text(
                    option.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight:
                          filter == option ? FontWeight.w700 : FontWeight.w500,
                      color: filter == option
                          ? KonniColors.brand
                          : KonniColors.ink,
                    ),
                  ),
                  trailing: filter == option
                      ? const Icon(Icons.check_circle_rounded,
                          size: 20, color: KonniColors.brand)
                      : null,
                  onTap: () => Navigator.pop(c, option),
                ),
            ],
          ),
        ),
      ),
    );
    if (chosen != null && mounted) {
      setState(() {
        filter = chosen;
        _visibleCount = 20;
      });
    }
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
      color: KonniColors.surfaceStage,
      child: FutureBuilder<List<Json>>(
          future: orders,
          builder: (context, snapshot) {
            final sameOwner = _owner == null ||
                _owner == widget.shop.api.currentSessionFingerprint;
            final loading =
                snapshot.connectionState != ConnectionState.done || !sameOwner;
            final all =
                sameOwner ? (snapshot.data ?? const <Json>[]) : const <Json>[];
            final visible = all
                .where((o) => filter.matches(o) && _matchesOrderQuery(o))
                .toList();
            final failed = snapshot.hasError && !loading;
            final hasFilter = filter != OrderGroup.all;
            return Column(children: [
              Material(
                color: Colors.white,
                child: Column(
                  children: [
                    OrderHistoryHeader(shop: widget.shop),
                    SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Row(children: [
                          for (final option in OrderGroup.values)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () => setState(() {
                                    filter = option;
                                    _visibleCount = 20;
                                  }),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    constraints: const BoxConstraints(
                                        minWidth: 74, minHeight: 48),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 11, vertical: 9),
                                    decoration: BoxDecoration(
                                      color: filter == option
                                          ? KonniColors.brand
                                          : KonniColors.surfaceStage,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: filter == option
                                            ? KonniColors.brand
                                            : KonniColors.border,
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          orderGroupIcon(option),
                                          size: 19,
                                          color: filter == option
                                              ? Colors.white
                                              : KonniColors.inkSecondary,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          option.label,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: filter == option
                                                ? FontWeight.w700
                                                : FontWeight.w600,
                                            color: filter == option
                                                ? Colors.white
                                                : KonniColors.ink,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ])),
                    Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                  controller: search,
                                  onChanged: (v) {
                                    _searchTimer?.cancel();
                                    _searchTimer = Timer(
                                        const Duration(milliseconds: 180), () {
                                      if (mounted)
                                        setState(() {
                                          query = v.trim().toUpperCase();
                                          _visibleCount = 20;
                                        });
                                    });
                                  },
                                  decoration: InputDecoration(
                                      hintText: 'Tìm mã đơn hàng, sản phẩm...',
                                      hintStyle: const TextStyle(
                                          fontSize: 13.5,
                                          color: KonniColors.inkSubtle),
                                      prefixIconConstraints:
                                          const BoxConstraints(
                                              minWidth: 42, minHeight: 36),
                                      prefixIcon: const Icon(
                                          Icons.search_rounded,
                                          size: 20,
                                          color: KonniColors.inkMuted),
                                      suffixIcon: search.text.isEmpty
                                          ? null
                                          : IconButton(
                                              tooltip: 'Xóa tìm kiếm',
                                              constraints:
                                                  const BoxConstraints(
                                                      minWidth: 44,
                                                      minHeight: 44),
                                              onPressed: _clear,
                                              icon: const Icon(
                                                  Icons.close_rounded,
                                                  size: 18,
                                                  color: KonniColors.inkMuted)),
                                      filled: true,
                                      fillColor: KonniColors.surfaceStage,
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                              vertical: 13, horizontal: 14),
                                      enabledBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          borderSide: const BorderSide(
                                              color: KonniColors.border)),
                                      focusedBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          borderSide: const BorderSide(
                                              color: KonniColors.ink,
                                              width: 1.3)),
                                      border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(12)))),
                            ),
                            const SizedBox(width: 8),
                            Tooltip(
                              message: 'Lọc trạng thái đơn hàng',
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: _openStatusFilterSheet,
                                  borderRadius: BorderRadius.circular(12),
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Container(
                                        width: 46,
                                        height: 46,
                                        decoration: BoxDecoration(
                                          color: hasFilter
                                              ? KonniColors.brand
                                              : KonniColors.surfaceStage,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: hasFilter
                                                ? KonniColors.brand
                                                : KonniColors.border,
                                          ),
                                        ),
                                        child: Icon(
                                          Icons.tune_rounded,
                                          color: hasFilter
                                              ? Colors.white
                                              : KonniColors.ink,
                                          size: 20,
                                        ),
                                      ),
                                      if (hasFilter)
                                        Positioned(
                                          top: 7,
                                          right: 7,
                                          child: Container(
                                            width: 7,
                                            height: 7,
                                            decoration: const BoxDecoration(
                                              color: Colors.white,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        )),
                    const Divider(height: 1, color: KonniColors.border),
                  ],
                ),
              ),
              Expanded(
                  child: RefreshIndicator(
                      onRefresh: _reload,
                      child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 98),
                          children: [
                            PendingOrderCard(shop: widget.shop),
                            if (loading)
                              const KonniShimmer(
                                baseColor: Color(0xfffde8e7),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    OrderHistorySkeleton(),
                                    OrderHistorySkeleton(),
                                  ],
                                ),
                              )
                            else if (failed)
                              PurchaseEmpty('Chưa tải được đơn hàng.',
                                  icon: Icons.cloud_off_outlined,
                                  message: snapshot.error is ApiError
                                      ? (snapshot.error as ApiError).message
                                      : 'Kết nối chưa ổn định. Vui lòng thử lại.',
                                  action: OutlinedButton(
                                      onPressed: _reload,
                                      child: const Text('Tải lại đơn hàng')))
                            else if (visible.isEmpty)
                              OrderHistoryEmpty(
                                  isFiltered: filter != OrderGroup.all,
                                  isSearch: query.isNotEmpty,
                                  onAction: filter != OrderGroup.all ||
                                          query.isNotEmpty
                                      ? _clear
                                      : _browse)
                            else ...[
                              for (final order in visible.take(_visibleCount))
                                OrderHistoryCard(
                                    key: ValueKey(orderId(order)),
                                    order: order,
                                    shop: widget.shop,
                                    busy: _opening != null,
                                    onDetail: () => _open(order),
                                    onCancel: orderGroup(order) ==
                                                OrderGroup.pending &&
                                            orderCanCancel(order)
                                        ? () => _open(order, action: 'cancel')
                                        : null,
                                    onTrack:
                                        orderGroup(order) == OrderGroup.shipping
                                            ? () => _open(order)
                                            : null,
                                    onRebuy: [
                                              OrderGroup.delivered,
                                              OrderGroup.cancelled
                                            ].contains(orderGroup(order)) &&
                                            !widget.shop.checkoutLocked
                                        ? () => _open(order, action: 'rebuy')
                                        : null,
                                    onReview: orderGroup(order) ==
                                            OrderGroup.delivered
                                        ? () => _open(order, action: 'review')
                                        : null),
                              if (visible.length > _visibleCount)
                                TextButton(
                                    onPressed: () =>
                                        setState(() => _visibleCount += 20),
                                    child: const Text('Xem thêm đơn')),
                            ],
                          ]))),
            ]);
          }));
}

class _OrderThumbnail extends StatelessWidget {
  const _OrderThumbnail(this.line);
  final Json line;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 42,
          height: 42,
          child: ProductImage(src: str(line['image'] ?? line['imageUrl'])),
        ),
      );
}

String orderDate(Object? value) {
  final date =
      DateTime.tryParse(str(value))?.toUtc().add(const Duration(hours: 7));
  if (date == null) return '';
  return '${date.day}/${date.month} · ${date.toIso8601String().substring(11, 16)}';
}

class OrderDetailPage extends StatefulWidget {
  const OrderDetailPage(
      {super.key,
      required this.shop,
      required this.id,
      this.initial,
      this.initialAction});
  final Shop shop;
  final String id;
  final Json? initial;
  final String? initialAction;
  @override
  State<OrderDetailPage> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends State<OrderDetailPage>
    with WidgetsBindingObserver {
  Json? order;
  Timer? _poll;
  bool _refreshing = false;
  Json? support;
  bool loading = true;
  bool busy = false;
  String? error;
  String? supportError;
  StoreApi get api => widget.shop.api;
  String get path => orderPath(widget.id);

  @override
  void initState() {
    super.initState();
    order = widget.initial;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initialize());
    _poll =
        Timer.periodic(const Duration(seconds: 20), (_) => _refreshVisible());
  }

  Future<void> _initialize() async {
    await _reload();
    if (!mounted || error != null || order == null) return;
    switch (widget.initialAction) {
      case 'cancel':
        await _cancelOrder();
      case 'rebuy':
        if (orderIsClosed(order!)) await _rebuy();
      case 'review':
        if (orderIsClosed(order!) &&
            object(order!['statuses'])['order'] != 'cancelled')
          await _startReview();
    }
  }

  Future<void> _cancelOrder() async {
    if (busy || order == null || !orderCanCancel(order!)) return;
    final fulfillment = str(object(order!['statuses'])['fulfillment']);
    final immediate = fulfillment.isEmpty || fulfillment == 'unassigned';
    final reason =
        await _ask(immediate ? 'Hủy đơn hàng' : 'Yêu cầu hủy đơn', 'Lý do hủy');
    if (reason != null && mounted) await _post('cancel', {'reason': reason});
  }

  Future<void> _startReview() async {
    final lines = rows(order?['lines'] ?? order?['items'])
        .where((l) => str(l['productId']).isNotEmpty)
        .toList();
    if (lines.isEmpty) return;
    final selected = lines.length == 1
        ? lines.single
        : await showModalBottomSheet<Json>(
            context: context,
            builder: (c) => SafeArea(
                    child: ListView(shrinkWrap: true, children: [
                  const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Chọn sản phẩm để đánh giá',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w700))),
                  for (final line in lines)
                    ListTile(
                        title: Text(_lineName(line)),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.pop(c, line))
                ])));
    if (selected != null && mounted) await _review(selected);
  }

  void _refreshVisible() {
    if (!mounted ||
        busy ||
        ModalRoute.of(context)?.isCurrent != true ||
        orderIsClosed(order ?? {})) return;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle == null || lifecycle == AppLifecycleState.resumed) {
      unawaited(_reload(includeSupport: false));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshVisible();
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _reload({bool includeSupport = true}) async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final result = object(await api.request(path, buyer: true));
      if (mounted)
        setState(() {
          order = object(result['order'] ?? result);
          support = order;
          loading = false;
          error = null;
        });
    } catch (cause) {
      if (mounted)
        setState(() {
          error = cause.toString();
          loading = false;
        });
    } finally {
      _refreshing = false;
    }
    if (!includeSupport || !mounted) return;
    try {
      final result = object(await api.request('$path/support', buyer: true));
      if (mounted)
        setState(() {
          support = result;
          supportError = null;
        });
    } catch (cause) {
      if (mounted) setState(() => supportError = cause.toString());
    }
  }

  Future<void> _act(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (cause) {
      if (mounted) setState(() => error = cause.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<String?> _ask(String title, String label, {int minLength = 2}) =>
      showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => _OrderReasonSheet(
          orderId: widget.id,
          title: title,
          label: label,
          minLength: minLength,
        ),
      );

  Future<Json?> _showSupportSheet() => showModalBottomSheet<Json>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => _OrderSupportSheet(
          orderId: widget.id,
          supportPhone: widget.shop.catalog?.supportPhone ?? '0906 50 01 04',
        ),
      );

  Future<void> _post(String endpoint, Json payload) => _act(() async {
        try {
          final result = object(await api.request('$path/$endpoint',
              body: payload, key: requestKey(), buyer: true));
          if (mounted && orderId(result) == widget.id) {
            setState(() => order = result);
          }
          await _reload();
        } on ApiError catch (cause) {
          if (cause.status == 409 ||
              cause.code == 'NETWORK_ERROR' ||
              cause.code == 'TIMEOUT') {
            await _reload();
          }
          rethrow;
        }
      });

  Future<void> _confirmReceipt() async {
    final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('Xác nhận đã nhận hàng'),
              content:
                  const Text('Xác nhận sau khi bạn đã nhận và kiểm tra đơn.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Quay lại')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Xác nhận')),
              ],
            ));
    if (accepted == true && mounted) await _post('confirm-receipt', {});
  }

  Future<void> _rebuy() => _act(() async {
        final result = object(
            await api.request('$path/rebuy-preview', body: {}, buyer: true));
        final lines = rows(result['lines']);
        if (!mounted) return;
        final accepted = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
                  title: const Text('Mua lại sản phẩm'),
                  content: SizedBox(
                      width: 360,
                      child: SingleChildScrollView(
                          child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (lines.isEmpty)
                            const Text('Không có sản phẩm để mua lại.'),
                          for (final line in lines)
                            ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(str(line['name'])),
                                subtitle: Text(
                                    'Cần ${line['requestedQty'] ?? line['quantity'] ?? 0} · Còn ${line['availableStock'] ?? 0}'),
                                trailing: Text(
                                    vnd(integer(line['currentPriceVnd'])))),
                        ],
                      ))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Đóng')),
                    if (lines.isNotEmpty)
                      FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Thêm món còn hàng')),
                  ],
                ));
        if (accepted != true) return;
        final count = await widget.shop.addRebuy(lines);
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(
            count > 0
                ? 'Đã thêm $count phần vào giỏ.'
                : 'Không có món đủ tồn để thêm.',
          )));
      });

  String _lineName(Json line) {
    final name = str(line['name'] ?? line['productName']);
    if (name.isNotEmpty) return name;
    return widget.shop.product(str(line['productId']))?.name ??
        str(line['productId']);
  }

  Future<void> _return(Json line) async {
    final currentOrder = order;
    if (currentOrder == null) return;
    final result = await showOrderReturnSheet(
      context,
      shop: widget.shop,
      order: currentOrder,
      line: line,
    );
    if (result != null && mounted) await _post('returns', result);
  }

  Future<void> _review(Json line) async {
    final variantLabel = str(
      line['variantLabel'] ?? line['variant_label'] ?? line['unit'],
    ).trim();
    final body = await showDialog<Json>(
      context: context,
      builder: (_) => _ReviewProductDialog(
        productId: line['productId'],
        productName: _lineName(line),
        variantLabel: variantLabel,
      ),
    );
    if (body == null || !mounted) return;
    await _post('reviews', body);
    if (mounted && error == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã gửi đánh giá. Chờ cửa hàng duyệt hiển thị.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = order;
    final statuses = object(data?['statuses']);
    final orderState = str(statuses['order'] ?? data?['status']);
    final fulfillment = str(statuses['fulfillment']);
    final done = orderState == 'completed' || fulfillment == 'delivered';
    final canConfirmReceipt =
        orderState == 'confirmed' && fulfillment == 'delivered';
    final canCancel = orderCanCancel(data ?? {});
    final immediateCancel = fulfillment == 'unassigned' || fulfillment.isEmpty;
    final lines = rows(data?['lines'] ?? data?['items']);
    final confirmedRecipient = object(data?['recipient'] ?? data?['customer']);
    final amounts = object(data?['amounts']);
    final agreed = object(amounts['agreed']);
    final fulfilled = object(amounts['fulfilled']);
    final settlement = object(amounts['settlement']);
    final showActual = fulfilled['payableVnd'] != null &&
        fulfillment != 'unassigned' &&
        orderState != 'cancelled';
    final pendingConfirmations = rows(data?['pendingConfirmations'] ??
            data?['confirmations'] ??
            data?['customerConfirmations'])
        .where((proposal) => ['pending', 'open', 'awaiting_customer']
            .contains(proposal['status']));
    final tickets = rows(support?['tickets']);
    final returns = rows(support?['returns']);
    const bgBand = Color(0xfff4f5f7);
    const hairline = Color(0xffe5e7eb);
    const charcoal = Color(0xff111827);
    const subText = Color(0xff6b7280);
    final supportPhone = widget.shop.catalog?.supportPhone ?? '0906 50 01 04';

    return Scaffold(
      backgroundColor: bgBand,
      appBar: AppBar(
        title: const Text('Chi tiết đơn hàng',
            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: hairline),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: RefreshIndicator(
            color: brand,
            onRefresh: _reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                if (loading)
                  const LinearProgressIndicator(
                      value: 0.5,
                      minHeight: 2,
                      color: brand,
                      backgroundColor: sakuraBorder),
                if (error != null) ...[
                  Container(
                    color: Colors.white,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                            child: Text(error!,
                                style: const TextStyle(
                                    fontSize: 13.5, color: brand))),
                        TextButton(
                            onPressed: _reload, child: const Text('Thử lại')),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (data != null) ...[
                  _tracking(data),
                  for (final proposal in pendingConfirmations) ...[
                    const SizedBox(height: 8),
                    _confirmation(proposal),
                  ],
                  if (confirmedRecipient.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      color: Colors.white,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text('Thông tin nhận hàng',
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: subText)),
                          const SizedBox(height: 8),
                          Text(
                            [
                              confirmedRecipient['name'],
                              confirmedRecipient['phone']
                            ]
                                .map(str)
                                .where((text) => text.isNotEmpty)
                                .join(' · '),
                            style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: charcoal),
                          ),
                          if (str(confirmedRecipient['address']).isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              str(confirmedRecipient['address']),
                              style: const TextStyle(
                                  fontSize: 13, height: 1.4, color: subText),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (lines.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Material(
                      color: Colors.white,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                            child: Text(
                              'Món trong đơn (${lines.length})',
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: subText),
                            ),
                          ),
                          for (var i = 0; i < lines.length; i++) ...[
                            if (i > 0)
                              const Divider(
                                  height: 1,
                                  indent: 16,
                                  endIndent: 16,
                                  color: hairline),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 12),
                              child: _orderLine(lines[i],
                                  done: done, showActual: showActual),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Container(
                    color: Colors.white,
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
                            const Text('Thanh toán',
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: subText)),
                            if (statuses['payment'] != null)
                              Text(
                                statusLabel(statuses['payment']),
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: subText),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (agreed['payableVnd'] != null)
                          _OrderAmount(
                              'Tổng lúc đặt', integer(agreed['payableVnd'])),
                        if (showActual)
                          _OrderAmount(
                            done ||
                                    ['packed', 'out_for_delivery']
                                        .contains(fulfillment)
                                ? 'Tổng theo hàng thực giao'
                                : 'Tổng sau điều chỉnh',
                            integer(fulfilled['payableVnd']),
                          ),
                        if (settlement.isNotEmpty) ...[
                          _OrderAmount('Đã thu', integer(settlement['paidVnd'])),
                          if (integer(settlement['refundedVnd']) > 0)
                            _OrderAmount(
                                'Đã hoàn', integer(settlement['refundedVnd'])),
                        ],
                        if (settlement['collectMoreDueVnd'] != null &&
                            !done &&
                            orderState != 'cancelled') ...[
                          const Divider(height: 18, color: hairline),
                          _OrderAmount('COD còn phải trả',
                              integer(settlement['collectMoreDueVnd']),
                              highlight: true),
                        ],
                        if (integer(settlement['refundDueVnd']) > 0) ...[
                          const Divider(height: 18, color: hairline),
                          _OrderAmount('Số tiền chờ hoàn',
                              integer(settlement['refundDueVnd']),
                              highlight: true),
                        ],
                        if (agreed.isEmpty)
                          _OrderAmount('Tổng tiền', orderAmount(data),
                              highlight: true),
                      ],
                    ),
                  ),
                  if (supportError != null ||
                      tickets.isNotEmpty ||
                      returns.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Material(
                      color: Colors.white,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text('Hỗ trợ và đổi trả',
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: subText)),
                            if (supportError != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(supportError!,
                                    style: const TextStyle(fontSize: 13)),
                              ),
                            for (final ticket in tickets)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                    str(ticket['subject'] ?? ticket['id']),
                                    style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w500)),
                                subtitle: Text(statusLabel(ticket['status']),
                                    style: const TextStyle(
                                        fontSize: 12, color: subText)),
                              ),
                            for (final returned in returns)
                              OrderReturnStatusCard(returned: returned),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Material(
                    color: Colors.white,
                    child: ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 2),
                      leading: const Icon(Icons.phone_outlined,
                          size: 20, color: charcoal),
                      title: Text('Hotline cửa hàng · $supportPhone',
                          style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: charcoal)),
                      trailing: const Text('Sao chép',
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: brand)),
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
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: data == null
          ? null
          : Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: hairline)),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x0a111827),
                    blurRadius: 12,
                    offset: Offset(0, -3),
                  ),
                ],
              ),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: busy
                            ? null
                            : () async {
                                final payload = await _showSupportSheet();
                                if (payload != null && mounted) {
                                  await _post('tickets', payload);
                                }
                              },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: charcoal,
                          side: const BorderSide(color: Color(0xffe5e7eb)),
                          minimumSize: const Size(0, 46),
                          visualDensity: VisualDensity.standard,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('Cần hỗ trợ',
                            style: TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600)),
                      ),
                      if (canCancel)
                        OutlinedButton(
                          onPressed: busy ? null : _cancelOrder,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: charcoal,
                            side: const BorderSide(color: Color(0xffe5e7eb)),
                            minimumSize: const Size(0, 46),
                            visualDensity: VisualDensity.standard,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          child: Text(
                            immediateCancel ? 'Hủy đơn' : 'Yêu cầu hủy',
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                      if (canConfirmReceipt)
                        FilledButton(
                          onPressed: busy ? null : _confirmReceipt,
                          style: FilledButton.styleFrom(
                            elevation: 0,
                            backgroundColor: brand,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 46),
                            visualDensity: VisualDensity.standard,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text('Đã nhận hàng',
                              style: TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w600)),
                        ),
                      FilledButton(
                        onPressed: busy ? null : _rebuy,
                        style: FilledButton.styleFrom(
                          elevation: 0,
                          backgroundColor: (done || orderState == 'cancelled')
                              ? brand
                              : const Color(0xfffef3f2),
                          foregroundColor: (done || orderState == 'cancelled')
                              ? Colors.white
                              : brand,
                          side: (done || orderState == 'cancelled')
                              ? BorderSide.none
                              : const BorderSide(color: Color(0xffe5e7eb)),
                          minimumSize: const Size(0, 46),
                          visualDensity: VisualDensity.standard,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('Mua lại',
                            style: TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _orderLine(Json line, {required bool done, required bool showActual}) {
    final details = object(line['fulfilled']);
    final agreed = object(line['agreed']);
    final qty = (showActual ? details['qty'] : null) ??
        line['quantity'] ??
        agreed['qty'];
    final total =
        (showActual ? details['lineTotalVnd'] : null) ?? agreed['lineTotalVnd'];
    final subtitle = [
      str(line['unit'] ?? line['saleMode']),
      if (qty != null) '× $qty',
      if (integer(details['actualGrams']) > 0)
        'Thực cân ${integer(details['actualGrams'])} g',
      if (details['resolution'] == 'removed') 'Đã bỏ phần thiếu',
    ].where((text) => text.isNotEmpty).join(' · ');
    final productId = str(line['productId']);
    final matchedProduct =
        productId.isEmpty ? null : widget.shop.product(productId);
    final largeText = MediaQuery.textScalerOf(context).scale(14) >= 19;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      InkWell(
        onTap: matchedProduct == null
            ? null
            : () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ProductPage(
                      shop: widget.shop,
                      product: matchedProduct,
                    ),
                  ),
                ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _OrderThumbnail(line),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                _lineName(line),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xff111827)),
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(subtitle,
                    style: const TextStyle(
                        fontSize: 12.5, color: Color(0xff6b7280))),
              ],
              if (largeText && total is num) ...[
                const SizedBox(height: 4),
                Text(
                  vnd(total.toInt()),
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Color(0xff111827)),
                ),
              ],
            ]),
          ),
          if (!largeText && total is num) ...[
            const SizedBox(width: 10),
            Text(
              vnd(total.toInt()),
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xff111827)),
            ),
          ],
        ]),
      ),
      if (done)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Wrap(spacing: 8, children: [
            if (str(line['lineId'] ?? line['id']).isNotEmpty &&
                integer(details['qty'] ?? line['quantity']) >
                    integer(object(line['refund'])['refundedQty']))
              TextButton(
                  onPressed: busy ? null : () => _return(line),
                  child: const Text('Đổi trả / hoàn tiền')),
            if (productId.isNotEmpty)
              TextButton(
                  onPressed: busy ? null : () => _review(line),
                  child: const Text('Đánh giá')),
          ]),
        ),
    ]);
  }

  Widget _tracking(Json data) {
    final states = object(data['statuses']);
    final status = str(states['order'] ?? data['status']);
    final fulfillment = str(states['fulfillment']);
    final paymentStatus = str(states['payment']).toLowerCase();
    final paymentMethod = str(data['paymentMethod']).toLowerCase();
    final isBankTransfer = paymentMethod == 'bank_transfer' ||
        paymentMethod == 'vietqr' ||
        paymentMethod == 'vietqr_sepay';
    final payableAmount = orderAmount(data);
    final pickup = data['fulfillmentMethod'] == 'counter_pickup';
    final events = rows(data['history']);
    final shipment = rows(data['shipments']).firstOrNull ??
        (object(data['shipment']).isNotEmpty ? object(data['shipment']) : null);
    final supportPhone = widget.shop.catalog?.supportPhone ?? '0906 50 01 04';
    final trackingCode = str(shipment?['trackingCode']);
    final carrier = str(shipment?['carrier']);
    final deliveryMeta = [
      pickup ? 'Nhận tại quầy' : 'Giao tận nơi',
      if (orderWindow(data).isNotEmpty) orderWindow(data),
    ].join(' · ');
    final statusNote = status == 'cancel_requested'
        ? 'Cửa hàng đang xem xét yêu cầu hủy của bạn.'
        : fulfillment == 'delivery_failed'
            ? 'Liên hệ hỗ trợ để cập nhật địa chỉ hoặc hẹn giao lại.'
            : fulfillment == 'returned_to_branch'
                ? 'Liên hệ hỗ trợ để kiểm tra tiến độ hoàn về cửa hàng.'
                : null;

    Future<void> copyTracking() async {
      await Clipboard.setData(ClipboardData(text: trackingCode));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã sao chép mã vận đơn')),
        );
      }
    }

    final footerChildren = <Widget>[
      if (status != 'cancelled')
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xfff4f5f7),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xffe5e7eb)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.icon(
                onPressed: () =>
                    openShopChat(context, widget.shop, order: data),
                icon: const Icon(Icons.support_agent_rounded, size: 18),
                label: const Text(
                  'Chat với shop về đơn này',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: brand,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 46),
                  visualDensity: VisualDensity.standard,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: supportPhone));
                        showAppToast(
                          context,
                          message: 'Đã sao chép Hotline $supportPhone',
                          icon: Icons.phone_outlined,
                        );
                      },
                      icon: const Icon(Icons.phone_outlined, size: 16),
                      label: const Text(
                        'Gọi cửa hàng',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xff111827),
                        side: const BorderSide(color: Color(0xffe5e7eb)),
                        minimumSize: const Size(0, 44),
                        visualDensity: VisualDensity.standard,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final msg =
                            'Chào Konni Mart, mình cần hỗ trợ đơn ${widget.id}';
                        Clipboard.setData(ClipboardData(text: msg));
                        showAppToast(
                          context,
                          message: 'Đã sao chép tin nhắn Zalo ($supportPhone)',
                          icon: Icons.chat_bubble_outline_rounded,
                        );
                      },
                      icon: const Icon(
                        Icons.chat_bubble_outline_rounded,
                        size: 16,
                      ),
                      label: const Text(
                        'Nhắn Zalo',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: brand,
                        side: const BorderSide(color: Color(0xffe5e7eb)),
                        minimumSize: const Size(0, 44),
                        visualDensity: VisualDensity.standard,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      if (isBankTransfer &&
          paymentStatus != 'paid' &&
          status != 'cancelled' &&
          payableAmount > 0) ...[
        const SizedBox(height: 12),
        _VietQrPaymentCard(
          orderId: widget.id,
          amount: payableAmount,
          order: data,
          shop: widget.shop,
          onCheckPaid: _reload,
        ),
      ],
      if (paymentMethod == 'momo' &&
          paymentStatus != 'paid' &&
          status != 'cancelled' &&
          payableAmount > 0) ...[
        const SizedBox(height: 12),
        _MoMoPaymentCard(
          orderId: widget.id,
          amount: payableAmount,
          shop: widget.shop,
          onCheckPaid: _reload,
        ),
      ],
      if (paymentMethod == 'credit_card' &&
          paymentStatus != 'paid' &&
          status != 'cancelled' &&
          payableAmount > 0) ...[
        const SizedBox(height: 12),
        _CreditCardPaymentCard(
          orderId: widget.id,
          amount: payableAmount,
          shop: widget.shop,
          onCheckPaid: _reload,
        ),
      ],
      if (paymentMethod == 'credit_card' &&
          paymentStatus != 'paid' &&
          status != 'cancelled' &&
          payableAmount > 0) ...[
        const SizedBox(height: 12),
        _CreditCardPaymentCard(
          orderId: widget.id,
          amount: payableAmount,
          shop: widget.shop,
          onCheckPaid: _reload,
        ),
      ],
      if (paymentMethod == 'zalopay' &&
          paymentStatus != 'paid' &&
          status != 'cancelled' &&
          payableAmount > 0) ...[
        const SizedBox(height: 12),
        _ZaloPayPaymentCard(
          orderId: widget.id,
          amount: payableAmount,
          shop: widget.shop,
          onCheckPaid: _reload,
        ),
      ],
      if (carrier.isNotEmpty || trackingCode.isNotEmpty) ...[
        const Divider(height: 20, color: Color(0xffe5e7eb)),
        if (carrier.isNotEmpty)
          Text(
            carrier,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        if (trackingCode.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: copyTracking,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Mã vận đơn · $trackingCode',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xff6b7280),
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('detail-copy-tracking-code'),
                      tooltip: 'Sao chép mã vận đơn',
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      padding: const EdgeInsets.all(10),
                      visualDensity: VisualDensity.standard,
                      icon: const Icon(Icons.copy_outlined, size: 18),
                      onPressed: copyTracking,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
      if (events.isNotEmpty) ...[
        const Divider(height: 18, color: Color(0xffe5e7eb)),
        ExpansionTile(
          shape: const Border(),
          title: const Text(
            'Lịch sử xử lý',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: Color(0xff111827),
            ),
          ),
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 10),
          children: [
            for (final event in events.reversed)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  statusLabel(event['status'] == 'confirmed' &&
                          !['', 'unassigned']
                              .contains(str(event['fulfillment']))
                      ? event['fulfillment']
                      : event['status']),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                subtitle: Text(
                  [
                    if (orderDate(event['at']).isNotEmpty)
                      orderDate(event['at']),
                    if (str(event['reason']).isNotEmpty) str(event['reason']),
                  ].join(' · '),
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xff6b7280),
                  ),
                ),
              ),
          ],
        ),
      ],
    ];

    return OrderTrackingHeroCard(
      orderId: widget.id,
      order: data,
      deliveryMeta: deliveryMeta,
      statusNote: statusNote,
      onCopyOrderCode: () => copyOrderCode(context, widget.id),
      footer: footerChildren.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: footerChildren,
            ),
    );
  }

  Widget _confirmation(Json proposal) {
    final id = str(proposal['id'] ?? proposal['confirmationId']);
    final type = str(proposal['kind'] ??
        proposal['type'] ??
        proposal['proposalType'] ??
        proposal['confirmationType']);
    final weight = type == 'weight_variance';
    final supported = weight || type == 'substitution';
    final payload = object(proposal['proposalPayload']);
    final oldPayable = proposal['previousPayableVnd'];
    final newPayable = proposal['proposedPayableVnd'];
    final canConfirm = supported &&
        oldPayable is num &&
        newPayable is num &&
        (weight
            ? integer(payload['actualGrams']) > 0
            : str(payload['proposedProductName']).isNotEmpty);
    final line = rows(order?['lines'])
        .where((row) => row['lineId'] == proposal['orderItemId'])
        .firstOrNull;
    final mustHave = line?['isMustHave'] == true;
    final expired = DateTime.tryParse(str(proposal['expiresAt']))
            ?.isBefore(DateTime.now()) ==
        true;
    return PurchasePanel(
      color: purchaseTint,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(weight ? 'Xác nhận thực cân' : 'Xác nhận món thay thế',
            style: Theme.of(context).textTheme.titleMedium),
        if (str(proposal['message']).isNotEmpty) Text(str(proposal['message'])),
        if (str(payload['originalProductName']).isNotEmpty)
          Text(str(payload['originalProductName'])),
        if (weight && integer(payload['actualGrams']) > 0)
          Text(
              'Đã đặt ${payload['orderedGrams']} g · Thực cân ${payload['actualGrams']} g'),
        if (!weight && str(payload['proposedProductName']).isNotEmpty)
          Text('Thay bằng ${payload['proposedProductName']}'),
        if (oldPayable is num && newPayable is num)
          Text(
              'Tổng tiền: ${vnd(integer(oldPayable))} → ${vnd(integer(newPayable))}'),
        if (!canConfirm)
          const Text(
              'Chưa đủ thông tin để xác nhận. Liên hệ cửa hàng để được hỗ trợ.'),
        if (expired)
          const Text('Đã hết thời hạn phản hồi.')
        else if (id.isNotEmpty && canConfirm)
          Wrap(spacing: 8, children: [
            FilledButton(
                onPressed: busy
                    ? null
                    : () => _post(
                            'confirmations/${Uri.encodeComponent(id)}/respond',
                            {
                              'decision': weight
                                  ? 'accept_weight'
                                  : 'accept_substitution',
                            }),
                child: const Text('Đồng ý')),
            OutlinedButton(
                onPressed: busy
                    ? null
                    : () => _post(
                            'confirmations/${Uri.encodeComponent(id)}/respond',
                            {
                              'decision': mustHave ? 'reject' : 'remove_item',
                            }),
                child: Text(
                    mustHave ? 'Từ chối, nhờ cửa hàng liên hệ' : 'Bỏ món')),
          ]),
      ]),
    );
  }
}

/// Dynamic 1-tap VietQR payment card (auto-filled amount & transfer note).
typedef _VietQrResolved = ({
  bool configured,
  String bankBin,
  String bankName,
  String accountNo,
  String accountName,
  String transferContent,
  String qrUrl,
});

_VietQrResolved _resolveVietQrConfig(
  Json order,
  Shop shop,
  String orderId,
  int amount,
) {
  final qrCfg = object(order['vietqr'] ?? order['bankTransfer']);
  final catalogQr = shop.catalog?.vietqr ?? const <String, dynamic>{};
  final cmsQr = object(shop.catalog?.cms['vietqr']);
  String pick(String key) {
    for (final src in [qrCfg, catalogQr, cmsQr]) {
      final v = str(src[key]).trim();
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  final bankBin = pick('bankBin');
  final bankName = pick('bankName');
  final accountNo = pick('accountNo');
  final accountName = pick('accountName');
  final prefix = pick('transferPrefix').isNotEmpty
      ? pick('transferPrefix')
      : 'KONNI';
  final paymentCode = str(order['paymentCode']).trim();
  final transferContent = pick('transferContent').isNotEmpty
      ? pick('transferContent')
      : paymentCode.isNotEmpty
          ? paymentCode
          : '$prefix${orderId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase()}';
  final configured = bankBin.isNotEmpty && accountNo.isNotEmpty;
  final rawUrl = pick('qrUrl');
  final qrUrl = !configured
      ? rawUrl
      : rawUrl.isNotEmpty
          ? rawUrl
          : 'https://qr.sepay.vn/img'
              '?acc=${Uri.encodeQueryComponent(accountNo)}'
              '&bank=${Uri.encodeQueryComponent(bankBin)}'
              '&amount=$amount'
              '&des=${Uri.encodeQueryComponent(transferContent)}'
              '&template=compact';

  return (
    configured: configured || rawUrl.isNotEmpty,
    bankBin: bankBin,
    bankName: bankName,
    accountNo: accountNo,
    accountName: accountName,
    transferContent: transferContent,
    qrUrl: qrUrl,
  );
}

class _VietQrUnconfiguredCard extends StatelessWidget {
  const _VietQrUnconfiguredCard({
    required this.supportPhone,
    this.transferContent = '',
  });

  final String supportPhone;
  final String transferContent;

  @override
  Widget build(BuildContext context) {
    final cleanPhone = supportPhone.replaceAll(RegExp(r'\s+'), '');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: KonniColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: KonniColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.account_balance_outlined,
                  size: 20,
                  color: KonniColors.inkSecondary,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Chưa cấu hình tài khoản ngân hàng tự động',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: KonniColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Vui lòng liên hệ Zalo / Hotline $supportPhone để cửa hàng gửi số tài khoản chính xác cho đơn hàng này, hoặc chọn Thanh toán sau.',
            style: const TextStyle(
              fontSize: 13,
              height: 1.45,
              color: KonniColors.inkSecondary,
            ),
          ),
          if (transferContent.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: KonniColors.surfaceStage,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: KonniColors.border),
              ),
              child: Text(
                'Nội dung tham chiếu: $transferContent',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: KonniColors.ink,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: cleanPhone));
              showAppToast(
                context,
                message: 'Đã sao chép Zalo / Hotline $cleanPhone',
                icon: Icons.copy_rounded,
              );
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: KonniColors.ink,
              side: const BorderSide(color: KonniColors.borderStrong),
              minimumSize: const Size(0, 44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: Text('Sao chép Zalo / Hotline $supportPhone'),
          ),
        ],
      ),
    );
  }
}

class _VietQrPaymentCard extends StatelessWidget {
  const _VietQrPaymentCard({
    required this.orderId,
    required this.amount,
    required this.order,
    required this.shop,
    this.onCheckPaid,
  });

  final String orderId;
  final int amount;
  final Json order;
  final Shop shop;
  final Future<void> Function()? onCheckPaid;

  @override
  Widget build(BuildContext context) {
    final qr = _resolveVietQrConfig(order, shop, orderId, amount);
    final supportPhone = shop.catalog?.supportPhone ?? '0906 50 01 04';

    if (!qr.configured) {
      return Material(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: _VietQrUnconfiguredCard(
            supportPhone: supportPhone,
            transferContent: qr.transferContent,
          ),
        ),
      );
    }

    final addInfo = qr.transferContent;
    final qrUrl = qr.qrUrl;
    final accountName = qr.accountName;
    final accountNo = qr.accountNo;

    return Material(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: KonniColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: KonniColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.qr_code_2_rounded, size: 18, color: brand),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Thanh toán VietQR 1 chạm',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xff111827),
                      ),
                    ),
                  ),
                  Text(
                    'Tự điền số tiền',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xff16794f),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 192,
                  height: 192,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xffe5e7eb)),
                  ),
                  child: ProductImage(src: qrUrl, fit: BoxFit.contain),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Số tiền: ${vnd(amount)} · Nội dung: $addInfo',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xff111827),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Chủ TK: $accountName · STK: $accountNo',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11.5, color: Color(0xff6b7280)),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: qrUrl));
                        showDialog<void>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Mã VietQR thanh toán'),
                            content: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 240,
                                  height: 240,
                                  child: ProductImage(
                                      src: qrUrl, fit: BoxFit.contain),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Chụp màn hình hoặc lưu ảnh QR này để quét bằng app ngân hàng.\nSố tiền: ${vnd(amount)}\nNội dung: $addInfo',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ],
                            ),
                            actions: [
                              FilledButton(
                                onPressed: () => Navigator.pop(ctx),
                                style: FilledButton.styleFrom(
                                    backgroundColor: brand),
                                child: const Text('Đóng'),
                              ),
                            ],
                          ),
                        );
                      },
                      icon: const Icon(Icons.download_outlined, size: 15),
                      label: const Text('Lưu mã QR',
                          style: TextStyle(fontSize: 12)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xff111827),
                        side: const BorderSide(color: Color(0xffe5e7eb)),
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: addInfo));
                        showAppToast(
                          context,
                          message:
                              'Đã sao chép nội dung "$addInfo" — mở app ngân hàng để quét QR',
                          icon: Icons.account_balance_outlined,
                        );
                      },
                      icon: const Icon(Icons.account_balance_outlined, size: 15),
                      label: const Text('Mở app ngân hàng',
                          style: TextStyle(fontSize: 12)),
                      style: FilledButton.styleFrom(
                        backgroundColor: brand,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                ],
              ),
              if (onCheckPaid != null) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () async {
                    await onCheckPaid!();
                    if (context.mounted) {
                      showAppToast(
                        context,
                        message: 'Đã kiểm tra trạng thái thanh toán đơn $orderId',
                        icon: Icons.refresh_rounded,
                      );
                    }
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Tôi đã chuyển khoản — Kiểm tra ngay'),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xff16794f),
                    textStyle: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700),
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

/// MoMo Payment Card (calls POST /orders/:id/momo-create for real Gateway v2 or quick-transfer).
class _MoMoPaymentCard extends StatefulWidget {
  const _MoMoPaymentCard({
    required this.orderId,
    required this.amount,
    required this.shop,
    this.onCheckPaid,
  });

  final String orderId;
  final int amount;
  final Shop shop;
  final Future<void> Function()? onCheckPaid;

  @override
  State<_MoMoPaymentCard> createState() => _MoMoPaymentCardState();
}

class _MoMoPaymentCardState extends State<_MoMoPaymentCard> {
  static const _momoPink = Color(0xffa50064);
  Json? _session;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_createSession());
  }

  Future<void> _createSession() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = object(await widget.shop.api.request(
        '/orders/${Uri.encodeComponent(widget.orderId)}/momo-create',
        buyer: true,
        body: const {},
      ));
      if (mounted) {
        setState(() {
          _session = res;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Đang dùng thông tin chuyển nhanh MoMo.';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _session ?? const <String, dynamic>{};
    final mode = str(s['mode']);
    final payUrl = str(s['payUrl']).isNotEmpty ? str(s['payUrl']) : str(s['deeplink']);
    final momoPhone = str(s['momoPhone']).isNotEmpty ? str(s['momoPhone']) : '0906500104';
    final transferContent = str(s['transferContent']).isNotEmpty
        ? str(s['transferContent'])
        : 'KONNI${widget.orderId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase()}';

    return Material(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xfffef3f2),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xfff1cde0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: _momoPink,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'M',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Thanh toán qua Ví MoMo',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xff111827),
                      ),
                    ),
                  ),
                  Text(
                    mode == 'momo_api' ? 'Cổng MoMo' : 'Chuyển nhanh',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _momoPink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: LinearProgressIndicator(
                      minHeight: 2, color: _momoPink),
                )
              else ...[
                Text(
                  'Số tiền: ${vnd(widget.amount)} · Nội dung: $transferContent',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xff111827),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  mode == 'momo_api'
                      ? 'Bấm nút bên dưới để sao chép liên kết thanh toán MoMo (tự xác nhận IPN).'
                      : 'SĐT Ví MoMo: $momoPhone · KONNI MART',
                  style: const TextStyle(fontSize: 12, color: Color(0xff6b7280)),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 4),
                  Text(_error!,
                      style: const TextStyle(
                          fontSize: 11.5, color: Color(0xff6b7280))),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(
                              ClipboardData(text: transferContent));
                          showAppToast(
                            context,
                            message: 'Đã sao chép nội dung $transferContent',
                            icon: Icons.copy_rounded,
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 15),
                        label: const Text('Copy nội dung',
                            style: TextStyle(fontSize: 12)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _momoPink,
                          side: const BorderSide(color: Color(0xffe9b5d1)),
                          minimumSize: const Size(0, 36),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          final target =
                              payUrl.isNotEmpty ? payUrl : momoPhone;
                          Clipboard.setData(ClipboardData(text: target));
                          showAppToast(
                            context,
                            message: mode == 'momo_api'
                                ? 'Đã sao chép link thanh toán MoMo — mở trình duyệt/app MoMo'
                                : 'Đã sao chép SĐT MoMo $momoPhone — mở app MoMo để chuyển',
                            icon: Icons.account_balance_wallet_outlined,
                            iconColor: _momoPink,
                          );
                        },
                        icon: const Icon(
                            Icons.account_balance_wallet_outlined,
                            size: 15),
                        label: const Text('Mở Ví MoMo',
                            style: TextStyle(fontSize: 12)),
                        style: FilledButton.styleFrom(
                          backgroundColor: _momoPink,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          minimumSize: const Size(0, 36),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                  ],
                ),
                if (widget.onCheckPaid != null) ...[
                  const SizedBox(height: 6),
                  TextButton.icon(
                    onPressed: () async {
                      await widget.onCheckPaid!();
                      if (context.mounted) {
                        showAppToast(
                          context,
                          message:
                              'Đã kiểm tra trạng thái thanh toán MoMo đơn ${widget.orderId}',
                          icon: Icons.refresh_rounded,
                        );
                      }
                    },
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Tôi đã thanh toán MoMo — Kiểm tra ngay'),
                    style: TextButton.styleFrom(
                      foregroundColor: _momoPink,
                      textStyle: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// ZaloPay Payment Card (calls POST /orders/:id/zalopay-create for real OpenAPI v2 or quick-transfer).
class _ZaloPayPaymentCard extends StatefulWidget {
  const _ZaloPayPaymentCard({
    required this.orderId,
    required this.amount,
    required this.shop,
    this.onCheckPaid,
  });

  final String orderId;
  final int amount;
  final Shop shop;
  final Future<void> Function()? onCheckPaid;

  @override
  State<_ZaloPayPaymentCard> createState() => _ZaloPayPaymentCardState();
}

class _ZaloPayPaymentCardState extends State<_ZaloPayPaymentCard> {
  static const _zlpBlue = Color(0xff0068ff);
  Json? _session;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_createSession());
  }

  Future<void> _createSession() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.shop.api.createZaloPaySession(widget.orderId);
      if (mounted) {
        setState(() {
          _session = res;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Đang dùng thông tin chuyển nhanh ZaloPay.';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _session ?? const <String, dynamic>{};
    final mode = str(s['mode']);
    final orderUrl = str(s['orderUrl']);
    final catalogZlpPhone =
        str(widget.shop.catalog?.paymentConfig['zalopayPhone']);
    final zlpPhone = str(s['zalopayPhone']).isNotEmpty
        ? str(s['zalopayPhone'])
        : catalogZlpPhone.isNotEmpty
            ? catalogZlpPhone
            : '0906500104';
    final transferContent = str(s['transferContent']).isNotEmpty
        ? str(s['transferContent'])
        : 'KONNI${widget.orderId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase()}';

    return Material(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xfff0f6ff),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xffbfdbfe)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: _zlpBlue,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'Z',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Thanh toán qua Ví ZaloPay',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xff111827),
                      ),
                    ),
                  ),
                  Text(
                    mode == 'zalopay_api' ? 'Cổng ZaloPay' : 'Chuyển nhanh',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _zlpBlue,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: LinearProgressIndicator(
                      minHeight: 2, color: _zlpBlue),
                )
              else ...[
                Text(
                  'Số tiền: ${vnd(widget.amount)} · Nội dung: $transferContent',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xff111827),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  mode == 'zalopay_api'
                      ? 'Bấm nút bên dưới để mở cổng thanh toán ZaloPay (tự động xác nhận).'
                      : 'SĐT Ví ZaloPay: $zlpPhone · KONNI MART',
                  style: const TextStyle(fontSize: 12, color: Color(0xff6b7280)),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 4),
                  Text(_error!,
                      style: const TextStyle(
                          fontSize: 11.5, color: Color(0xff6b7280))),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(
                              ClipboardData(text: transferContent));
                          showAppToast(
                            context,
                            message: 'Đã sao chép nội dung $transferContent',
                            icon: Icons.copy_rounded,
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 15),
                        label: const Text('Copy nội dung',
                            style: TextStyle(fontSize: 12)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _zlpBlue,
                          side: const BorderSide(color: Color(0xff93c5fd)),
                          minimumSize: const Size(0, 36),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          if (orderUrl.isNotEmpty) {
                            openExternalUrl(orderUrl);
                          }
                          final target =
                              orderUrl.isNotEmpty ? orderUrl : zlpPhone;
                          Clipboard.setData(ClipboardData(text: target));
                          showAppToast(
                            context,
                            message: mode == 'zalopay_api'
                                ? 'Đang mở cổng ZaloPay (đã sao chép link dự phòng)'
                                : 'Đã sao chép SĐT ZaloPay $zlpPhone — mở ZaloPay để chuyển',
                            icon: Icons.account_balance_wallet_outlined,
                            iconColor: _zlpBlue,
                          );
                        },
                        icon: const Icon(
                            Icons.account_balance_wallet_outlined,
                            size: 15),
                        label: const Text('Mở ZaloPay',
                            style: TextStyle(fontSize: 12)),
                        style: FilledButton.styleFrom(
                          backgroundColor: _zlpBlue,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          minimumSize: const Size(0, 36),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                  ],
                ),
                if (widget.onCheckPaid != null) ...[
                  const SizedBox(height: 6),
                  TextButton.icon(
                    onPressed: () async {
                      await widget.onCheckPaid!();
                      if (context.mounted) {
                        showAppToast(
                          context,
                          message:
                              'Đã kiểm tra trạng thái thanh toán ZaloPay đơn ${widget.orderId}',
                          icon: Icons.refresh_rounded,
                        );
                      }
                    },
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label:
                        const Text('Tôi đã thanh toán ZaloPay — Kiểm tra ngay'),
                    style: TextButton.styleFrom(
                      foregroundColor: _zlpBlue,
                      textStyle: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Credit/Debit card payment card (Visa, Mastercard, JCB) with gateway or POS fallback.
class _CreditCardPaymentCard extends StatefulWidget {
  const _CreditCardPaymentCard({
    required this.orderId,
    required this.amount,
    required this.shop,
    this.onCheckPaid,
  });

  final String orderId;
  final int amount;
  final Shop shop;
  final Future<void> Function()? onCheckPaid;

  @override
  State<_CreditCardPaymentCard> createState() => _CreditCardPaymentCardState();
}

class _CreditCardPaymentCardState extends State<_CreditCardPaymentCard> {
  Json? _session;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_initSession());
  }

  Future<void> _initSession() async {
    setState(() => _loading = true);
    try {
      final res = await widget.shop.api.createCreditCardSession(widget.orderId);
      if (mounted) {
        setState(() {
          _session = res;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mode = str(_session?['mode']);
    final orderUrl = str(_session?['orderUrl']);
    final transferContent = str(_session?['transferContent']).isNotEmpty
        ? str(_session?['transferContent'])
        : 'KONNI ${widget.orderId}';
    final note = str(_session?['note']).isNotEmpty
        ? str(_session?['note'])
        : 'Hỗ trợ Visa, Mastercard, JCB. Cửa hàng sẽ liên hệ xác nhận quẹt thẻ POS hoặc gửi link thanh toán bảo mật.';

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: KonniColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: KonniColors.brandSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.credit_card_rounded,
                      size: 20, color: KonniColors.brand),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Thẻ tín dụng / Ghi nợ',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: KonniColors.ink,
                        ),
                      ),
                      Text(
                        'Visa · Mastercard · JCB',
                        style: TextStyle(
                          fontSize: 12,
                          color: KonniColors.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: KonniColors.surfaceStage,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Số tiền thanh toán',
                      style: TextStyle(fontSize: 12.5, color: KonniColors.inkMuted),
                    ),
                    Text(
                      vnd(widget.amount),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: KonniColors.ink,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                note,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: KonniColors.inkSecondary,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: transferContent));
                        showAppToast(
                          context,
                          message: 'Đã sao chép mã đơn $transferContent',
                          icon: Icons.copy_rounded,
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: const Text('Copy mã đơn'),
                    ),
                  ),
                  if (mode == 'card_gateway' && orderUrl.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => openExternalUrl(orderUrl),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          backgroundColor: KonniColors.brand,
                        ),
                        icon: const Icon(Icons.lock_outline_rounded, size: 16),
                        label: const Text('Thanh toán thẻ'),
                      ),
                    ),
                  ],
                ],
              ),
              if (widget.onCheckPaid != null) ...[
                const SizedBox(height: 6),
                TextButton.icon(
                  onPressed: () async {
                    await widget.onCheckPaid!();
                    if (context.mounted) {
                      showAppToast(
                        context,
                        message:
                            'Đã kiểm tra trạng thái thanh toán đơn ${widget.orderId}',
                        icon: Icons.refresh_rounded,
                      );
                    }
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Kiểm tra trạng thái thanh toán'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// Shopee-style dedicated full-screen payment page for SePay VietQR, MoMo & ZaloPay.
/// Auto-polls order payment status every 4 seconds and transitions to OrderReceiptPage on paid.
class OrderPaymentPage extends StatefulWidget {
  const OrderPaymentPage({
    super.key,
    required this.shop,
    required this.order,
  });

  final Shop shop;
  final Json order;

  @override
  State<OrderPaymentPage> createState() => _OrderPaymentPageState();
}

class _OrderPaymentPageState extends State<OrderPaymentPage> {
  Timer? _pollTimer;
  Timer? _countdownTimer;
  late Duration _remaining = _initialRemaining(widget.order);
  bool _checking = false;
  late Json _order = widget.order;

  static const _defaultWindow = Duration(minutes: 15);

  static Duration _initialRemaining(Json order) {
    final exp = DateTime.tryParse(str(order['expiresAt']));
    if (exp == null) return _defaultWindow;
    final diff = exp.difference(DateTime.now());
    if (diff.isNegative) return Duration.zero;
    return diff > const Duration(hours: 2) ? _defaultWindow : diff;
  }

  String get _id => orderId(_order);
  String get _method => str(_order['paymentMethod']).toLowerCase();
  bool get _isMoMo => _method == 'momo';
  bool get _isZaloPay => _method == 'zalopay';
  bool get _isCreditCard => _method == 'credit_card';
  int get _amount {
    final agreed = object(object(_order['amounts'])['agreed'])['payableVnd'];
    return agreed is num ? agreed.toInt() : orderAmount(_order);
  }

  @override
  void initState() {
    super.initState();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_remaining.inSeconds > 0) {
        setState(() => _remaining -= const Duration(seconds: 1));
      }
    });
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      unawaited(_checkStatus(silent: true));
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkStatus({bool silent = false}) async {
    if (_checking || !mounted) return;
    if (!silent) setState(() => _checking = true);
    try {
      final result = object(
        await widget.shop.api.request(orderPath(_id), buyer: true),
      );
      if (!mounted) return;
      final latest = object(result['order'] ?? result);
      final payStatus = str(object(latest['statuses'])['payment']).toLowerCase();
      if (payStatus == 'paid') {
        _pollTimer?.cancel();
        _countdownTimer?.cancel();
        showAppToast(
          context,
          message: 'Đã nhận thanh toán thành công cho đơn $_id!',
          icon: Icons.check_circle_rounded,
        );
        Navigator.of(context).pushReplacement<void, void>(
          MaterialPageRoute(
            builder: (_) => OrderReceiptPage(shop: widget.shop, order: latest),
          ),
        );
        return;
      }
      setState(() => _order = latest);
      if (!silent) {
        showAppToast(
          context,
          message: 'Chưa ghi nhận giao dịch mới — hệ thống sẽ tự kiểm tra tiếp.',
          icon: Icons.schedule_rounded,
          iconColor: brand,
        );
      }
    } catch (_) {
      if (!silent && mounted) {
        showAppToast(
          context,
          message: 'Chưa kiểm tra được trạng thái. Vui lòng thử lại.',
          icon: Icons.error_outline_rounded,
          iconColor: brand,
        );
      }
    } finally {
      if (!silent && mounted) setState(() => _checking = false);
    }
  }

  String get _countdownText {
    final m = _remaining.inMinutes.toString().padLeft(2, '0');
    final s = (_remaining.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final qr = _resolveVietQrConfig(_order, widget.shop, _id, _amount);
    final supportPhone = widget.shop.catalog?.supportPhone ?? '0906 50 01 04';
    final progressRatio =
        (_remaining.inSeconds / _defaultWindow.inSeconds).clamp(0.0, 1.0);
    final copyAllText = [
      if (qr.bankName.isNotEmpty) 'Ngân hàng: ${qr.bankName}',
      if (qr.accountNo.isNotEmpty) 'Số TK: ${qr.accountNo}',
      if (qr.accountName.isNotEmpty) 'Chủ TK: ${qr.accountName}',
      'Số tiền: $_amount',
      'Nội dung CK: ${qr.transferContent}',
    ].join('\n');

    return Scaffold(
      backgroundColor: KonniColors.surfaceStage,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: KonniColors.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          _isZaloPay
              ? 'Thanh toán Ví ZaloPay'
              : _isMoMo
                  ? 'Thanh toán Ví MoMo'
                  : 'Thanh toán chuyển khoản',
          style: const TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
            color: KonniColors.ink,
          ),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: KonniColors.border),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Column(
            children: [
              // Clean countdown + live polling status strip
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.timer_outlined,
                            size: 18, color: KonniColors.brand),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _remaining.inSeconds > 0
                                ? 'Thời gian giữ hàng còn lại'
                                : 'Đã hết thời gian giữ hàng tạm thời',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: KonniColors.ink,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: _remaining.inSeconds > 0
                                ? KonniColors.brandSoft
                                : KonniColors.surfaceMuted,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: _remaining.inSeconds > 0
                                  ? KonniColors.brandBorder
                                  : KonniColors.border,
                            ),
                          ),
                          child: Text(
                            _countdownText,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _remaining.inSeconds > 0
                                  ? KonniColors.brand
                                  : KonniColors.inkMuted,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: progressRatio,
                        minHeight: 3,
                        backgroundColor: KonniColors.surfaceMuted,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                            KonniColors.brand),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: KonniColors.success,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Đơn #$_id · Tự động kiểm tra giao dịch mỗi 4 giây',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: KonniColors.inkMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: KonniColors.border),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                  children: [
                    if (_isCreditCard)
                      _CreditCardPaymentCard(
                        orderId: _id,
                        amount: _amount,
                        shop: widget.shop,
                        onCheckPaid: () => _checkStatus(silent: false),
                      )
                    else if (_isZaloPay)
                      _ZaloPayPaymentCard(
                        orderId: _id,
                        amount: _amount,
                        shop: widget.shop,
                        onCheckPaid: () => _checkStatus(silent: false),
                      )
                    else if (_isMoMo)
                      _MoMoPaymentCard(
                        orderId: _id,
                        amount: _amount,
                        shop: widget.shop,
                        onCheckPaid: () => _checkStatus(silent: false),
                      )
                    else if (!qr.configured)
                      _VietQrUnconfiguredCard(
                        supportPhone: supportPhone,
                        transferContent: qr.transferContent,
                      )
                    else
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: KonniColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Quét mã QR bằng ứng dụng ngân hàng',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: KonniColors.ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Tự động điền số tiền và nội dung chuyển khoản.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: KonniColors.inkMuted,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Center(
                              child: Container(
                                width: 224,
                                height: 224,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border:
                                      Border.all(color: KonniColors.border),
                                ),
                                child: ProductImage(
                                    src: qr.qrUrl, fit: BoxFit.contain),
                              ),
                            ),
                            const SizedBox(height: 14),
                            OutlinedButton.icon(
                              onPressed: () {
                                Clipboard.setData(
                                    ClipboardData(text: copyAllText));
                                showAppToast(
                                  context,
                                  message:
                                      'Đã sao chép toàn bộ thông tin chuyển khoản',
                                  icon: Icons.copy_rounded,
                                );
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: KonniColors.ink,
                                side: const BorderSide(
                                    color: KonniColors.borderStrong),
                                minimumSize: const Size(0, 44),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: const Icon(Icons.copy_all_rounded, size: 17),
                              label: const Text(
                                'Sao chép tất cả thông tin CK',
                                style: TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                            ),
                            const SizedBox(height: 14),
                            const Divider(height: 1, color: KonniColors.border),
                            const SizedBox(height: 10),
                            _copyRow('Số tiền cần thanh toán', vnd(_amount),
                                '$_amount',
                                highlight: true),
                            if (qr.bankName.isNotEmpty) ...[
                              const Divider(
                                  height: 12, color: KonniColors.border),
                              _copyRow('Ngân hàng', qr.bankName, qr.bankName),
                            ],
                            if (qr.accountNo.isNotEmpty) ...[
                              const Divider(
                                  height: 12, color: KonniColors.border),
                              _copyRow(
                                  'Số tài khoản', qr.accountNo, qr.accountNo),
                            ],
                            if (qr.accountName.isNotEmpty) ...[
                              const Divider(
                                  height: 12, color: KonniColors.border),
                              _copyRow('Chủ tài khoản', qr.accountName,
                                  qr.accountName),
                            ],
                            const Divider(
                                height: 12, color: KonniColors.border),
                            _copyRow('Nội dung chuyển khoản',
                                qr.transferContent, qr.transferContent,
                                highlight: true),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: KonniColors.surfaceStage,
                                borderRadius: BorderRadius.circular(12),
                                border:
                                    Border.all(color: KonniColors.border),
                              ),
                              child: const Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: EdgeInsets.only(top: 1),
                                    child: Icon(Icons.info_outline_rounded,
                                        size: 16,
                                        color: KonniColors.inkSecondary),
                                  ),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Giữ nguyên nội dung chuyển khoản để hệ thống tự động xác nhận đơn hàng ngay khi tiền về.',
                                      style: TextStyle(
                                        fontSize: 12,
                                        height: 1.4,
                                        color: KonniColors.inkSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              // Fixed V2 thumb-zone CTA dock
              Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: KonniColors.border)),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FilledButton(
                          onPressed: _checking
                              ? null
                              : () => _checkStatus(silent: false),
                          style: FilledButton.styleFrom(
                            backgroundColor: KonniColors.brand,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(double.infinity, 48),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            _checking
                                ? 'Đang kiểm tra giao dịch…'
                                : 'Tôi đã thanh toán — Kiểm tra ngay',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: () {
                            Navigator.of(context).pushReplacement<void, void>(
                              MaterialPageRoute(
                                builder: (_) => OrderDetailPage(
                                  shop: widget.shop,
                                  id: _id,
                                  initial: _order,
                                ),
                              ),
                            );
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: KonniColors.ink,
                            side: const BorderSide(
                                color: KonniColors.borderStrong),
                            minimumSize: const Size(double.infinity, 46),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'Thanh toán sau (Xem đơn hàng)',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _copyRow(String label, String value, String copyValue,
      {bool highlight = false}) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  color: KonniColors.inkMuted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: highlight ? 15.5 : 14,
                  fontWeight: highlight ? FontWeight.w700 : FontWeight.w600,
                  color: highlight ? KonniColors.brand : KonniColors.ink,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: copyValue));
            showAppToast(
              context,
              message: 'Đã sao chép $label: $copyValue',
              icon: Icons.copy_rounded,
            );
          },
          style: TextButton.styleFrom(
            foregroundColor: KonniColors.ink,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            minimumSize: const Size(44, 44),
          ),
          child: const Text(
            'Sao chép',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _OrderSupportSheet extends StatefulWidget {
  const _OrderSupportSheet({
    required this.orderId,
    required this.supportPhone,
  });

  final String orderId;
  final String supportPhone;

  @override
  State<_OrderSupportSheet> createState() => _OrderSupportSheetState();
}

class _OrderSupportSheetState extends State<_OrderSupportSheet> {
  static const _categories = <(String, String)>[
    ('late_delivery', 'Giao chậm / Đổi giờ'),
    ('missing_item', 'Thiếu sản phẩm'),
    ('wrong_item', 'Nhầm sản phẩm / size'),
    ('damaged', 'Hàng móp / hư hỏng'),
    ('billing_mismatch', 'Sai tiền / ưu đãi'),
    ('other', 'Vấn đề khác'),
  ];

  static const _quickPrompts = <String>[
    'Nhờ cửa hàng kiểm tra tiến độ giao đơn này.',
    'Tôi muốn cập nhật SĐT / địa chỉ nhận.',
    'Cần tư vấn nguồn gốc / cách dùng sản phẩm.',
  ];

  final _ctrl = TextEditingController();
  String _category = 'other';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  String get _categoryLabel =>
      _categories.where((c) => c.$1 == _category).firstOrNull?.$2 ??
      'Hỗ trợ đơn';

  @override
  Widget build(BuildContext context) {
    final trimmed = _ctrl.text.trim();
    final valid = trimmed.length >= 5;
    final cleanPhone = widget.supportPhone.replaceAll(RegExp(r'\s+'), '');

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 640,
              maxHeight: MediaQuery.sizeOf(context).height * 0.86,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: KonniColors.borderStrong,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 10, 10),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: KonniColors.surfaceMuted,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.support_agent_rounded,
                            size: 20, color: KonniColors.ink),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Liên hệ hỗ trợ',
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: KonniColors.ink,
                              ),
                            ),
                            Text(
                              'Đơn hàng ${widget.orderId}',
                              style: const TextStyle(
                                  fontSize: 12, color: KonniColors.inkMuted),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Đóng',
                        constraints:
                            const BoxConstraints(minWidth: 44, minHeight: 44),
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded,
                            size: 20, color: KonniColors.inkMuted),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: KonniColors.border),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Chọn vấn đề cần hỗ trợ',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: KonniColors.ink,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final cat in _categories)
                              ChoiceChip(
                                label: Text(cat.$2),
                                selected: _category == cat.$1,
                                showCheckmark: false,
                                selectedColor: KonniColors.brandSoft,
                                backgroundColor: KonniColors.surfaceStage,
                                shape: const StadiumBorder(),
                                side: BorderSide(
                                  color: _category == cat.$1
                                      ? KonniColors.brand
                                      : KonniColors.border,
                                ),
                                labelStyle: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: _category == cat.$1
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: _category == cat.$1
                                      ? KonniColors.brand
                                      : KonniColors.ink,
                                ),
                                onSelected: (_) =>
                                    setState(() => _category = cat.$1),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Gợi ý nhanh',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: KonniColors.inkMuted,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final prompt in _quickPrompts)
                              ActionChip(
                                label: Text(prompt,
                                    style: const TextStyle(
                                        fontSize: 12, color: KonniColors.ink)),
                                backgroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                                side:
                                    const BorderSide(color: KonniColors.border),
                                onPressed: () {
                                  _ctrl.text = prompt;
                                  _ctrl.selection = TextSelection.fromPosition(
                                      TextPosition(offset: prompt.length));
                                  setState(() {});
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _ctrl,
                          minLines: 2,
                          maxLines: 4,
                          maxLength: 500,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Nội dung cần hỗ trợ',
                            hintText:
                                'Mô tả chi tiết để Konni Mart hỗ trợ nhanh nhất (tối thiểu 5 ký tự)...',
                            alignLabelWithHint: true,
                            filled: true,
                            fillColor: KonniColors.surfaceStage,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  const BorderSide(color: KonniColors.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  const BorderSide(color: KonniColors.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                  color: KonniColors.ink, width: 1.3),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: KonniColors.surfaceStage,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: KonniColors.border),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.phone_in_talk_outlined,
                                  size: 17, color: KonniColors.inkSecondary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Hotline / Zalo: ${widget.supportPhone}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: KonniColors.inkSecondary,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () {
                                  Clipboard.setData(
                                      ClipboardData(text: cleanPhone));
                                  showAppToast(
                                    context,
                                    message:
                                        'Đã sao chép Hotline / Zalo $cleanPhone',
                                    icon: Icons.copy_rounded,
                                  );
                                },
                                style: TextButton.styleFrom(
                                  foregroundColor: KonniColors.ink,
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 10),
                                  minimumSize: const Size(44, 44),
                                ),
                                child: const Text('Sao chép',
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1, color: KonniColors.border),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                  child: Row(
                    children: [
                      OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: KonniColors.ink,
                          side: const BorderSide(
                              color: KonniColors.borderStrong),
                          minimumSize: const Size(96, 46),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Quay lại'),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: !valid
                              ? null
                              : () => Navigator.pop<Json>(context, {
                                    'category': _category,
                                    'subject':
                                        '$_categoryLabel · ${widget.orderId}',
                                    'description': trimmed,
                                  }),
                          style: FilledButton.styleFrom(
                            elevation: 0,
                            backgroundColor: KonniColors.brand,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 46),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text(
                            'Gửi yêu cầu',
                            style: TextStyle(
                                fontSize: 14.5, fontWeight: FontWeight.w700),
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
}

class _OrderReasonSheet extends StatefulWidget {
  const _OrderReasonSheet({
    required this.orderId,
    required this.title,
    required this.label,
    required this.minLength,
  });

  final String orderId;
  final String title;
  final String label;
  final int minLength;

  @override
  State<_OrderReasonSheet> createState() => _OrderReasonSheetState();
}

class _OrderReasonSheetState extends State<_OrderReasonSheet> {
  static const _quickReasons = <String>[
    'Đặt nhầm sản phẩm / số lượng',
    'Muốn đổi địa chỉ hoặc SĐT nhận',
    'Muốn áp thêm mã ưu đãi / điểm',
    'Thay đổi nhu cầu mua',
  ];

  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = _ctrl.text.trim();
    final valid = trimmed.length >= widget.minLength;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 640,
              maxHeight: MediaQuery.sizeOf(context).height * 0.86,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: KonniColors.borderStrong,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 10, 10),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: KonniColors.dangerSoft,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: KonniColors.dangerBorder),
                        ),
                        child: const Icon(Icons.cancel_outlined,
                            size: 20, color: KonniColors.danger),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: KonniColors.ink,
                              ),
                            ),
                            Text(
                              'Đơn hàng ${widget.orderId}',
                              style: const TextStyle(
                                  fontSize: 12, color: KonniColors.inkMuted),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Đóng',
                        constraints:
                            const BoxConstraints(minWidth: 44, minHeight: 44),
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded,
                            size: 20, color: KonniColors.inkMuted),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: KonniColors.border),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final reason in _quickReasons)
                              ActionChip(
                                label: Text(reason,
                                    style: const TextStyle(
                                        fontSize: 12, color: KonniColors.ink)),
                                backgroundColor: KonniColors.surfaceStage,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                                side:
                                    const BorderSide(color: KonniColors.border),
                                onPressed: () {
                                  _ctrl.text = reason;
                                  _ctrl.selection = TextSelection.fromPosition(
                                      TextPosition(offset: reason.length));
                                  setState(() {});
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _ctrl,
                          minLines: 2,
                          maxLines: 4,
                          maxLength: 500,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: widget.label,
                            hintText: 'Nhập nội dung chi tiết...',
                            alignLabelWithHint: true,
                            filled: true,
                            fillColor: KonniColors.surfaceStage,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  const BorderSide(color: KonniColors.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  const BorderSide(color: KonniColors.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                  color: KonniColors.ink, width: 1.3),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1, color: KonniColors.border),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                  child: Row(
                    children: [
                      OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: KonniColors.ink,
                          side: const BorderSide(
                              color: KonniColors.borderStrong),
                          minimumSize: const Size(96, 46),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Quay lại'),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: !valid
                              ? null
                              : () => Navigator.pop(context, trimmed),
                          style: FilledButton.styleFrom(
                            elevation: 0,
                            backgroundColor: KonniColors.brand,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 46),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text(
                            'Gửi yêu cầu',
                            style: TextStyle(
                                fontSize: 14.5, fontWeight: FontWeight.w700),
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
}

class _ReviewProductDialog extends StatefulWidget {
  const _ReviewProductDialog({
    required this.productId,
    required this.productName,
    required this.variantLabel,
  });

  final Object? productId;
  final String productName;
  final String variantLabel;

  @override
  State<_ReviewProductDialog> createState() => _ReviewProductDialogState();
}

class _ReviewProductDialogState extends State<_ReviewProductDialog> {
  static const _quickTags = [
    'Đóng gói cẩn thận',
    'Hàng Nhật chuẩn chính hãng',
    'Giao hàng nhanh',
    'Tư vấn nhiệt tình',
  ];

  int _rating = 5;
  bool _pickingImage = false;
  String? _imageNotice;
  final Set<String> _selectedTags = {};
  final List<String> _imageUrls = [];
  final TextEditingController _commentController = TextEditingController();

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _pickReviewImage() async {
    if (_pickingImage || _imageUrls.length >= 4) return;
    setState(() {
      _pickingImage = true;
      _imageNotice = null;
    });
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 960,
        maxHeight: 960,
        imageQuality: 70,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      final lower = picked.name.toLowerCase();
      final mime = lower.endsWith('.png')
          ? 'image/png'
          : lower.endsWith('.webp')
              ? 'image/webp'
              : 'image/jpeg';
      final dataUrl = 'data:$mime;base64,${base64Encode(bytes)}';
      if (dataUrl.length > 390000) {
        if (mounted) {
          setState(() => _imageNotice = 'Ảnh quá nặng (>280 KB). Vui lòng chọn ảnh nhẹ hơn.');
        }
        return;
      }
      if (mounted) {
        setState(() => _imageUrls.add(dataUrl));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _imageNotice = 'Chưa truy cập được thư viện ảnh.');
      }
    } finally {
      if (mounted) setState(() => _pickingImage = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = _commentController.text.trim();
    return AlertDialog(
      title: Text('Đánh giá ${widget.productName}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.variantLabel.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Phân loại: ${widget.variantLabel}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xff6b7280),
                  ),
                ),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var star = 1; star <= 5; star++)
                  IconButton(
                    key: Key('review-star-$star'),
                    tooltip: '$star sao',
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                    onPressed: () => setState(() => _rating = star),
                    icon: Icon(
                      star <= _rating
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      size: 30,
                      color: star <= _rating
                          ? const Color(0xfff59e0b)
                          : const Color(0xff9ca3af),
                    ),
                  ),
              ],
            ),
            Text(
              _rating == 5
                  ? 'Tuyệt vời (5/5 sao)'
                  : _rating == 4
                      ? 'Hài lòng (4/5 sao)'
                      : _rating == 3
                          ? 'Bình thường (3/5 sao)'
                          : 'Cần cải thiện ($_rating/5 sao)',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xff374151),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final tag in _quickTags)
                  FilterChip(
                    label: Text(tag, style: const TextStyle(fontSize: 11.5)),
                    selected: _selectedTags.contains(tag),
                    onSelected: (picked) => setState(() {
                      if (picked) {
                        _selectedTags.add(tag);
                        if (!_commentController.text.contains(tag)) {
                          final current = _commentController.text.trim();
                          _commentController.text =
                              current.isEmpty ? tag : '$current, $tag';
                        }
                      } else {
                        _selectedTags.remove(tag);
                      }
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _commentController,
              maxLines: 3,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Nhận xét của bạn',
                hintText:
                    'Chia sẻ cảm nhận về chất lượng, hạn dùng, đóng gói...',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                OutlinedButton.icon(
                  key: const Key('review-add-photo-btn'),
                  onPressed: (_pickingImage || _imageUrls.length >= 4)
                      ? null
                      : _pickReviewImage,
                  icon: _pickingImage
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add_photo_alternate_outlined, size: 17),
                  label: Text('Thêm ảnh (${_imageUrls.length}/4)',
                      style: const TextStyle(fontSize: 12.5)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: brand,
                    side: BorderSide(color: brand.withOpacity(0.45)),
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Chụp bao bì / hạn dùng thực tế',
                    style: TextStyle(fontSize: 11.5, color: Color(0xff6b7280)),
                  ),
                ),
              ],
            ),
            if (_imageNotice != null) ...[
              const SizedBox(height: 6),
              Text(
                _imageNotice!,
                style: const TextStyle(fontSize: 11.5, color: brand),
              ),
            ],
            if (_imageUrls.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < _imageUrls.length; i++)
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            width: 56,
                            height: 56,
                            child: ProductImage(
                                src: _imageUrls[i], fit: BoxFit.cover),
                          ),
                        ),
                        Positioned(
                          top: -6,
                          right: -6,
                          child: InkWell(
                            onTap: () =>
                                setState(() => _imageUrls.removeAt(i)),
                            child: Container(
                              width: 20,
                              height: 20,
                              decoration: const BoxDecoration(
                                color: Color(0xff111827),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close_rounded,
                                  size: 13, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
        FilledButton(
          onPressed: text.isEmpty
              ? null
              : () => Navigator.pop(context, {
                    'productId': widget.productId,
                    'rating': _rating,
                    'comment': text,
                    if (widget.variantLabel.isNotEmpty)
                      'variantLabel': widget.variantLabel,
                    if (_imageUrls.isNotEmpty) 'imageUrls': List<String>.from(_imageUrls),
                  }),
          child: const Text('Gửi đánh giá'),
        ),
      ],
    );
  }
}
