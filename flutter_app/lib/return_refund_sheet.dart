// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'account_page.dart' show PolicyPage;
import 'api.dart';
import 'catalog.dart' show ProductImage;
import 'chat_page.dart' show openShopChat;
import 'motion_ui.dart';
import 'order_history_ui.dart' show orderEventDate;
import 'purchase_ui.dart';
import 'shop.dart';

/// Real backend-supported `returnType` options (`POST /orders/:id/returns`).
const _returnMethodOptions = <({
  String value,
  String title,
  String subtitle,
  IconData icon,
  bool refundsMoney,
})>[
  (
    value: 'refund_only',
    title: 'Hoàn tiền',
    subtitle: 'Giữ lại sản phẩm, hoàn tiền theo giá trị thực giao.',
    icon: Icons.account_balance_wallet_outlined,
    refundsMoney: true,
  ),
  (
    value: 'redelivery_replacement',
    title: 'Giao bù hoặc đổi món',
    subtitle: 'Cửa hàng giao bù đúng sản phẩm, size hoặc số sữa.',
    icon: Icons.sync_rounded,
    refundsMoney: false,
  ),
  (
    value: 'return_and_refund',
    title: 'Trả hàng và hoàn tiền',
    subtitle: 'Nhân viên thu hồi hàng nguyên vẹn và hoàn lại tiền.',
    icon: Icons.assignment_return_outlined,
    refundsMoney: true,
  ),
];

/// All 6 real backend-supported `reasonCategory` values (`server/storefront.mjs`).
const _returnReasonOptions = <({
  String value,
  String label,
  String noteHint,
  List<String> quickNotes,
})>[
  (
    value: 'wrong_item',
    label: 'Giao sai món',
    noteHint: 'Ghi rõ sản phẩm nhận thực tế (tên, size bỉm hoặc số sữa)...',
    quickNotes: ['Nhầm size / số sữa', 'Khác mẫu đã đặt'],
  ),
  (
    value: 'damaged_spoiled',
    label: 'Hàng hư hoặc hỏng',
    noteHint: 'Mô tả tình trạng bao bì, niêm phong hoặc hạn sử dụng...',
    quickNotes: ['Bao bì rách / móp', 'Cận hoặc hết hạn dùng'],
  ),
  (
    value: 'missing_item',
    label: 'Thiếu sản phẩm',
    noteHint: 'Ghi rõ số lượng thực nhận khi kiểm tra kiện hàng...',
    quickNotes: ['Thiếu trong kiện hàng', 'Chưa nhận được món này'],
  ),
  (
    value: 'weight_shortage',
    label: 'Thiếu trọng lượng',
    noteHint: 'Ghi rõ quy cách/trọng lượng thực tế ghi trên bao bì hoặc cân...',
    quickNotes: ['Trọng lượng hụt so với đơn', 'Quy cách nhỏ hơn mô tả'],
  ),
  (
    value: 'late_delivery',
    label: 'Giao hàng trễ hạn',
    noteHint: 'Ghi rõ khung giờ hẹn ban đầu và thời điểm nhận thực tế...',
    quickNotes: ['Trễ khung giờ đã hẹn', 'Không kịp thời gian sử dụng'],
  ),
  (
    value: 'changed_mind',
    label: 'Đổi ý / hoàn trả',
    noteHint: 'Hàng chưa mở seal/tem? Ghi rõ nhu cầu đổi sang sản phẩm khác...',
    quickNotes: ['Nguyên seal chưa mở', 'Muốn đổi sang size / loại khác'],
  ),
];

String returnTypeLabel(String raw) => switch (raw.trim().toLowerCase()) {
      'refund_only' => 'Hoàn tiền',
      'redelivery_replacement' => 'Giao bù / đổi món',
      'return_and_refund' => 'Trả hàng & hoàn tiền',
      _ => raw.trim().isEmpty ? 'Yêu cầu đổi trả' : raw.trim(),
    };

