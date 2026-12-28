// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import 'api.dart';
import 'catalog.dart';
import 'purchase_ui.dart';
import 'shop.dart';

/// Formats a compact badge label for a voucher ticket stub (e.g. "FREESHIP", "-15%", "-30K").
String voucherStubLabel(Json offer) {
  final type = str(offer['type'] ?? offer['promo_type']).toLowerCase();
  final rawVal = (type == 'percent' || type == 'percentage')
      ? (integer(offer['percent']) > 0
          ? offer['percent']
          : offer['value'] ??
              offer['discount_value'] ??
              offer['amount'] ??
              offer['discount'])
      : (integer(offer['fixedAmount']) > 0
          ? offer['fixedAmount']
          : offer['value'] ??
              offer['discount_value'] ??
              offer['amount'] ??
              offer['discount']);
  final value = integer(rawVal);
  if (type == 'freeship' || type == 'free_shipping') return 'FREESHIP';
  if (type == 'percent' || type == 'percentage') {
    return value > 0 ? '-$value%' : 'GIẢM %';
  }
  if (value >= 1000) {
    final k = (value / 1000).round();
    return '-${k}K';
  }
  final title = str(offer['title']).toUpperCase();
  if (title.contains('FREESHIP') || title.contains('MIỄN PHÍ')) {
    return 'FREESHIP';
  }
  return 'ƯU ĐÃI';
}

/// Ticket-stub voucher card with top/bottom circular notches and dashed perforation.
class VoucherTicketCard extends StatelessWidget {
  const VoucherTicketCard({
    super.key,
    required this.shop,
    required this.offer,
    this.compact = false,
    this.selected = false,
    this.ineligible = false,
    this.ineligibleReason,
    this.actionLabel,
    this.onAction,
    this.onIneligibleTap,
  });

  final Shop shop;
  final Json offer;
  final bool compact;
  final bool selected;
  final bool ineligible;
  final String? ineligibleReason;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onIneligibleTap;

