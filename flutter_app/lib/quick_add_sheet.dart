// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'cart.dart' show CartRoute;
import 'catalog.dart' show ProductImage, pushProduct;
import 'motion_ui.dart';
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

/// Compact tactile corner quick-add control matching the reference video:
/// - When cart quantity is 0 (or SKU has multiple variants): renders a crisp
///   36×36 circular `+` button (with count badge if another variant is in cart).
/// - When a single-SKU item is in cart (`quantity > 0`): smoothly expands into
///   a floating pill stepper `[-  qty  +]` directly in the image corner.
class KonniCornerQuickAdd extends StatelessWidget {
  const KonniCornerQuickAdd({
    super.key,
    required this.shop,
    required this.product,
  });

  final Shop shop;
  final Product product;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final variants = variantsForProduct(shop, product);
    final isMultiVariant = variants.length > 1;
    final directQty = shop.cart[product.id] ?? 0;
    final groupQty = isMultiVariant
        ? variants.fold<int>(0, (sum, v) => sum + (shop.cart[v.id] ?? 0))
        : directQty;
    final locked =
        shop.checkoutLocked || shop.catalog?.acceptingOrders != true;
    final outOfStock = !product.purchasable ||
        (isMultiVariant
            ? variants.every((v) => v.stock <= 0 || !v.purchasable)
            : product.stock <= 0);

    if (outOfStock && groupQty == 0) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(999),
        ),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
          child: Text(
            'Hết hàng',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: KonniColors.inkMuted,
            ),
          ),
        ),
      );
    }

    Future<void> changeSingleQty(int next) async {
      final branch = shop.catalog?.branchId;
      if (locked || branch == null) return;
      try {
        HapticFeedback.selectionClick();
        if (next > directQty) {
          await shop.addToCart(
            product.id,
            next - directQty,
            expectedBranch: branch,
            expectedPrice: product.price,
            expectedUnit: product.unit,
          );
        } else {
          await shop.setQuantity(product.id, next);
        }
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

    final showInlineStepper = !isMultiVariant && directQty > 0;
    final atLimit = !isMultiVariant && directQty >= product.stock;

    return AnimatedSwitcher(
      duration: reduceMotion ? Duration.zero : KonniMotion.fast,
      switchInCurve: KonniMotion.curve,
      transitionBuilder: (child, anim) =>
          ScaleTransition(scale: anim, child: child),
      child: showInlineStepper
          ? DecoratedBox(
              key: ValueKey('stepper-${product.id}'),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x22111827),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Giảm số lượng',
                    constraints:
                        const BoxConstraints(minWidth: 34, minHeight: 34),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      directQty == 1
                          ? Icons.delete_outline_rounded
                          : Icons.remove_rounded,
                      size: 16,
                      color: KonniColors.ink,
                    ),
                    onPressed:
                        locked ? null : () => changeSingleQty(directQty - 1),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 20),
                    child: Text(
                      '$directQty',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: KonniColors.brand,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip:
                        atLimit ? 'Đã đạt số lượng còn lại' : 'Tăng số lượng',
                    constraints:
                        const BoxConstraints(minWidth: 34, minHeight: 34),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.add_rounded,
                      size: 16,
                      color: atLimit || locked
                          ? KonniColors.inkSubtle
                          : KonniColors.brand,
                    ),
                    onPressed: locked || atLimit
                        ? null
                        : () => changeSingleQty(directQty + 1),
                  ),
                ],
              ),
            )
          : Semantics(
              key: ValueKey('plus-${product.id}-$groupQty'),
              button: true,
              enabled: !locked,
              label: 'Thêm nhanh ${product.name}',
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: groupQty > 0
                          ? const Color(0x36c8102e)
                          : const Color(0x1f111827),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: IconButton(
                  key: ValueKey('quick-add-${product.id}'),
                  tooltip: 'Thêm vào giỏ',
                  constraints:
                      const BoxConstraints(minWidth: 36, minHeight: 36),
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    backgroundColor:
                        groupQty > 0 ? KonniColors.brand : Colors.white,
                    disabledBackgroundColor:
                        Colors.white.withValues(alpha: 0.65),
                    foregroundColor:
                        groupQty > 0 ? Colors.white : KonniColors.ink,
                    disabledForegroundColor: KonniColors.inkSubtle,
                    minimumSize: const Size(36, 36),
                    tapTargetSize: MaterialTapTargetSize.padded,
                    shape: const CircleBorder(),
                  ),
                  onPressed: locked
                      ? null
                      : () => handleSmartQuickAdd(
                            context,
                            shop: shop,
                            product: product,
                          ),
                  icon: groupQty > 0
                      ? Text(
                          '$groupQty',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        )
                      : const Icon(Icons.add_rounded, size: 20),
                ),
              ),
            ),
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
      barrierColor: const Color(0x73111827),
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
        18,
        2,
        18,
        MediaQuery.viewInsetsOf(context).bottom + 18,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Centered hero product stage (00:08 video layout)
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: ColoredBox(
              color: KonniColors.surfaceStage,
              child: SizedBox(
                height: 148,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: AnimatedSwitcher(
                          duration:
                              reduceMotion ? Duration.zero : KonniMotion.fast,
                          child: ProductImage(
                            key: ValueKey(_selected.image),
                            src: _selected.image,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Material(
                        color: Colors.white,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => Navigator.of(context).pop(),
                          child: const SizedBox(
                            width: 32,
                            height: 32,
                            child: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: KonniColors.inkSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Title + Price on the same header row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  _selected.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.25,
                    height: 1.25,
                    color: KonniColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  DuoPriceCounter(
                    text: vnd(_selected.price),
                    numericValue: _selected.price,
                    style: KonniText.price(
                      fontSize: 17.5,
                      color: KonniColors.brand,
                    ),
                  ),
                  if (discounted)
                    Text(
                      vnd(_selected.originalPrice),
                      style: KonniText.price(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: KonniColors.inkMuted,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 5),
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

          if (_selected.description.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              _selected.description.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: KonniColors.inkMuted,
              ),
            ),
          ],

          // Segmented pill variant selector (00:08 video style)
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
                  backgroundColor: KonniColors.surfaceMuted,
                  selectedColor: KonniColors.brand,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  labelStyle: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected
                        ? Colors.white
                        : out
                            ? KonniColors.inkSubtle
                            : KonniColors.ink,
                  ),
                );
              }).toList(),
            ),
          ],

          const SizedBox(height: 18),

          // Thumb-zone pill stepper + primary CTA row
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: KonniColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Giảm số lượng',
                      constraints:
                          const BoxConstraints(minWidth: 44, minHeight: 48),
                      icon: const Icon(Icons.remove_rounded, size: 18),
                      onPressed: _qty > 1
                          ? () {
                              HapticFeedback.selectionClick();
                              setState(() => _qty--);
                            }
                          : null,
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 26),
                      child: Center(
                        child: DuoPriceCounter(
                          text: '$_qty',
                          numericValue: _qty,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: KonniColors.ink,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tăng số lượng',
                      constraints:
                          const BoxConstraints(minWidth: 44, minHeight: 48),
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
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('quick-add-submit'),
                  onPressed: _canBuy ? _submit : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: KonniColors.brand,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 50),
                    shape: const StadiumBorder(),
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
                      : DuoPriceCounter(
                          text: ctaLabel,
                          numericValue: totalVnd,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 4),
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
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: KonniColors.inkMuted,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