String returnReasonLabel(String raw) => switch (raw.trim().toLowerCase()) {
      'wrong_item' => 'Giao sai món',
      'damaged_spoiled' => 'Hàng hư hoặc hỏng',
      'missing_item' => 'Thiếu sản phẩm',
      'weight_shortage' => 'Thiếu trọng lượng',
      'late_delivery' => 'Giao hàng trễ hạn',
      'changed_mind' => 'Đổi ý / hoàn trả',
      _ => raw.trim().isEmpty ? 'Lý do khác' : raw.trim(),
    };

int _estimatedUnitRefundVnd(Json line, int deliveredQty) {
  final linePrice = integer(line['unitPriceVnd'] ?? line['priceVnd'] ?? line['unitPrice']);
  if (linePrice > 0) return linePrice;
  final net = integer(
    object(line['final'])['amountVnd'] ??
        object(line['agreed'])['amountVnd'] ??
        line['lineTotalVnd'] ??
        line['subtotalVnd'],
  );
  if (net > 0 && deliveredQty > 0) {
    return (net / deliveredQty).round();
  }
  return 0;
}

/// Opens the trust-first Konni Mart V2 Return & Refund request sheet.
/// Returns the exact payload accepted by `POST /orders/:id/returns`, or `null`.
Future<Json?> showOrderReturnSheet(
  BuildContext context, {
  required Shop shop,
  required Json order,
  required Json line,
}) {
  final lineId = str(line['lineId'] ?? line['id']);
  final delivered = object(line['fulfilled']);
  final refunded = object(line['refund']);
  final deliveredQty = integer(delivered['qty'] ?? line['quantity']);
  final refundedQty = integer(refunded['refundedQty']);
  final remaining = deliveredQty - refundedQty;
  if (lineId.isEmpty || remaining < 1) return Future.value(null);

  final navigator = Navigator.of(context);
  final targetRoute = ModalRoute.of(context);
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  return navigator.push<Json>(
    _ReturnDepthModalSheetRoute(
      targetRoute: targetRoute,
      reduceMotion: reduceMotion,
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      modalBarrierColor: const Color(0x73111827),
      backgroundColor: KonniColors.canvas,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KonniRadius.sheetLarge),
        ),
      ),
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (_) => _OrderReturnSheetContent(
        shop: shop,
        order: order,
        line: line,
        lineId: lineId,
        deliveredQty: deliveredQty,
        refundedQty: refundedQty,
        remainingQty: remaining,
      ),
    ),
  );
}

class _ReturnDepthModalSheetRoute extends ModalBottomSheetRoute<Json> {
  _ReturnDepthModalSheetRoute({
    required this.targetRoute,
    required this.reduceMotion,
    required super.builder,
    super.capturedThemes,
    super.isScrollControlled = true,
    super.useSafeArea,
    super.showDragHandle,
    super.modalBarrierColor,
    super.backgroundColor,
    super.shape,
    super.constraints,
  });

  final Route<dynamic>? targetRoute;
  final bool reduceMotion;
  final Object _depthOwner = Object();

  @override
  AnimationController createAnimationController() => AnimationController(
        duration: reduceMotion ? Duration.zero : KonniMotion.sheet,
        reverseDuration: reduceMotion ? Duration.zero : KonniMotion.normal,
        debugLabel: 'OrderReturnDepthBottomSheet',
        vsync: navigator!,
      );

  @override
  TickerFuture didPush() {
    final future = super.didPush();
    final anim = animation;
    if (!reduceMotion && anim != null && targetRoute != null) {
      KonniSheetDepth.instance.attach(
        owner: _depthOwner,
        targetRoute: targetRoute,
        animation: anim,
      );
    }
    return future;
  }

  @override
  void dispose() {
    KonniSheetDepth.instance.detach(_depthOwner);
    super.dispose();
  }
}

class _OrderReturnSheetContent extends StatefulWidget {
  const _OrderReturnSheetContent({
    required this.shop,
    required this.order,
    required this.line,
    required this.lineId,
    required this.deliveredQty,
    required this.refundedQty,
    required this.remainingQty,
  });

  final Shop shop;
  final Json order;
  final Json line;
  final String lineId;
  final int deliveredQty;
  final int refundedQty;
  final int remainingQty;

