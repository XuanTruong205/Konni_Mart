// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'cart.dart' show CartRoute;
import 'catalog.dart' show ProductImage, pushProduct;
import 'purchase_ui.dart';
import 'shop.dart';

/// Returns all variants sharing [product.groupId], or `[product]` if standalone.
List<Product> variantsForProduct(Shop shop, Product product) {
  final groupId = product.groupId.trim();
  if (groupId.isEmpty) return [product];
  final matches =
      shop.products.where((p) => p.groupId.trim() == groupId).toList();
  if (matches.isEmpty) return [product];
  if (!matches.any((p) => p.id == product.id)) {
    matches.insert(0, product);
  }
  return matches;
}

/// Smart quick-add: opens [showQuickAddSheet] when multiple variants exist
/// (e.g. diaper sizes / milk stages); otherwise adds 1 unit directly.
Future<void> handleSmartQuickAdd(
  BuildContext context, {
  required Shop shop,
  required Product product,
}) async {
  if (shop.checkoutLocked) {
    showAppToast(
      context,
      message: 'Hãy kiểm tra đơn đang gửi trước khi mua tiếp.',
      icon: Icons.info_outline_rounded,
      iconColor: KonniColors.gold,
    );
    return;
  }
  if (shop.catalog?.acceptingOrders != true) {
    showAppToast(
      context,
      message: 'Cửa hàng đang tạm ngưng nhận đơn mới.',
      icon: Icons.info_outline_rounded,
      iconColor: KonniColors.gold,
    );
    return;
  }

  final variants = variantsForProduct(shop, product);
  if (variants.length > 1) {
    await showQuickAddSheet(context, shop: shop, initialProduct: product);
    return;
  }

  final branch = shop.catalog?.branchId;
  if (branch == null) return;
  try {
    HapticFeedback.lightImpact();
    final result = await shop.addToCart(
      product.id,
      1,
      expectedBranch: branch,
      expectedPrice: product.price,
      expectedUnit: product.unit,
    );
    if (!context.mounted) return;
    showAddedToCartToast(
      context,
      productName: product.name,
      addedQuantity: result.quantity,
      totalInCart: shop.cart[product.id],
      onViewCart: () => Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => CartRoute(shop: shop)),
      ),
    );
  } catch (e) {
    if (!context.mounted) return;
    showAppToast(
      context,
      message: e.toString(),
      icon: Icons.error_outline_rounded,
      iconColor: KonniColors.danger,
    );
  }
}

/// Video-inspired rounded bottom sheet for rapid variant selection and add-to-cart.
Future<void> showQuickAddSheet(
  BuildContext context, {
  required Shop shop,
  required Product initialProduct,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: KonniColors.canvas,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KonniRadius.sheetLarge),
        ),
      ),
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (_) => _QuickAddSheet(
        shop: shop,
        initialProduct: initialProduct,
      ),
    );

class _QuickAddSheet extends StatefulWidget {
  const _QuickAddSheet({
    required this.shop,
    required this.initialProduct,
  });

  final Shop shop;
  final Product initialProduct;

  @override
  State<_QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends State<_QuickAddSheet> {
  late Product _selected;
  late List<Product> _variants;
  int _qty = 1;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _variants = variantsForProduct(widget.shop, widget.initialProduct);
    _selected = _variants.firstWhere(
      (p) => p.id == widget.initialProduct.id,
      orElse: () => _variants.first,
    );
  }

  int get _inCart => widget.shop.cart[_selected.id] ?? 0;

  int get _maxAddable {
    final remaining = _selected.stock - _inCart;
    return remaining > 0 ? remaining : 0;
  }

  bool get _canBuy =>
      !_submitting &&
      !widget.shop.checkoutLocked &&
      widget.shop.catalog?.acceptingOrders == true &&
      _selected.purchasable &&
      _selected.stock > 0 &&
      _maxAddable > 0;

