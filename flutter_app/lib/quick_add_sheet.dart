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

/// Video-inspired rounded bottom sheet for rapid variant selection and add-to-cart
/// with subtle background scale-back depth (00:08–00:09).
Future<void> showQuickAddSheet(
  BuildContext context, {
  required Shop shop,
  required Product initialProduct,
}) {
  final targetRoute = ModalRoute.of(context);
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  final localizations = MaterialLocalizations.of(context);
  final capturedThemes = InheritedTheme.capture(
    from: context,
    to: Navigator.of(context).context,
  );
  return Navigator.of(context).push<void>(
    _DepthModalBottomSheetRoute(
      targetRoute: targetRoute,
      reduceMotion: reduceMotion,
      capturedThemes: capturedThemes,
      barrierLabel: localizations.scrimLabel,
      barrierOnTapHint:
          localizations.scrimOnTapHint(localizations.bottomSheetLabel),
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      modalBarrierColor: const Color(0x6E111827),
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
    ),
  );
}

class _DepthModalBottomSheetRoute extends ModalBottomSheetRoute<void> {
  _DepthModalBottomSheetRoute({
    required this.targetRoute,
    required this.reduceMotion,
    required super.builder,
    super.capturedThemes,
    super.barrierLabel,
    super.barrierOnTapHint,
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
  AnimationController createAnimationController() {
    final controller = AnimationController(
      duration: reduceMotion ? Duration.zero : KonniMotion.sheet,
      reverseDuration: reduceMotion ? Duration.zero : KonniMotion.normal,
      debugLabel: 'QuickAddDepthBottomSheet',
      vsync: navigator!,
    );
    return controller;
  }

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
    final showLivePrice =
        _selected.purchasable && _selected.stock > 0 && _maxAddable > 0;
    final ctaLabel = !_selected.purchasable
        ? 'Đang cập nhật quy cách'
        : _selected.stock <= 0
            ? 'Hết hàng'
            : _maxAddable <= 0
                ? 'Đã đạt tối đa tồn kho'
                : 'Thêm vào giỏ · ${vnd(totalVnd)}';
    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.88;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxSheetHeight),
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 2, 18, 12),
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
                                    duration: reduceMotion
                                        ? Duration.zero
                                        : KonniMotion.fast,
                                    child: ProductImage(
                                      key: ValueKey(_selected.image),
                                      src: _selected.image,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 4,
                                right: 4,
                                child: IconButton(
                                  tooltip: 'Đóng',
                                  onPressed: () => Navigator.of(context).pop(),
                                  constraints: const BoxConstraints(
                                    minWidth: 44,
                                    minHeight: 44,
                                  ),
                                  padding: EdgeInsets.zero,
                                  icon: Container(
                                    width: 36,
                                    height: 36,
                                    decoration: const BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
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
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Title + Price header (stacks cleanly on narrow screens / large text scale)
                    if (textScale > 1.35 ||
                        MediaQuery.sizeOf(context).width < 340)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _selected.name,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.25,
                              height: 1.25,
                              color: KonniColors.ink,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              DuoPriceCounter(
                                text: vnd(_selected.price),
                                numericValue: _selected.price,
                                textAlign: TextAlign.left,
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
                      )
                    else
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
                                textAlign: TextAlign.right,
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

                    // Sliding segmented pill variant selector (00:08 video style)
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
                      _SlidingVariantSelector(
                        variants: _variants,
                        selectedId: _selected.id,
                        onSelect: _selectVariant,
                      ),
                    ],

                    const SizedBox(height: 6),
                    Center(
                      child: TextButton(
                        onPressed: () {
                          final nav = Navigator.of(context);
                          nav.pop();
                          pushProduct(context, widget.shop, _selected);
                        },
                        style: TextButton.styleFrom(
                          minimumSize: const Size(44, 44),
                        ),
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
              ),
            ),

            // Sticky thumb-zone stepper + live rolling price CTA bar
            DecoratedBox(
              decoration: const BoxDecoration(
                color: KonniColors.canvas,
                border: Border(
                  top: BorderSide(color: KonniColors.border, width: 0.8),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final stepper = DecoratedBox(
                      decoration: BoxDecoration(
                        color: KonniColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Giảm số lượng',
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 48,
                            ),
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
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 48,
                            ),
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
                    );

                    final ctaButton = FilledButton(
                      key: const Key('quick-add-submit'),
                      onPressed: _canBuy ? _submit : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: KonniColors.brand,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 50),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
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
                          : showLivePrice
                              ? Semantics(
                                  label: ctaLabel,
                                  excludeSemantics: true,
                                  child: textScale > 1.35
                                      ? Wrap(
                                          alignment: WrapAlignment.center,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            const Text(
                                              'Thêm vào giỏ · ',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 14.5,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white,
                                              ),
                                            ),
                                            DuoPriceCounter(
                                              text: vnd(totalVnd),
                                              numericValue: totalVnd,
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                fontSize: 14.5,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white,
                                                fontFeatures: [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                          ],
                                        )
                                      : Row(
                                          mainAxisSize: MainAxisSize.min,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            const Flexible(
                                              child: Text(
                                                'Thêm vào giỏ · ',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 14.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                            DuoPriceCounter(
                                              text: vnd(totalVnd),
                                              numericValue: totalVnd,
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                fontSize: 14.5,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white,
                                                fontFeatures: [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                )
                              : Text(
                                  ctaLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                    );

                    final stack =
                        constraints.maxWidth < 360 || textScale > 1.25;
                    if (stack) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: stepper,
                          ),
                          const SizedBox(height: 10),
                          ctaButton,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        stepper,
                        const SizedBox(width: 10),
                        Expanded(child: ctaButton),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SlidingVariantSelector extends StatelessWidget {
  const _SlidingVariantSelector({
    required this.variants,
    required this.selectedId,
    required this.onSelect,
  });

  final List<Product> variants;
  final String selectedId;
  final ValueChanged<Product> onSelect;

  String _labelOf(Product variant) => variant.variantLabel.trim().isNotEmpty
      ? variant.variantLabel.trim()
      : variant.displayUnit;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final selectedIndex =
        variants.indexWhere((v) => v.id == selectedId).clamp(0, variants.length - 1);

    return LayoutBuilder(
      builder: (context, constraints) {
        final fitsSegmented = variants.length <= 3 &&
            textScale <= 1.35 &&
            constraints.maxWidth >= variants.length * 92 &&
            variants.every((v) => _labelOf(v).length <= 22);

        if (fitsSegmented) {
          final count = variants.length;
          final alignmentX = count == 1 ? 0.0 : -1.0 + 2.0 * selectedIndex / (count - 1);
          return Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: KonniColors.surfaceMuted,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Positioned.fill(
                  child: AnimatedAlign(
                    alignment: Alignment(alignmentX, 0),
                    duration: reduceMotion ? Duration.zero : KonniMotion.normal,
                    curve: KonniMotion.curve,
                    child: FractionallySizedBox(
                      widthFactor: 1.0 / count,
                      heightFactor: 1.0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: KonniColors.brand,
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x2BC8102E),
                              blurRadius: 10,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final variant in variants)
                      Expanded(
                        child: _SegmentedVariantItem(
                          label: _labelOf(variant),
                          selected: variant.id == selectedId,
                          outOfStock: variant.stock <= 0 || !variant.purchasable,
                          reduceMotion: reduceMotion,
                          onTap: () => onSelect(variant),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        }

        // Fallback wrap layout for 4+ variants, long labels, narrow widths, or 200% text scale.
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: variants.map((variant) {
            final selected = variant.id == selectedId;
            final out = variant.stock <= 0 || !variant.purchasable;
            final label = _labelOf(variant);
            return Semantics(
              button: true,
              selected: selected,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => onSelect(variant),
                  child: AnimatedContainer(
                    duration: reduceMotion ? Duration.zero : KonniMotion.fast,
                    curve: KonniMotion.curve,
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? KonniColors.brand
                          : KonniColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: selected
                          ? const [
                              BoxShadow(
                                color: Color(0x24C8102E),
                                blurRadius: 8,
                                offset: Offset(0, 3),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                        color: selected
                            ? Colors.white
                            : out
                                ? KonniColors.inkSubtle
                                : KonniColors.ink,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

class _SegmentedVariantItem extends StatelessWidget {
  const _SegmentedVariantItem({
    required this.label,
    required this.selected,
    required this.outOfStock,
    required this.reduceMotion,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool outOfStock;
  final bool reduceMotion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              child: Center(
                child: AnimatedDefaultTextStyle(
                  duration: reduceMotion ? Duration.zero : KonniMotion.fast,
                  curve: KonniMotion.curve,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected
                        ? Colors.white
                        : outOfStock
                            ? KonniColors.inkSubtle
                            : KonniColors.ink,
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
