// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'catalog.dart';
import 'motion_ui.dart';
import 'purchase_ui.dart';
import 'shop.dart';

/// Clean white cart canvas matching the unified minimalist Konni theme.
class CartBackdrop extends StatelessWidget {
  const CartBackdrop({super.key, this.child});
  final Widget? child;
  @override
  Widget build(BuildContext context) => ColoredBox(
        color: KonniColors.canvas,
        child: child,
      );
}

/// Removes a cart line and presents the safe undo toast when [shop.setQuantity]
/// can legitimately restore [previousQuantity] (avoiding a broken "Hoàn tác"
/// button for discontinued, paused, or over-stock items).
void removeCartItemWithUndo({
  required BuildContext context,
  required Shop shop,
  required String productId,
  required String label,
  required int previousQuantity,
}) {
  if (shop.checkoutLocked || !shop.cart.containsKey(productId)) return;
  final product = shop.product(productId);
  final canUndo = previousQuantity > 0 &&
      product != null &&
      product.purchasable &&
      shop.catalog?.acceptingOrders == true &&
      previousQuantity <= product.stock;
  shop.setQuantity(productId, 0);
  showAppToast(
    context,
    message: 'Đã bỏ "$label" khỏi giỏ',
    icon: Icons.delete_outline_rounded,
    iconColor: const Color(0xfffca5a5),
    actionLabel: canUndo ? 'Hoàn tác' : null,
    onAction: canUndo ? () => shop.setQuantity(productId, previousQuantity) : null,
  );
}

class CartProductCardContent extends StatelessWidget {
  const CartProductCardContent(
      {super.key,
      required this.shop,
      required this.product,
      required this.quantity,
      required this.selected,
      this.onRemove});
  final Shop shop;
  final Product product;
  final int quantity;
  final bool selected;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final discounted = product.originalPrice > product.price;
    final variant =
        product.variantLabel.isNotEmpty ? product.variantLabel : product.unit;
    final large = MediaQuery.textScalerOf(context).scale(14) > 19;
    final narrow = MediaQuery.sizeOf(context).width < 365 || large;

    final toggle = SizedBox(
      width: 24,
      height: 28,
      child: Checkbox(
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        value: selected,
        shape: const CircleBorder(),
        activeColor: KonniColors.brand,
        semanticLabel: 'Chọn ${product.name}',
        onChanged: shop.checkoutLocked
            ? null
            : (v) => shop.selectCartItems([product.id], v == true),
      ),
    );