  void _selectVariant(Product variant) {
    if (variant.id == _selected.id) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selected = variant;
      final remaining = variant.stock - (widget.shop.cart[variant.id] ?? 0);
      _qty = remaining <= 0 ? 1 : _qty.clamp(1, remaining);
    });
  }

  Future<void> _submit() async {
    final branch = widget.shop.catalog?.branchId;
    if (!_canBuy || branch == null) return;
    setState(() => _submitting = true);
    try {
      HapticFeedback.lightImpact();
      final result = await widget.shop.addToCart(
        _selected.id,
        _qty,
        expectedBranch: branch,
        expectedPrice: _selected.price,
        expectedUnit: _selected.unit,
      );
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.pop();
      showAddedToCartToast(
        context,
        productName: _selected.name,
        addedQuantity: result.quantity,
        totalInCart: widget.shop.cart[_selected.id],
        onViewCart: () => nav.push<void>(
          MaterialPageRoute(builder: (_) => CartRoute(shop: widget.shop)),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showAppToast(
        context,
        message: e.toString(),
        icon: Icons.error_outline_rounded,
        iconColor: KonniColors.danger,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final discounted = _selected.originalPrice > _selected.price;
    final totalVnd = _selected.price * _qty;
    final ctaLabel = !_selected.purchasable
        ? 'Đang cập nhật quy cách'
        : _selected.stock <= 0
            ? 'Hết hàng'
            : _maxAddable <= 0
                ? 'Đã đạt tối đa tồn kho'
                : 'Thêm vào giỏ · ${vnd(totalVnd)}';

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 18,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Product summary row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(KonniRadius.productImage),
                child: ColoredBox(
                  color: KonniColors.surfaceStage,
                  child: SizedBox(
                    width: 76,
                    height: 76,
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: ProductImage(
                        src: _selected.image,
                        fit: BoxFit.contain,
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
                      _selected.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        color: KonniColors.ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    AnimatedSwitcher(
                      duration: reduceMotion ? Duration.zero : KonniMotion.fast,
                      child: Wrap(
                        key: ValueKey(_selected.id),
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            vnd(_selected.price),
                            style: KonniText.price(
                              fontSize: 17,
                              color: KonniColors.brand,
                            ),
                          ),
                          if (discounted)
                            Text(
                              vnd(_selected.originalPrice),
                              style: KonniText.price(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w400,
                                color: KonniColors.inkMuted,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _selected.stock > 0
                          ? 'Còn ${_selected.stock} ${_selected.displayUnit}'
                          : 'Tạm hết hàng',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: _selected.stock > 0
                            ? KonniColors.inkMuted
                            : KonniColors.danger,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (_selected.description.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              _selected.description.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: KonniColors.inkMuted,
              ),
            ),
          ],

          // Variant selector chips
          if (_variants.length > 1) ...[
            const SizedBox(height: 16),
            const Text(
              'Chọn phân loại',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: KonniColors.ink,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _variants.map((variant) {
                final selected = variant.id == _selected.id;
                final out = variant.stock <= 0 || !variant.purchasable;
                final label = variant.variantLabel.trim().isNotEmpty
                    ? variant.variantLabel.trim()
                    : variant.displayUnit;
                return ChoiceChip(
                  label: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  selected: selected,
                  showCheckmark: false,
                  onSelected: (_) => _selectVariant(variant),
                  backgroundColor: out
                      ? KonniColors.surfaceMuted
                      : KonniColors.surfaceStage,
                  selectedColor: KonniColors.brandSoft,
                  side: BorderSide(
                    color: selected
                        ? KonniColors.brand
                        : KonniColors.border,
                    width: selected ? 1.2 : 1,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(KonniRadius.chip),
                  ),
                  labelStyle: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected
                        ? KonniColors.brand
                        : out
                            ? KonniColors.inkSubtle
                            : KonniColors.ink,
                  ),
                );
              }).toList(),
            ),
          ],

          const SizedBox(height: 16),
          const Divider(height: 1, color: KonniColors.border),
          const SizedBox(height: 12),

          // Quantity stepper row
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Số lượng',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: KonniColors.ink,
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: KonniColors.surfaceStage,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: KonniColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Giảm số lượng',
                      constraints:
                          const BoxConstraints(minWidth: 44, minHeight: 44),
                      icon: const Icon(Icons.remove_rounded, size: 18),
                      onPressed: _qty > 1
                          ? () {
                              HapticFeedback.selectionClick();
                              setState(() => _qty--);
                            }
                          : null,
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
                      constraints:
                          const BoxConstraints(minWidth: 44, minHeight: 44),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      onPressed: _qty < _maxAddable
                          ? () {
                              HapticFeedback.selectionClick();
                              setState(() => _qty++);
                            }
                          : null,
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Thumb-zone primary CTA
          FilledButton(
            key: const Key('quick-add-submit'),
            onPressed: _canBuy ? _submit : null,
            style: FilledButton.styleFrom(
              backgroundColor: KonniColors.brand,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(KonniRadius.control),
              ),
            ),
            child: _submitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    ctaLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
          ),

          const SizedBox(height: 6),
          Center(
            child: TextButton(
              onPressed: () {
                final nav = Navigator.of(context);
                nav.pop();
                pushProduct(context, widget.shop, _selected);
              },
              child: const Text(
                'Xem chi tiết sản phẩm',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: KonniColors.inkSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