  @override
  State<_OrderReturnSheetContent> createState() =>
      _OrderReturnSheetContentState();
}

class _OrderReturnSheetContentState extends State<_OrderReturnSheetContent> {
  final TextEditingController _noteCtrl = TextEditingController();
  String _method = 'refund_only';
  String _reason = 'wrong_item';
  int _qty = 1;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  String get _productName {
    final direct = str(widget.line['name'] ?? widget.line['productName']);
    if (direct.isNotEmpty) return direct;
    final pid = str(widget.line['productId'] ?? widget.line['product_id']);
    return widget.shop.product(pid)?.name ?? pid;
  }

  String get _imageUrl {
    final direct = str(widget.line['imageUrl'] ?? widget.line['image_url']);
    if (direct.isNotEmpty) return direct;
    final pid = str(widget.line['productId'] ?? widget.line['product_id']);
    return widget.shop.product(pid)?.image ?? '';
  }

  String get _variantLabel => str(
        widget.line['variantLabel'] ??
            widget.line['variant_label'] ??
            widget.line['unit'],
      ).trim();

  ({String value, String label, String noteHint, List<String> quickNotes})
      get _activeReason => _returnReasonOptions.firstWhere(
            (r) => r.value == _reason,
            orElse: () => _returnReasonOptions.first,
          );

  bool get _showsRefundEstimate => _method != 'redelivery_replacement';

  int get _unitPrice =>
      _estimatedUnitRefundVnd(widget.line, widget.deliveredQty);

  int get _estimatedRefund => _unitPrice * _qty;

  void _appendQuickNote(String text) {
    final current = _noteCtrl.text.trim();
    if (current.contains(text)) return;
    final next = current.isEmpty ? text : '$current · $text';
    final clipped = next.length > 500 ? next.substring(0, 500) : next;
    _noteCtrl.value = TextEditingValue(
      text: clipped,
      selection: TextSelection.collapsed(offset: clipped.length),
    );
    HapticFeedback.selectionClick();
    setState(() {});
  }

