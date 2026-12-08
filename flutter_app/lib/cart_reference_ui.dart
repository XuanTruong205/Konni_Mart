// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'api.dart';
import 'catalog.dart';
import 'purchase_ui.dart';
import 'shop.dart';

/// Soft diagonal ribbons from the supplied cart artwork, drawn as native UI.
class CartBackdrop extends StatelessWidget {
  const CartBackdrop({super.key, this.child});
  final Widget? child;
  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _Ribbons(),
        child: child,
      );
}

class _Ribbons extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(
        bounds,
        Paint()
          ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xffffedf2), Color(0xfffffcfc), Colors.white],
              stops: [0, .42, 1]).createShader(bounds));
    final paint = Paint()..color = const Color(0x55ffffff);
    canvas.save();
    canvas.clipRect(bounds);
    final w = size.width;
    for (final x in [w * .47, w * .72, w * .97]) {
      canvas.drawPath(
          Path()
            ..moveTo(x, -90)
            ..lineTo(x + 60, -90)
            ..lineTo(x - 22, 90)
            ..quadraticBezierTo(x - 42, 123, x - 65, 100)
            ..quadraticBezierTo(x - 77, 84, x - 60, 54)
            ..close(),
          paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _Ribbons oldDelegate) => false;
}

class CartProductCardContent extends StatelessWidget {
  const CartProductCardContent(
      {super.key,
      required this.shop,
      required this.product,
      required this.quantity,
      required this.selected});
  final Shop shop;
  final Product product;
  final int quantity;
  final bool selected;
  @override
  Widget build(BuildContext context) {
    final discounted = product.originalPrice > product.price;
    final variant =
        product.variantLabel.isNotEmpty ? product.variantLabel : product.unit;
    final large = MediaQuery.textScalerOf(context).scale(14) > 20;
    final imageSide =
        (MediaQuery.sizeOf(context).width * .25).clamp(82.0, 106.0);
    final toggle = SizedBox(
        width: 26,
        height: 28,
        child: Checkbox(
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            value: selected,
            shape: const CircleBorder(),
            activeColor: brand,
            semanticLabel: 'Chọn ${product.name}',
            onChanged: shop.checkoutLocked
                ? null
                : (v) => shop.selectCartItems([product.id], v == true)));
    final image = InkWell(
        onTap: () => pushProduct(context, shop, product),
        borderRadius: BorderRadius.circular(13),
        child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: Container(
                width: imageSide,
                height: imageSide,
                color: const Color(0xfff5f5f5),
                child: ProductImage(src: product.image, fit: BoxFit.contain))));
    final remove = IconButton(
        tooltip: 'Bỏ ${product.name}',
        constraints: const BoxConstraints.tightFor(width: 26, height: 26),
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        icon:
            const Icon(Icons.delete_outline_rounded, size: 20, color: inkMuted),
        onPressed: shop.checkoutLocked
            ? null
            : () {
                final prevQty = quantity;
                shop.setQuantity(product.id, 0);
                showAppToast(
                  context,
                  message: 'Đã bỏ "${product.name}" khỏi giỏ',
                  icon: Icons.delete_outline_rounded,
                  iconColor: const Color(0xffffa8ba),
                  actionLabel: 'Hoàn tác',
                  onAction: () => shop.setQuantity(product.id, prevQty),
                );
              });
    final information = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(product.brand,
                        style: const TextStyle(
                            fontSize: 11.7,
                            height: 1.15,
                            fontWeight: FontWeight.w600,
                            color: inkDark)))),
            remove
          ]),
          const SizedBox(height: 2),
          InkWell(
              onTap: () => pushProduct(context, shop, product),
              child: Text(product.name,
                  maxLines: large
                      ? null
                      : MediaQuery.sizeOf(context).width < 400
                          ? 3
                          : 2,
                  overflow: large ? null : TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13.3,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                      color: inkDark))),
          if (variant.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 5, bottom: 6),
                child: InkWell(
                    onTap: () => pushProduct(context, shop, product),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                        padding: const EdgeInsets.fromLTRB(9, 4, 6, 4),
                        decoration: BoxDecoration(
                            color: const Color(0xfffff0f4),
                            borderRadius: BorderRadius.circular(20)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Flexible(
                              child: Text(variant,
                                  maxLines: large ? null : 1,
                                  overflow:
                                      large ? null : TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 11.2,
                                      height: 1.15,
                                      color: inkDark))),
                          const SizedBox(width: 4),
                          const Icon(Icons.keyboard_arrow_down_rounded,
                              size: 16, color: Color(0xffa3989b))
                        ])))),
          Wrap(
              spacing: 7,
              runSpacing: 3,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(vnd(product.price),
                    style: const TextStyle(
                        fontSize: 17.2,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                        color: brand)),
                if (discounted)
                  Text(vnd(product.originalPrice),
                      style: const TextStyle(
                          fontSize: 10.5,
                          height: 1.2,
                          color: inkMuted,
                          decoration: TextDecoration.lineThrough)),
                if (discounted)
                  Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                          color: const Color(0xffffedf2),
                          borderRadius: BorderRadius.circular(20)),
                      child: Text(
                          'Giảm ${(product.originalPrice - product.price) * 100 ~/ product.originalPrice}%',
                          style: const TextStyle(
                              fontSize: 10.3,
                              height: 1.1,
                              fontWeight: FontWeight.w600,
                              color: brand))),
              ]),
          const SizedBox(height: 7),
          Container(
              decoration: BoxDecoration(
                  color: const Color(0xfffff3f6),
                  borderRadius: BorderRadius.circular(24)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                    tooltip: 'Giảm số lượng',
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints.tightFor(width: 36, height: 29),
                    visualDensity: VisualDensity.standard,
                    onPressed: shop.checkoutLocked || quantity <= 1
                        ? null
                        : () => shop.setQuantity(product.id, quantity - 1),
                    icon: const Icon(Icons.remove,
                        size: 19, color: Color(0xff8f8589))),
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: Text('$quantity',
                        style: const TextStyle(
                            fontSize: 15,
                            height: 1.2,
                            color: inkDark,
                            fontWeight: FontWeight.w600))),
                IconButton(
                    tooltip: 'Tăng số lượng',
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints.tightFor(width: 36, height: 29),
                    visualDensity: VisualDensity.standard,
                    onPressed: shop.checkoutLocked ||
                            !product.purchasable ||
                            quantity >= product.stock ||
                            quantity >= 99
                        ? null
                        : () => shop.setQuantity(product.id, quantity + 1),
                    icon: const Icon(Icons.add, size: 20, color: inkMuted)),
              ])),
          if (quantity > product.stock)
            Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                    product.stock == 0
                        ? 'Món đã hết hàng'
                        : 'Chỉ còn ${product.stock} phần',
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 12))),
        ]);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      toggle,
      const SizedBox(width: 8),
      image,
      const SizedBox(width: 12),
      Expanded(child: information)
    ]);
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
    final label = const Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.sell_outlined, color: brand, size: 19),
      SizedBox(width: 7),
      Text('Mã giảm giá',
          style: TextStyle(
              fontSize: 12.5, fontWeight: FontWeight.w600, color: inkDark))
    ]);
    final input = TextField(
        controller: controller,
        enabled: enabled && !busy,
        onChanged: onChanged,
        style: const TextStyle(fontSize: 11.5),
        decoration: InputDecoration(
            hintText: 'Nhập mã giảm giá',
            hintStyle:
                const TextStyle(fontSize: 11.5, color: Color(0xffaaa0a4)),
            isDense: true,
            filled: true,
            fillColor: const Color(0xfffffafb),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xffffeaf0))),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xffffeaf0)))));
    final apply = TextButton(
        onPressed: busy ? null : onApply,
        style: TextButton.styleFrom(
            backgroundColor: const Color(0xfffce5ec),
            foregroundColor: brand,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            minimumSize: const Size(0, 34),
            textStyle:
                const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        child: busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2))
            : const Text('Áp dụng'));
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
            color: const Color(0xfffffbfc),
            border: Border.all(color: const Color(0xffffe3eb)),
            borderRadius: BorderRadius.circular(15),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x067a1026),
                  blurRadius: 12,
                  offset: Offset(0, 3))
            ]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (MediaQuery.textScalerOf(context).scale(14) > 20) ...[
            label,
            const SizedBox(height: 7),
            Row(children: [
              Expanded(child: input),
              const SizedBox(width: 8),
              apply
            ])
          ] else
            Row(children: [
              label,
              const SizedBox(width: 9),
              Expanded(child: input),
              const SizedBox(width: 8),
              apply
            ]),
          if (message != null)
            Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(message!,
                    style: const TextStyle(fontSize: 11, color: inkMuted))),
        ]));
  }
}