  @override
  Widget build(BuildContext context) {
    final code = str(offer['code']).trim().toUpperCase();
    final minimum =
        integer(offer['minimum'] ?? offer['min_subtotal_vnd'] ?? offer['minOrder']);
    final maximum = integer(offer['maximum'] ?? offer['max_discount_vnd']);
    final saved = shop.isVoucherSaved(code);
    final stubText = voucherStubLabel(offer);
    final isFreeship = stubText == 'FREESHIP';
    final stubBg = ineligible
        ? const Color(0xff9ca3af)
        : (isFreeship ? const Color(0xff16794f) : brand);
    final title = str(offer['title']).trim().isNotEmpty
        ? str(offer['title']).trim()
        : (isFreeship ? 'Miễn phí giao hàng' : 'Mã $code');
    final condition = minimum > 0
        ? 'Đơn từ ${vnd(minimum)}${maximum > 0 && !compact ? ' · Tối đa ${vnd(maximum)}' : ''}'
        : 'Áp dụng cho mọi đơn hàng';

    final btnText = ineligible
        ? (actionLabel ?? 'Chưa đủ ĐK')
        : (actionLabel ?? (saved ? 'Đã lưu' : 'Lưu mã'));
    final btnDisabled = !ineligible && onAction == null && (shop.checkoutLocked || saved);

    return ClipPath(
      clipper: _TicketNotchClipper(stubWidth: compact ? 64 : 76),
      child: InkWell(
        onTap: ineligible ? onIneligibleTap : null,
        child: Container(
          decoration: BoxDecoration(
            color: ineligible
                ? const Color(0xfff4f5f7)
                : (selected ? const Color(0xfff4f5f7) : Colors.white),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: ineligible
                  ? const Color(0xffe5e7eb)
                  : (selected ? brand : const Color(0xffe5e7eb)),
              width: !ineligible && selected ? 1.3 : 1,
            ),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: compact ? 64 : 76,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                  color: stubBg,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isFreeship
                            ? Icons.local_shipping_outlined
                            : Icons.confirmation_number_outlined,
                        color: Colors.white,
                        size: compact ? 16 : 18,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        stubText,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: compact ? 10 : 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ),
                CustomPaint(
                  size: const Size(1, double.infinity),
                  painter: _DashedVerticalDividerPainter(
                    color: const Color(0xffe5e7eb),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                        compact ? 10 : 12, 8, compact ? 8 : 10, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                title,
                                maxLines: compact ? 1 : 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: compact ? 12.5 : 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: ineligible
                                      ? const Color(0xff6b7280)
                                      : const Color(0xff111827),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                condition,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: ineligible
                                      ? const Color(0xff9ca3af)
                                      : const Color(0xff6b7280),
                                ),
                              ),
                              if (!compact && code.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  'Mã: $code',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: ineligible
                                        ? const Color(0xff9ca3af)
                                        : brand,
                                  ),
                                ),
                              ],
                              if (ineligible &&
                                  (ineligibleReason ?? '').isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Padding(
                                      padding: EdgeInsets.only(top: 1),
                                      child: Icon(
                                        Icons.info_outline_rounded,
                                        size: 12.5,
                                        color: Color(0xffb45309),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        ineligibleReason!,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xffb45309),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        SizedBox(
                          height: 30,
                          child: FilledButton(
                            onPressed: ineligible
                                ? onIneligibleTap
                                : btnDisabled
                                    ? null
                                    : () async {
                                        if (onAction != null) {
                                          onAction!();
                                          return;
                                        }
                                        await shop.saveVoucher(code);
                                        if (!context.mounted) return;
                                        showAppToast(
                                          context,
                                          message:
                                              'Đã lưu mã $code — tự áp khi thanh toán',
                                          icon:
                                              Icons.confirmation_number_outlined,
                                        );
                                      },
                            style: FilledButton.styleFrom(
                              backgroundColor: ineligible
                                  ? const Color(0xffe5e7eb)
                                  : (saved && actionLabel == null
                                      ? const Color(0xfff3f4f6)
                                      : brand),
                              foregroundColor: ineligible
                                  ? const Color(0xff6b7280)
                                  : (saved && actionLabel == null
                                      ? const Color(0xff6b7280)
                                      : Colors.white),
                              disabledBackgroundColor: const Color(0xfff3f4f6),
                              disabledForegroundColor: const Color(0xff6b7280),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              minimumSize: const Size(64, 30),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(99),
                              ),
                              elevation: 0,
                            ),
                            child: Text(
                              btnText,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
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

/// Horizontal 1-tap Voucher Wallet strip for Home & Product Detail.
class VoucherTicketStrip extends StatelessWidget {
  const VoucherTicketStrip({
    super.key,
    required this.shop,
    this.title = 'Kho Voucher 1 chạm',
    this.compact = false,
    this.product,
    this.productQty = 1,
  });

  final Shop shop;
  final String title;
  final bool compact;
  final Product? product;
  final int productQty;

  @override
  Widget build(BuildContext context) {
    final promos = shop.catalog?.promotions ?? const <Json>[];
    if (promos.isEmpty) return const SizedBox.shrink();

    final qty = productQty < 1 ? 1 : productQty;
    final quantities = product != null ? {product!.id: qty} : null;
    final subtotal = product != null ? product!.price * qty : shop.subtotal;

    final entries = <(Json offer, VoucherEligibility? check)>[
      for (final offer in promos)
        (
          offer,
          product != null
              ? shop.evaluateVoucherEligibility(
                  offer,
                  orderSubtotal: subtotal,
                  quantities: quantities,
                )
              : null,
        ),
    ]..sort((a, b) {
        if (product != null && a.$2!.eligible != b.$2!.eligible) {
          return a.$2!.eligible ? -1 : 1;
        }
        final aSaved = shop.isVoucherSaved(str(a.$1['code']));
        final bSaved = shop.isVoucherSaved(str(b.$1['code']));
        if (aSaved != bSaved) return aSaved ? 1 : -1;
        return integer(a.$1['minimum']).compareTo(integer(b.$1['minimum']));
      });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.confirmation_number_outlined,
                size: 16, color: brand),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: compact ? 13.5 : 15,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xff111827),
                ),
              ),
            ),
            InkWell(
              onTap: () => showVoucherPickerSheet(
                context,
                shop,
                subtotal: product != null ? subtotal : null,
                quantities: quantities,
              ),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  promos.length > 1
                      ? 'Xem ${promos.length} mã ưu đãi'
                      : 'Chi tiết',
                  style: const TextStyle(
                    fontSize: 12,
                    color: brand,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (entries.length == 1)
          VoucherTicketCard(
            shop: shop,
            offer: entries.first.$1,
            compact: compact,
            ineligible: entries.first.$2 != null && !entries.first.$2!.eligible,
            ineligibleReason: entries.first.$2?.reason,
            onIneligibleTap: entries.first.$2 != null
                ? () => showVoucherPickerSheet(
                      context,
                      shop,
                      subtotal: product != null ? subtotal : null,
                      quantities: quantities,
                    )
                : null,
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < entries.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  SizedBox(
                    width: compact ? 268 : 284,
                    child: VoucherTicketCard(
                      shop: shop,
                      offer: entries[i].$1,
                      compact: true,
                      ineligible: entries[i].$2 != null &&
                          !entries[i].$2!.eligible,
                      ineligibleReason: entries[i].$2?.reason,
                      onIneligibleTap: entries[i].$2 != null
                          ? () => showVoucherPickerSheet(
                                context,
                                shop,
                                subtotal: product != null ? subtotal : null,
                                quantities: quantities,
                              )
                          : null,
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

Future<void> showVoucherPickerSheet(
  BuildContext context,
  Shop shop, {
  int? subtotal,
  Map<String, int>? quantities,
  bool usingPoints = false,
  String? activeCode,
  ValueChanged<String>? onSelectCode,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: SafeArea(
        child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: ListenableBuilder(
          listenable: shop,
          builder: (ctx, _) {
            final promos = shop.catalog?.promotions ?? const <Json>[];
            final personalVouchers = shop.memberRedeemedVouchers;
            final personalCodes = {
              for (final p in personalVouchers)
                str(p['code']).trim().toUpperCase(),
            };
            final effectiveSubtotal = subtotal ?? shop.subtotal;
            final evaluateItems = onSelectCode != null ||
                (quantities != null && quantities.isNotEmpty) ||
                effectiveSubtotal > 0;
            final personalEvaluations = <(Json offer, VoucherEligibility check)>[
              for (final offer in personalVouchers)
                (
                  offer,
                  evaluateItems
                      ? shop.evaluateVoucherEligibility(
                          offer,
                          orderSubtotal: effectiveSubtotal,
                          quantities: quantities,
                          usingPoints: usingPoints,
                        )
                      : const VoucherEligibility(
                          eligible: true,
                          eligibleSubtotal: 0,
                        ),
                ),
            ]..sort((a, b) {
                if (a.$2.eligible != b.$2.eligible) {
                  return a.$2.eligible ? -1 : 1;
                }
                return integer(a.$1['minimum'])
                    .compareTo(integer(b.$1['minimum']));
              });
            final evaluations = <(Json offer, VoucherEligibility check)>[
              for (final offer in promos)
                if (!personalCodes
                    .contains(str(offer['code']).trim().toUpperCase()))
                  (
                    offer,
                    evaluateItems
                        ? shop.evaluateVoucherEligibility(
                            offer,
                            orderSubtotal: effectiveSubtotal,
                            quantities: quantities,
                            usingPoints: usingPoints,
                          )
                        : const VoucherEligibility(
                            eligible: true,
                            eligibleSubtotal: 0,
                          ),
                  ),
            ]..sort((a, b) {
                if (a.$2.eligible != b.$2.eligible) {
                  return a.$2.eligible ? -1 : 1;
                }
                return integer(a.$1['minimum'])
                    .compareTo(integer(b.$1['minimum']));
              });
            final best = effectiveSubtotal > 0
                ? shop.bestVoucherFor(
                    effectiveSubtotal,
                    quantities: quantities,
                    usingPoints: usingPoints,
                  )
                : null;
            final bestCode = str(best?['code']).trim().toUpperCase();
            final anyEligible = personalEvaluations.any((e) => e.$2.eligible) ||
                evaluations.any((e) => e.$2.eligible);

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Ưu đãi của cửa hàng',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: Color(0xff111827),
                        ),
                      ),
                    ),
                    if (onSelectCode != null &&
                        (activeCode ?? '').trim().isNotEmpty)
                      TextButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          onSelectCode('');
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: brand,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          'Bỏ mã',
                          style: TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                    IconButton(
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                if (onSelectCode != null) ...[
                  _ManualVoucherBar(
                    initialCode: (activeCode ?? '').trim().toUpperCase(),
                    onApply: (code) {
                      Navigator.pop(ctx);
                      onSelectCode(code);
                    },
                  ),
                  const SizedBox(height: 10),
                ],
                if (bestCode.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xffeef9f3),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xffb8e6cd)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.auto_awesome_rounded,
                              size: 15, color: Color(0xff16794f)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Gợi ý lợi nhất cho đơn này: $bestCode',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xff16794f),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (evaluateItems && promos.isNotEmpty && !anyEligible)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xfffff7ed),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xfffed7aa)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.info_outline_rounded,
                              size: 15, color: Color(0xffb45309)),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Sản phẩm hiện tại chưa đủ điều kiện áp các mã giảm giá bên dưới.',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xff9a3412),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (personalEvaluations.isNotEmpty) ...[
                          const Padding(
                            padding: EdgeInsets.only(bottom: 8),
                            child: Text(
                              'Voucher đổi từ điểm của bạn',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: brand,
                              ),
                            ),
                          ),
                          for (var i = 0;
                              i < personalEvaluations.length;
                              i++) ...[
                            if (i > 0) const SizedBox(height: 10),
                            Builder(builder: (_) {
                              final offer = personalEvaluations[i].$1;
                              final check = personalEvaluations[i].$2;
                              final code =
                                  str(offer['code']).trim().toUpperCase();
                              final isSelected = check.eligible &&
                                  activeCode != null &&
                                  activeCode.trim().toUpperCase() == code;
                              return VoucherTicketCard(
                                shop: shop,
                                offer: offer,
                                selected: isSelected,
                                ineligible: !check.eligible,
                                ineligibleReason: check.reason,
                                actionLabel: !check.eligible
                                    ? 'Chưa đủ ĐK'
                                    : onSelectCode != null
                                        ? (isSelected ? 'Đang dùng' : 'Dùng mã')
                                        : null,
                                onAction: check.eligible && onSelectCode != null
                                    ? () {
                                        Navigator.pop(ctx);
                                        onSelectCode(code);
                                      }
                                    : null,
                                onIneligibleTap: !check.eligible
                                    ? () => showAppToast(
                                          ctx,
                                          message:
                                              'Mã $code không đủ điều kiện: ${check.reason}',
                                          icon: Icons.info_outline_rounded,
                                          iconColor: brand,
                                        )
                                    : null,
                              );
                            }),
                          ],
                          if (evaluations.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            const Padding(
                              padding: EdgeInsets.only(bottom: 8),
                              child: Text(
                                'Ưu đãi của cửa hàng',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xff4b5563),
                                ),
                              ),
                            ),
                          ],
                        ],
                        for (var i = 0; i < evaluations.length; i++) ...[
                          if (i > 0) const SizedBox(height: 10),
                          Builder(builder: (_) {
                            final offer = evaluations[i].$1;
                            final check = evaluations[i].$2;
                            final code =
                                str(offer['code']).trim().toUpperCase();
                            final isSelected = check.eligible &&
                                activeCode != null &&
                                activeCode.trim().toUpperCase() == code;
                            return VoucherTicketCard(
                              shop: shop,
                              offer: offer,
                              selected: check.eligible &&
                                  (isSelected || code == bestCode),
                              ineligible: !check.eligible,
                              ineligibleReason: check.reason,
                              actionLabel: !check.eligible
                                  ? 'Chưa đủ ĐK'
                                  : onSelectCode != null
                                      ? (isSelected ? 'Đang dùng' : 'Dùng mã')
                                      : null,
                              onAction: check.eligible && onSelectCode != null
                                  ? () {
                                      Navigator.pop(ctx);
                                      onSelectCode(code);
                                    }
                                  : null,
                              onIneligibleTap: !check.eligible
                                  ? () => showAppToast(
                                        ctx,
                                        message:
                                            'Mã $code không đủ điều kiện: ${check.reason}',
                                        icon: Icons.info_outline_rounded,
                                        iconColor: brand,
                                      )
                                  : null,
                            );
                          }),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Mã đã lưu sẽ được tự động chọn mức giảm lợi nhất khi thanh toán.',
                  style: TextStyle(color: Color(0xff6b7280), fontSize: 12),
                ),
              ],
            );
          },
        ),
      ),
    ),
    ),
  );
}