  void _submit() {
    HapticFeedback.lightImpact();
    Navigator.pop<Json>(context, {
      'returnType': _method,
      'reasonCategory': _reason,
      'customerNote': _noteCtrl.text.trim(),
      'items': [
        {
          'orderItemId': widget.lineId,
          'claimedQty': _qty,
        }
      ],
    });
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final scaled14 = MediaQuery.textScalerOf(context).scale(14);
    final largeText = scaled14 >= 19;
    final viewBottom = MediaQuery.viewInsetsOf(context).bottom;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final maxH = (MediaQuery.sizeOf(context).height - viewBottom) * 0.90;
    final orderCode = orderId(widget.order);
    final activeReason = _activeReason;
    final estimated = _estimatedRefund;

    return Padding(
      padding: EdgeInsets.only(bottom: viewBottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 600,
          maxHeight: maxH.clamp(280.0, 920.0),
        ),
        child: Material(
          color: KonniColors.canvas,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(KonniRadius.sheetLarge),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Frameless V2 sheet header
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Đổi trả hoặc hoàn tiền',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.25,
                              color: KonniColors.ink,
                              height: 1.25,
                            ),
                          ),
                          if (orderCode.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                'Đơn hàng $orderCode',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: KonniColors.inkMuted,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đóng',
                      constraints:
                          const BoxConstraints(minWidth: 44, minHeight: 44),
                      onPressed: () => Navigator.pop(context),
                      icon: const DecoratedBox(
                        decoration: BoxDecoration(
                          color: KonniColors.surfaceMuted,
                          shape: BoxShape.circle,
                        ),
                        child: SizedBox(
                          width: 34,
                          height: 34,
                          child: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: KonniColors.inkSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Product context card
                      _buildProductSummary(largeText),
                      const SizedBox(height: 18),

                      // 2. Method selector (3 clear radio cards)
                      const Text(
                        'Phương án mong muốn',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: KonniColors.ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (var i = 0; i < _returnMethodOptions.length; i++) ...[
                        if (i > 0) const SizedBox(height: 8),
                        _buildMethodCard(
                          _returnMethodOptions[i],
                          reduceMotion: reduceMotion,
                        ),
                      ],
                      const SizedBox(height: 18),

                      // 3. Reason category pills (all 6 real backend reasons)
                      const Text(
                        'Lý do yêu cầu',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: KonniColors.ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final option in _returnReasonOptions)
                            _buildReasonPill(
                              option,
                              reduceMotion: reduceMotion,
                            ),
                        ],
                      ),
                      const SizedBox(height: 18),

                      // 4. Quantity stepper + honest refund estimate
                      _buildQuantityAndEstimate(
                        largeText: largeText,
                        estimated: estimated,
                        reduceMotion: reduceMotion,
                      ),
                      const SizedBox(height: 18),

                      // 5. Detail description (label above input)
                      const Text(
                        'Mô tả thêm',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: KonniColors.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Không bắt buộc. Ghi chú chi tiết giúp cửa hàng xử lý nhanh hơn.',
                        style: const TextStyle(
                          fontSize: 12,
                          color: KonniColors.inkMuted,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final hint in activeReason.quickNotes)
                            Semantics(
                              button: true,
                              label: 'Chèn nhanh: $hint',
                              excludeSemantics: true,
                              child: Material(
                                color: KonniColors.surfaceMuted,
                                borderRadius: BorderRadius.circular(999),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: () => _appendQuickNote(hint),
                                  child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(minHeight: 36),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      child: Text(
                                        '+ $hint',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: KonniColors.inkSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        key: const Key('return-note-field'),
                        controller: _noteCtrl,
                        minLines: 2,
                        maxLines: 4,
                        maxLength: 500,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: KonniColors.ink,
                          height: 1.4,
                        ),
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: activeReason.noteHint,
                          filled: true,
                          fillColor: KonniColors.surfaceMuted,
                          border: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(KonniRadius.control),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(KonniRadius.control),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(KonniRadius.control),
                            borderSide: const BorderSide(
                              color: KonniColors.ink,
                              width: 1.3,
                            ),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),

                      // 6. Trust / policy & photo-evidence guidance strip
                      _buildSupportTrustStrip(largeText),
                    ],
                  ),
                ),
              ),

              // Sticky bottom actions
              DecoratedBox(
                decoration: const BoxDecoration(
                  color: KonniColors.canvas,
                  border: Border(
                    top: BorderSide(color: KonniColors.border),
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    12,
                    20,
                    12 + (viewBottom > 0 ? 0 : safeBottom),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final stackActions =
                          largeText || constraints.maxWidth < 290;
                      final backBtn = OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: KonniColors.ink,
                          side: const BorderSide(color: KonniColors.border),
                          minimumSize: const Size(100, 48),
                          visualDensity: VisualDensity.standard,
                          shape: const StadiumBorder(),
                          textStyle: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: const Text('Quay lại'),
                      );
                      final submitBtn = KonniSpringTap(
                        child: FilledButton(
                          key: const Key('return-submit-btn'),
                          onPressed: _submit,
                          style: FilledButton.styleFrom(
                            elevation: 0,
                            backgroundColor: KonniColors.brand,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 48),
                            visualDensity: VisualDensity.standard,
                            shape: const StadiumBorder(),
                            textStyle: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          child: const Text('Gửi yêu cầu'),
                        ),
                      );
                      if (stackActions) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            submitBtn,
                            const SizedBox(height: 8),
                            backBtn,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          backBtn,
                          const SizedBox(width: 10),
                          Expanded(child: submitBtn),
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
    );
  }

  Widget _buildProductSummary(bool largeText) {
    final image = _imageUrl;
    final variant = _variantLabel;
    final qtyMeta = widget.refundedQty > 0
        ? 'Đã giao ${widget.deliveredQty} · Đã hoàn ${widget.refundedQty} · Còn ${widget.remainingQty}'
        : 'Đã giao ${widget.deliveredQty} · Có thể yêu cầu tối đa ${widget.remainingQty}';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: KonniColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(KonniRadius.card),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(KonniRadius.control),
            child: SizedBox(
              width: 56,
              height: 56,
              child: image.isNotEmpty
                  ? ProductImage(src: image, fit: BoxFit.cover)
                  : const ColoredBox(
                      color: KonniColors.surfaceMuted,
                      child: Icon(
                        Icons.inventory_2_outlined,
                        color: KonniColors.inkSubtle,
                        size: 24,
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
                  _productName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: KonniColors.ink,
                    height: 1.3,
                  ),
                ),
                if (variant.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      variant,
                      style: const TextStyle(
                        fontSize: 12,
                        color: KonniColors.inkMuted,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        qtyMeta,
                        style: const TextStyle(
                          fontSize: 12,
                          color: KonniColors.inkSecondary,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (_unitPrice > 0)
                        Text(
                          '${vnd(_unitPrice)} / món',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: largeText
                                ? KonniColors.ink
                                : KonniColors.inkMuted,
                            fontFeatures: const [FontFeature.tabularFigures()],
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
    );
  }

  Widget _buildMethodCard(
    ({
      String value,
      String title,
      String subtitle,
      IconData icon,
      bool refundsMoney,
    }) option, {
    required bool reduceMotion,
  }) {
    final selected = _method == option.value;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('return-method-${option.value}'),
          borderRadius: BorderRadius.circular(KonniRadius.card),
          onTap: () {
            if (selected) return;
            HapticFeedback.selectionClick();
            setState(() => _method = option.value);
          },
          child: AnimatedContainer(
            duration: reduceMotion ? Duration.zero : KonniMotion.fast,
            curve: KonniMotion.curve,
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: selected
                  ? KonniColors.brandSoft
                  : KonniColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(KonniRadius.card),
              border: Border.all(
                color: selected ? KonniColors.brand : KonniColors.border,
                width: selected ? 1.4 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    option.icon,
                    size: 20,
                    color: selected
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
                        option.title,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: selected
                              ? KonniColors.brand
                              : KonniColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        option.subtitle,
                        style: const TextStyle(
                          fontSize: 12,
                          color: KonniColors.inkSecondary,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    size: 20,
                    color:
                        selected ? KonniColors.brand : KonniColors.inkSubtle,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildReasonPill(
    ({
      String value,
      String label,
      String noteHint,
      List<String> quickNotes,
    }) option, {
    required bool reduceMotion,
  }) {
    final selected = _reason == option.value;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('return-reason-${option.value}'),
          borderRadius: BorderRadius.circular(999),
          onTap: () {
            if (selected) return;
            HapticFeedback.selectionClick();
            setState(() => _reason = option.value);
          },
          child: AnimatedContainer(
            duration: reduceMotion ? Duration.zero : KonniMotion.fast,
            curve: KonniMotion.curve,
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color:
                  selected ? KonniColors.brand : KonniColors.surfaceMuted,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              option.label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : KonniColors.ink,
                height: 1.2,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuantityAndEstimate({
    required bool largeText,
    required int estimated,
    required bool reduceMotion,
  }) {
    final stepper = Container(
      decoration: BoxDecoration(
        color: KonniColors.surfaceMuted,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Giảm số lượng',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            visualDensity: VisualDensity.standard,
            onPressed: _qty > 1
                ? () {
                    HapticFeedback.selectionClick();
                    setState(() => _qty--);
                  }
                : null,
            icon: const Icon(Icons.remove_rounded, size: 19),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 28),
            child: Text(
              '$_qty',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: KonniColors.ink,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Tăng số lượng',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            visualDensity: VisualDensity.standard,
            onPressed: _qty < widget.remainingQty
                ? () {
                    HapticFeedback.selectionClick();
                    setState(() => _qty++);
                  }
                : null,
            icon: const Icon(Icons.add_rounded, size: 19),
          ),
        ],
      ),
    );

    final qtyHeader = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Số lượng',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: KonniColors.ink,
          ),
        ),
        Text(
          'Tối đa ${widget.remainingQty} sản phẩm',
          style: const TextStyle(
            fontSize: 12,
            color: KonniColors.inkMuted,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: KonniColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(KonniRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (largeText) ...[
            qtyHeader,
            const SizedBox(height: 10),
            Align(alignment: Alignment.centerLeft, child: stepper),
          ] else
            Row(
              children: [
                Expanded(child: qtyHeader),
                const SizedBox(width: 12),
                stepper,
              ],
            ),
          AnimatedSize(
            duration: reduceMotion ? Duration.zero : KonniMotion.fast,
            curve: KonniMotion.curve,
            alignment: Alignment.topCenter,
            child: _showsRefundEstimate && estimated > 0
                ? Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Divider(height: 1, color: KonniColors.border),
                        const SizedBox(height: 10),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            const Text(
                              'Ước tính hoàn tối đa',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: KonniColors.inkSecondary,
                              ),
                            ),
                            DuoPriceCounter(
                              text: vnd(estimated),
                              numericValue: estimated,
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: KonniColors.brand,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          'Số tiền hoàn chính xác sẽ được cửa hàng xác nhận sau khi kiểm tra đơn và ưu đãi đã áp dụng.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: KonniColors.inkMuted,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildSupportTrustStrip(bool largeText) {
    final policyBtn = TextButton.icon(
      onPressed: () => Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => PolicyPage(
            future: widget.shop.api.request('/policies'),
            shop: widget.shop,
          ),
        ),
      ),
      style: TextButton.styleFrom(
        foregroundColor: KonniColors.ink,
        minimumSize: const Size(44, 44),
        visualDensity: VisualDensity.standard,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
      icon: const Icon(Icons.policy_outlined, size: 16),
      label: const Text('Xem chính sách'),
    );

    final chatBtn = TextButton.icon(
      onPressed: () => openShopChat(
        context,
        widget.shop,
        order: widget.order,
      ),
      style: TextButton.styleFrom(
        foregroundColor: KonniColors.brand,
        minimumSize: const Size(44, 44),
        visualDensity: VisualDensity.standard,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
      icon: const Icon(Icons.chat_bubble_outline_rounded, size: 15),
      label: const Text('Gửi ảnh qua chat'),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(
        color: KonniColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(KonniRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.verified_user_outlined,
                  size: 17,
                  color: KonniColors.success,
                ),
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cần gửi ảnh bao bì hoặc hạn sử dụng? Bạn có thể gửi trực tiếp qua khung chat với Konni Mart để được duyệt nhanh hơn.',
                  style: TextStyle(
                    fontSize: 12,
                    color: KonniColors.inkSecondary,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            runSpacing: 0,
            children: [
              policyBtn,
              chatBtn,
            ],
          ),
        ],
      ),
    );
  }
}

/// Transparent status card rendering real `order.returns[]` fields returned by
/// `GET /api/v1/orders/:id/support` (`id`, `returnType`, `reasonCategory`,
/// `status`, `approvedRefundVnd`, `payoutRef`, `createdAt`, `approvedAt`,
/// `completedAt`).
class OrderReturnStatusCard extends StatelessWidget {
  const OrderReturnStatusCard({
    super.key,
    required this.returned,
  });

  final Json returned;

  @override
  Widget build(BuildContext context) {
    final id = str(returned['id']);
    final status = str(returned['status']).toLowerCase();
    final isRejected = status == 'rejected' || status == 'cancelled';
    final isCompleted = status == 'completed' || status == 'refunded';
    final isApproved = status == 'approved';

    final step = isCompleted
        ? 2
        : isApproved
            ? 1
            : 0;

    final statusLabelText = switch (status) {
      'approved' => 'Đã duyệt hoàn',
      'completed' || 'refunded' => 'Đã hoàn tiền',
      'rejected' => 'Từ chối',
      'cancelled' => 'Đã hủy',
      'requested' || 'pending' => 'Đã tiếp nhận',
      _ => status.isEmpty ? 'Đang xử lý' : status,
    };

    final (Color badgeFg, Color badgeBg) = isCompleted
        ? (KonniColors.success, KonniColors.successSoft)
        : isRejected
            ? (KonniColors.danger, KonniColors.dangerSoft)
            : isApproved
                ? (const Color(0xffb45309), const Color(0xfffffbeb))
                : (KonniColors.inkSecondary, KonniColors.surfaceMuted);

    final approvedAmount = integer(returned['approvedRefundVnd']);
    final payoutRef = str(returned['payoutRef']).trim();
    final createdText = orderEventDate(returned['createdAt']);
    final approvedText = orderEventDate(returned['approvedAt']);
    final completedText = orderEventDate(returned['completedAt']);
    final latestTime = completedText.isNotEmpty
        ? completedText
        : approvedText.isNotEmpty
            ? approvedText
            : createdText;
    final methodText = returnTypeLabel(str(returned['returnType']));
    final reasonText = returnReasonLabel(str(returned['reasonCategory']));

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: KonniColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(KonniRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                id.isNotEmpty ? id : 'Yêu cầu đổi trả',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: KonniColors.ink,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  statusLabelText,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: badgeFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '$methodText · $reasonText',
            style: const TextStyle(
              fontSize: 12.5,
              color: KonniColors.inkSecondary,
            ),
          ),
          if (!isRejected) ...[
            const SizedBox(height: 12),
            _ReturnMiniStepper(
              step: step,
              isCompleted: isCompleted,
            ),
          ],
          if (approvedAmount > 0 || payoutRef.isNotEmpty || latestTime.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Divider(height: 1, color: KonniColors.border),
            const SizedBox(height: 8),
          ],
          if (approvedAmount > 0)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 2,
              children: [
                const Text(
                  'Số tiền duyệt hoàn',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: KonniColors.inkMuted,
                  ),
                ),
                Text(
                  vnd(approvedAmount),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isCompleted ? KonniColors.success : KonniColors.ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          if (payoutRef.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Mã giao dịch hoàn: $payoutRef',
                      style: const TextStyle(
                        fontSize: 12,
                        color: KonniColors.inkSecondary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sao chép mã hoàn tiền',
                    constraints:
                        const BoxConstraints(minWidth: 44, minHeight: 44),
                    visualDensity: VisualDensity.standard,
                    onPressed: () async {
                      try {
                        await Clipboard.setData(
                          ClipboardData(text: payoutRef),
                        );
                        if (context.mounted) {
                          showAppToast(
                            context,
                            message: 'Đã sao chép mã giao dịch hoàn',
                            icon: Icons.check_circle_rounded,
                            iconColor: KonniColors.success,
                          );
                        }
                      } catch (_) {
                        if (context.mounted) {
                          showAppToast(
                            context,
                            message: 'Chưa sao chép được mã lúc này',
                            icon: Icons.error_outline_rounded,
                            iconColor: KonniColors.danger,
                          );
                        }
                      }
                    },
                    icon: const Icon(
                      Icons.copy_rounded,
                      size: 16,
                      color: KonniColors.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          if (latestTime.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Cập nhật $latestTime',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: KonniColors.inkMuted,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ReturnMiniStepper extends StatelessWidget {
  const _ReturnMiniStepper({
    required this.step,
    required this.isCompleted,
  });

  final int step;
  final bool isCompleted;

  static const _labels = ['Tiếp nhận', 'Đã duyệt', 'Hoàn tất'];

  @override
  Widget build(BuildContext context) {
    final activeColor = isCompleted ? KonniColors.success : KonniColors.brand;
    return Row(
      children: [
        for (var i = 0; i < _labels.length; i++) ...[
          if (i > 0)
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.only(bottom: 18),
                color: i <= step ? activeColor : KonniColors.border,
              ),
            ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i <= step ? activeColor : KonniColors.canvas,
                  border: Border.all(
                    color: i <= step ? activeColor : KonniColors.borderStrong,
                    width: 1.5,
                  ),
                ),
                child: i < step || isCompleted
                    ? const Icon(
                        Icons.check_rounded,
                        size: 12,
                        color: Colors.white,
                      )
                    : (i == step
                        ? Center(
                            child: Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                            ),
                          )
                        : null),
              ),
              const SizedBox(height: 4),
              Text(
                _labels[i],
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: i <= step ? FontWeight.w600 : FontWeight.w400,
                  color: i <= step
                      ? KonniColors.ink
                      : KonniColors.inkMuted,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