class CartRecommendation extends StatelessWidget {
  const CartRecommendation(
      {super.key, required this.shop, required this.product});
  final Shop shop;
  final Product product;
  @override
  Widget build(BuildContext context) => Container(
      width: (MediaQuery.sizeOf(context).width - 44) / 3,
      margin: const EdgeInsets.only(right: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AspectRatio(
            aspectRatio: 1,
            child: Stack(children: [
              Positioned.fill(
                  child: InkWell(
                      onTap: () => pushProduct(context, shop, product),
                      child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: ProductImage(
                              src: product.image, fit: BoxFit.contain)))),
              if (product.originalPrice > product.price)
                Positioned(
                    left: 6,
                    top: 6,
                    child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                            color: const Color(0xffed3866),
                            borderRadius: BorderRadius.circular(12)),
                        child: Text(
                            '-${(product.originalPrice - product.price) * 100 ~/ product.originalPrice}%',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700)))),
              Positioned(
                  right: 3,
                  top: 3,
                  child: Container(
                      decoration: const BoxDecoration(
                          color: Colors.white, shape: BoxShape.circle),
                      child: IconButton(
                          tooltip: shop.favorites.contains(product.id)
                              ? 'Bỏ yêu thích'
                              : 'Yêu thích',
                          constraints: const BoxConstraints.tightFor(
                              width: 27, height: 27),
                          padding: EdgeInsets.zero,
                          onPressed: () => shop.toggleFavorite(product.id),
                          icon: Icon(
                              shop.favorites.contains(product.id)
                                  ? Icons.favorite
                                  : Icons.favorite_border,
                              size: 20,
                              color: shop.favorites.contains(product.id)
                                  ? brand
                                  : inkMuted)))),
            ])),
        const SizedBox(height: 6),
        Text(product.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style:
                const TextStyle(fontSize: 11.5, height: 1.25, color: inkDark)),
        const SizedBox(height: 4),
        Text(vnd(product.price),
            style: const TextStyle(
                fontSize: 13, fontWeight: FontWeight.w700, color: brand)),
      ]));
}