class _ManualVoucherBar extends StatefulWidget {
  const _ManualVoucherBar({
    required this.initialCode,
    required this.onApply,
  });

  final String initialCode;
  final ValueChanged<String> onApply;

  @override
  State<_ManualVoucherBar> createState() => _ManualVoucherBarState();
}

class _ManualVoucherBarState extends State<_ManualVoucherBar> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initialCode);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    widget.onApply(_ctrl.text.trim().toUpperCase());
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _ctrl,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: 'Nhập mã ưu đãi (VD: KONNI20)',
              isDense: true,
              filled: true,
              fillColor: const Color(0xfff4f5f7),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xffe5e7eb)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xffe5e7eb)),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(
            backgroundColor: brand,
            foregroundColor: Colors.white,
            elevation: 0,
            minimumSize: const Size(86, 42),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: const Text('Áp dụng',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}

/// Contextual cross-sell engine using real catalog products.
/// Example pairings:
/// - Sữa Meiji / Morinaga / Glico -> Bình sữa Pigeon, Nước rửa bình, Ăn dặm, Khăn ướt
/// - Bỉm Merries / Moony -> Khăn ướt, Sữa tắm gội Pigeon, Kem hăm, Nước giặt
class CrossSellOffer {
  const CrossSellOffer({
    required this.product,
    this.ruleId,
    this.dealDiscountType = 'none',
    this.dealDiscountValue = 0,
  });

  final Product product;
  final String? ruleId;
  final String dealDiscountType;
  final int dealDiscountValue;

  int get dealPrice {
    if (dealDiscountType == 'percent' && dealDiscountValue > 0) {
      final disc = (product.price * dealDiscountValue / 100).round();
      return (product.price - disc).clamp(0, product.price);
    }
    if (dealDiscountType == 'fixed' && dealDiscountValue > 0) {
      return (product.price - dealDiscountValue).clamp(0, product.price);
    }
    return product.price;
  }

  bool get hasDeal => dealPrice < product.price;
}

class SmartCrossSellPlan {
  const SmartCrossSellPlan({
    this.title,
    this.subtitle,
    this.offers = const [],
  });

  final String? title;
  final String? subtitle;
  final List<CrossSellOffer> offers;
}

bool _crossSellRuleInSchedule(Json rule, DateTime now) {
  final rawStart = str(rule['startsAt'] ?? rule['starts_at']).trim();
  if (rawStart.isNotEmpty) {
    final start = DateTime.tryParse(rawStart);
    if (start != null && start.isAfter(now)) return false;
  }
  final rawEnd = str(rule['expiresAt'] ?? rule['expires_at']).trim();
  if (rawEnd.isNotEmpty) {
    final end = DateTime.tryParse(rawEnd);
    if (end != null && !end.isAfter(now)) return false;
  }
  return true;
}

SmartCrossSellPlan resolveSmartCrossSell(
  Shop shop,
  Iterable<Product> anchors, {
  Set<String> excludeIds = const {},
  int limit = 6,
  String displayScope = 'both',
}) {
  final anchorList = anchors.toList();
  if (anchorList.isEmpty || shop.products.isEmpty) {
    return const SmartCrossSellPlan();
  }

  final excluded = <String>{
    ...excludeIds,
    for (final a in anchorList) a.id,
  };
  final anchorGroups = <String>{
    for (final a in anchorList)
      if (a.groupId.isNotEmpty) a.groupId,
  };

  final combinedText = anchorList
      .map((a) => '${a.name} ${a.brand} ${a.tags.join(' ')} ${a.categoryId}')
      .join(' ')
      .toLowerCase();

  final now = DateTime.now();
  final prioritized = <CrossSellOffer>[];
  final addedIds = <String>{...excluded};
  String? matchedTitle;
  String? matchedSubtitle;
  final adminRules = shop.catalog?.crossSellRules ?? const <Json>[];

  for (final rule in adminRules) {
    final ruleScope = str(rule['displayScope'] ?? rule['display_scope']).trim();
    if (ruleScope.isNotEmpty &&
        ruleScope != 'both' &&
        displayScope != 'both' &&
        ruleScope != displayScope) {
      continue;
    }
    if (!_crossSellRuleInSchedule(rule, now)) continue;

    final anchorProdId = str(rule['anchorProductId'] ?? rule['anchor_product_id']);
    final rawCats = rule['anchorCategoryIds'] ?? rule['anchor_category_ids'];
    final anchorCats = rawCats is List
        ? rawCats.map((e) => str(e).trim()).where((e) => e.isNotEmpty).toList()
        : const <String>[];
    final rawKeywords = rule['anchorKeywords'] ?? rule['anchor_keywords'];
    final keywords = rawKeywords is List
        ? rawKeywords.map((e) => str(e).trim().toLowerCase()).where((e) => e.isNotEmpty).toList()
        : const <String>[];
    final matchesAnchor =
        (anchorProdId.isNotEmpty && anchorList.any((a) => a.id == anchorProdId)) ||
        (anchorCats.isNotEmpty &&
            anchorList.any(
                (a) => a.categoryId.isNotEmpty && anchorCats.contains(a.categoryId))) ||
        (keywords.isNotEmpty && keywords.any((kw) => combinedText.contains(kw)));
    if (!matchesAnchor) continue;

    final ruleId = str(rule['id']).trim();
    final dealType =
        str(rule['dealDiscountType'] ?? rule['deal_discount_type']).trim();
    final dealValue =
        integer(rule['dealDiscountValue'] ?? rule['deal_discount_value']);
    final rawSuggested = rule['suggestedProductIds'] ?? rule['suggested_product_ids'];
    if (rawSuggested is List) {
      for (final rawId in rawSuggested) {
        final pid = str(rawId);
        if (pid.isEmpty || addedIds.contains(pid)) continue;
        final prod = shop.product(pid);
        if (prod != null && prod.stock > 0 && prod.purchasable) {
          if (matchedTitle == null) {
            final t = str(rule['title']).trim();
            final s = str(rule['subtitle']).trim();
            if (t.isNotEmpty) matchedTitle = t;
            if (s.isNotEmpty) matchedSubtitle = s;
          }
          prioritized.add(CrossSellOffer(
            product: prod,
            ruleId: ruleId.isNotEmpty ? ruleId : null,
            dealDiscountType: dealType.isNotEmpty ? dealType : 'none',
            dealDiscountValue: dealValue,
          ));
          addedIds.add(pid);
          if (prioritized.length >= limit) {
            return SmartCrossSellPlan(
              title: matchedTitle,
              subtitle: matchedSubtitle,
              offers: prioritized,
            );
          }
        }
      }
    }
  }

  if (shop.catalog?.crossSellFallbackEnabled == false) {
    return SmartCrossSellPlan(
      title: matchedTitle,
      subtitle: matchedSubtitle,
      offers: prioritized.take(limit).toList(),
    );
  }

  final targetKeywords = <String>[];
  if (combinedText.contains('sữa') ||
      combinedText.contains('meiji') ||
      combinedText.contains('morinaga') ||
      combinedText.contains('glico') ||
      combinedText.contains('ezcube')) {
    targetKeywords.addAll([
      'bình',
      'pigeon',
      'rửa bình',
      'núm',
      'ăn dặm',
      'wakodo',
      'khăn',
      'bỉm',
    ]);
  }
  if (combinedText.contains('bỉm') ||
      combinedText.contains('tã') ||
      combinedText.contains('merries') ||
      combinedText.contains('moony') ||
      combinedText.contains('goon')) {
    targetKeywords.addAll([
      'khăn',
      'tắm',
      'gội',
      'pigeon',
      'hăm',
      'giặt',
      'sữa',
      'ăn dặm',
    ]);
  }
  if (combinedText.contains('tắm') ||
      combinedText.contains('gội') ||
      combinedText.contains('mỹ phẩm') ||
      combinedText.contains('dưỡng') ||
      combinedText.contains('kem')) {
    targetKeywords.addAll([
      'khăn',
      'bỉm',
      'giặt',
      'kao',
      'rửa',
      'chăm sóc',
      'sữa',
    ]);
  }
  if (targetKeywords.isEmpty) {
    targetKeywords.addAll([
      'khăn',
      'pigeon',
      'wakodo',
      'ăn dặm',
      'kao',
      'bình',
      'tắm',
    ]);
  }

  final candidates = shop.products
      .where((p) =>
          p.stock > 0 &&
          p.purchasable &&
          !addedIds.contains(p.id) &&
          (p.groupId.isEmpty || !anchorGroups.contains(p.groupId)))
      .toList();

  int scoreOf(Product p) {
    final text =
        '${p.name} ${p.brand} ${p.tags.join(' ')} ${p.categoryId}'.toLowerCase();
    var score = 0;
    for (var i = 0; i < targetKeywords.length; i++) {
      if (text.contains(targetKeywords[i])) {
        score += (targetKeywords.length - i) * 10;
      }
    }
    final sameCat = anchorList.any(
        (a) => a.categoryId.isNotEmpty && a.categoryId == p.categoryId);
    if (!sameCat) score += 8;
    if (p.originalPrice > p.price) score += 6;
    if (p.ratingCount > 0) score += 3;
    return score;
  }

  candidates.sort((a, b) => scoreOf(b).compareTo(scoreOf(a)));
  return SmartCrossSellPlan(
    title: matchedTitle,
    subtitle: matchedSubtitle,
    offers: [
      ...prioritized,
      for (final c in candidates) CrossSellOffer(product: c),
    ].take(limit).toList(),
  );
}

/// Japanese-style contextual cross-sell product selection:
/// - Sữa bột -> Bình sữa, Ăn dặm, Khăn ướt, Bỉm
/// - Bỉm tã -> Khăn ướt, Sữa tắm gội, Chăm sóc da bé, Nước giặt
/// - Mỹ phẩm / Chăm sóc da -> Tẩy trang, Sữa rửa mặt, Kem chống nắng, Gia dụng Nhật
List<Product> smartCrossSellProducts(
  Shop shop,
  Iterable<Product> anchors, {
  Set<String> excludeIds = const {},
  int limit = 6,
  String displayScope = 'both',
}) =>
    resolveSmartCrossSell(
      shop,
      anchors,
      excludeIds: excludeIds,
      limit: limit,
      displayScope: displayScope,
    ).offers.map((o) => o.product).toList();

/// Japanese Minimalist horizontal cross-sell strip ("Mua kèm deal sốc / Thường mua cùng nhau").
class SmartCrossSellSection extends StatelessWidget {
  const SmartCrossSellSection({
    super.key,
    required this.shop,
    this.products = const [],
    this.offers,
    this.title = 'Thường mua cùng nhau',
    this.subtitle = 'Gợi ý ghép đơn tiện lợi, tiết kiệm phí giao',
  });

  final Shop shop;
  final List<Product> products;
  final List<CrossSellOffer>? offers;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final effectiveOffers = offers ??
        [for (final p in products) CrossSellOffer(product: p)];
    if (effectiveOffers.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.auto_awesome_outlined, size: 17, color: brand),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Color(0xff111827),
                    ),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xff6b7280),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < effectiveOffers.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                _CrossSellCard(shop: shop, offer: effectiveOffers[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CrossSellCard extends StatelessWidget {
  const _CrossSellCard({required this.shop, required this.offer});
  final Shop shop;
  final CrossSellOffer offer;

  @override
  Widget build(BuildContext context) {
    final product = offer.product;
    final inCart = shop.cart[product.id] ?? 0;
    final displayPrice = offer.dealPrice;
    final hasDeal = offer.hasDeal;
    final comparePrice = hasDeal
        ? product.price
        : (product.originalPrice > product.price ? product.originalPrice : 0);
    final discountPct = comparePrice > displayPrice && comparePrice > 0
        ? ((1 - displayPrice / comparePrice) * 100).floor()
        : 0;
    final badgeText = hasDeal
        ? (offer.dealDiscountType == 'percent' && offer.dealDiscountValue > 0
            ? '-${offer.dealDiscountValue}% Deal'
            : '-${((product.price - displayPrice) / 1000).round()}K Deal')
        : (discountPct > 0 ? '-$discountPct%' : '');

    return SizedBox(
      width: 148,
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: Color(0xffe5e7eb)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => pushProduct(context, shop, product),
              child: Stack(
                children: [
                  Container(
                    height: 92,
                    width: double.infinity,
                    color: const Color(0xfff4f5f7),
                    padding: const EdgeInsets.all(6),
                    child: ProductImage(src: product.image, fit: BoxFit.contain),
                  ),
                  if (badgeText.isNotEmpty)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: brand,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          badgeText,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 7, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: () => pushProduct(context, shop, product),
                    child: SizedBox(
                      height: 32,
                      child: Text(
                        product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          color: Color(0xff111827),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          vnd(displayPrice),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: brand,
                          ),
                        ),
                      ),
                      if (hasDeal) ...[
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            vnd(product.price),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: Color(0xff9ca3af),
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    height: 30,
                    child: OutlinedButton(
                      onPressed: shop.checkoutLocked || inCart >= product.stock
                          ? null
                          : () async {
                              final result = await shop.addToCart(
                                product.id,
                                1,
                                expectedBranch: shop.catalog?.branchId ?? '',
                                expectedPrice: product.price,
                                expectedUnit: product.displayUnit,
                                crossSellRuleId: offer.ruleId,
                              );
                              if (!context.mounted || result.quantity <= 0) {
                                return;
                              }
                              showAddedToCartToast(
                                context,
                                productName: product.name,
                                addedQuantity: result.quantity,
                                totalInCart: shop.count,
                              );
                            },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: brand,
                        side: const BorderSide(color: Color(0xffe5e7eb)),
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(
                        inCart > 0 ? 'Đã thêm ($inCart)' : '+ Mua kèm',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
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
    );
  }
}

class _TicketNotchClipper extends CustomClipper<Path> {
  const _TicketNotchClipper({required this.stubWidth});
  final double stubWidth;

  @override
  Path getClip(Size size) {
    const r = 6.0;
    final x = stubWidth.clamp(r * 2, size.width - r * 2);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Offset.zero & size, const Radius.circular(10)));
    final topNotch = Path()
      ..addOval(Rect.fromCircle(center: Offset(x, 0), radius: r));
    final bottomNotch = Path()
      ..addOval(Rect.fromCircle(center: Offset(x, size.height), radius: r));
    return Path.combine(
      PathOperation.difference,
      Path.combine(PathOperation.difference, path, topNotch),
      bottomNotch,
    );
  }

  @override
  bool shouldReclip(covariant _TicketNotchClipper oldClipper) =>
      oldClipper.stubWidth != stubWidth;
}

class _DashedVerticalDividerPainter extends CustomPainter {
  const _DashedVerticalDividerPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    const dash = 4.0;
    const gap = 3.0;
    var y = 8.0;
    while (y < size.height - 8) {
      canvas.drawLine(Offset(0, y), Offset(0, y + dash), paint);
      y += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedVerticalDividerPainter oldDelegate) =>
      oldDelegate.color != color;
}