    final image = InkWell(
      onTap: () => pushProduct(context, shop, product),
      borderRadius: BorderRadius.circular(14),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 64,
          height: 64,
          color: KonniColors.surfaceStage,
          padding: const EdgeInsets.all(6),
          child: ProductImage(src: product.image, fit: BoxFit.contain),
        ),
      ),
    );

    final removeBtn = IconButton(
      tooltip: 'Bỏ ${product.name}',
      constraints: const BoxConstraints.tightFor(width: 28, height: 28),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      icon: const Icon(
        Icons.close_rounded,
        size: 17,
        color: KonniColors.inkSubtle,
      ),
      onPressed: shop.checkoutLocked
          ? null
          : (onRemove ??
              () => removeCartItemWithUndo(
                    context: context,
                    shop: shop,
                    productId: product.id,
                    label: product.name,
                    previousQuantity: quantity,
                  )),
    );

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
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            visualDensity: VisualDensity.compact,
            onPressed: shop.checkoutLocked || quantity <= 1
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    shop.setQuantity(product.id, quantity - 1);
                  },
            icon: const Icon(
              Icons.remove_rounded,
              size: 16,
              color: KonniColors.ink,
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 20),
            child: Center(
              child: DuoPriceCounter(
                text: '$quantity',
                numericValue: quantity,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13.5,
                  height: 1.2,
                  color: KonniColors.ink,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Tăng số lượng',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            visualDensity: VisualDensity.compact,
            onPressed: shop.checkoutLocked ||
                    !product.purchasable ||
                    quantity >= product.stock ||
                    quantity >= 99
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    shop.setQuantity(product.id, quantity + 1);
                  },
            icon: const Icon(
              Icons.add_rounded,
              size: 16,
              color: KonniColors.brand,
            ),
          ),
        ],
      ),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        toggle,
        const SizedBox(width: 8),
        image,
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => pushProduct(context, shop, product),
                      child: Text(
                        product.name,
                        maxLines: large ? null : 2,
                        overflow: large ? null : TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.8,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          color: KonniColors.ink,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  removeBtn,
                ],
              ),
              if (variant.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    variant,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: KonniColors.inkMuted,
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              if (narrow) ...[
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      vnd(product.price),
                      style: KonniText.price(
                        fontSize: 14.5,
                        color: KonniColors.brand,
                      ),
                    ),
                    if (discounted)
                      Text(
                        vnd(product.originalPrice),
                        style: KonniText.price(
                          fontSize: 11,
                          fontWeight: FontWeight.w400,
                          color: KonniColors.inkMuted,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                stepper,
              ] else
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            vnd(product.price),
                            style: KonniText.price(
                              fontSize: 14.5,
                              color: KonniColors.brand,
                            ),
                          ),
                          if (discounted)
                            Text(
                              vnd(product.originalPrice),
                              style: KonniText.price(
                                fontSize: 11,
                                fontWeight: FontWeight.w400,
                                color: KonniColors.inkMuted,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    stepper,
                  ],
                ),
              if (quantity > product.stock)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    product.stock == 0
                        ? 'Món đã hết hàng'
                        : 'Chỉ còn ${product.stock} phần',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class CartVoucherField extends StatelessWidget {
  const CartVoucherField(
      {super.key,
      required this.controller,
      required this.enabled,
      required this.busy,
      required this.onChanged,
      required this.onApply,
      this.message});
  final TextEditingController controller;
  final bool enabled, busy;
  final ValueChanged<String> onChanged;
  final VoidCallback? onApply;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(12, 5, 6, 5),
          decoration: BoxDecoration(
            color: KonniColors.surfaceMuted,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.confirmation_number_outlined,
                color: KonniColors.inkMuted,
                size: 19,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: controller,
                  enabled: enabled && !busy,
                  onChanged: onChanged,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: KonniColors.ink,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Mã ưu đãi',
                    hintStyle: TextStyle(
                      fontSize: 13.5,
                      color: KonniColors.inkSubtle,
                    ),
                    isDense: true,
                    filled: false,
                    contentPadding: EdgeInsets.symmetric(vertical: 8),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: busy ? null : onApply,
                style: TextButton.styleFrom(
                  backgroundColor: KonniColors.ink,
                  disabledBackgroundColor: KonniColors.border,
                  foregroundColor: Colors.white,
                  disabledForegroundColor: KonniColors.inkMuted,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  minimumSize: const Size(0, 36),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: busy
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Áp dụng'),
              ),
            ],
          ),
        ),
        if (message != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              message!,
              style: const TextStyle(
                fontSize: 11.5,
                color: KonniColors.inkMuted,
              ),
            ),
          ),
      ],
    );
  }
}

class CartRecommendation extends StatelessWidget {
  const CartRecommendation(
      {super.key, required this.shop, required this.product});
  final Shop shop;
  final Product product;
  @override
  Widget build(BuildContext context) => Container(
      width: 132,
      margin: const EdgeInsets.only(right: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AspectRatio(
            aspectRatio: 1.05,
            child: Stack(children: [
              Positioned.fill(
                  child: InkWell(
                      onTap: () => pushProduct(context, shop, product),
                      borderRadius: BorderRadius.circular(14),
                      child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: ColoredBox(
                            color: KonniColors.surfaceStage,
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: ProductImage(
                                  src: product.image, fit: BoxFit.contain),
                            ),
                          )))),
              if (product.originalPrice > product.price)
                Positioned(
                    left: 6,
                    top: 6,
                    child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2.5),
                        decoration: BoxDecoration(
                            color: KonniColors.brand,
                            borderRadius: BorderRadius.circular(999)),
                        child: Text(
                            '-${(product.originalPrice - product.price) * 100 ~/ product.originalPrice}%',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700)))),
            ])),
        const SizedBox(height: 6),
        Text(product.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 12,
                height: 1.25,
                fontWeight: FontWeight.w600,
                color: KonniColors.ink)),
        const SizedBox(height: 3),
        Text(vnd(product.price),
            style: KonniText.price(fontSize: 13, color: KonniColors.brand)),
      ]));
}
