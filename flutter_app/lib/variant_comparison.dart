// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'api.dart';
import 'catalog.dart' show ProductImage;
import 'konni_theme.dart';
import 'shop.dart';

/// Read-only comparison; never derives stage, suitability or an alternative SKU.
class VariantComparison extends StatefulWidget {
  const VariantComparison({
    super.key,
    required this.shop,
    required this.groupId,
    required this.currentId,
  });

  final Shop shop;
  final String groupId;
  final String currentId;

  @override
  State<VariantComparison> createState() => _VariantComparisonState();
}

class _VariantComparisonState extends State<VariantComparison> {
  late String _focusedId = widget.currentId;

  static String _attrLabel(String key) => switch (key) {
        'size' => 'Size',
        'stage' => 'Số / giai đoạn',
        'pack' => 'Đóng gói',
        'color' => 'Màu sắc',
        'flavour' => 'Hương vị',
        'capacity' => 'Dung tích',
        'age' => 'Độ tuổi sử dụng',
        'material' => 'Chất liệu',
        _ => key,
      };

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final screenWidth = MediaQuery.sizeOf(context).width;

    return Scaffold(
      backgroundColor: KonniColors.surfaceStage,
      appBar: AppBar(
        title: const Text(
          'So sánh quy cách',
          style: TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
            color: KonniColors.ink,
          ),
        ),
        backgroundColor: Colors.white,
        foregroundColor: KonniColors.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: KonniColors.border),
        ),
      ),
      body: ListenableBuilder(
        listenable: widget.shop,
        builder: (context, _) {
          final options = widget.shop.products
              .where((p) =>
                  widget.groupId.isNotEmpty && p.groupId == widget.groupId)
              .toList();
          final attributes = {
            for (final p in options) ...p.variantAttributes.keys,
          }.toList();

          if (options.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: KonniColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: KonniColors.border),
                      ),
                      child: const Icon(
                        Icons.compare_arrows_rounded,
                        size: 26,
                        color: KonniColors.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Nhóm sản phẩm tạm ngừng bán',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: KonniColors.ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Nhóm sản phẩm này hiện không còn quy cách đang mở bán tại chi nhánh.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.45,
                        color: KonniColors.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: const Text('Quay lại'),
                    ),
                  ],
                ),
              ),
            );
          }

          // Keep a single Scrollable inside ListView(key: 'variant-comparison')
          // so vertical scroll helpers and narrow 200% text layouts stay clean.
          final showSummaryAndMatrix =
              options.length >= 2 && screenWidth >= 380 && textScale <= 1.35;
          final matrixOptions = options.take(3).toList();

          final specRows = <(String, String Function(Product))>[
            ('Quy cách', (p) => p.displayUnit),
            (
              'Giá hiện tại',
              (p) => p.purchasable ? vnd(p.price) : 'Đang cập nhật thông tin'
            ),
            ('Tình trạng', (p) => p.stock > 0 ? 'Còn hàng' : 'Hết hàng'),
            for (final key in attributes)
              (_attrLabel(key), (p) => p.variantAttributes[key] ?? ''),
            ('Thương hiệu', (p) => p.brand),
            ('Xuất xứ', (p) => p.origin),
            ('Thị trường', (p) => p.targetMarket),
            ('Nguồn nhập', (p) => p.importChannel),
            ('Mã vạch', (p) => p.barcode),
          ];

          return ListView(
            key: const Key('variant-comparison'),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              // Read-only transparency notice
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: KonniColors.border),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.info_outline_rounded,
                        size: 16,
                        color: KonniColors.inkMuted,
                      ),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Đối chiếu thông tin cửa hàng đã khai báo. Xem so sánh không thay đổi sản phẩm đang chọn hoặc giỏ hàng.',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: KonniColors.inkSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              if (showSummaryAndMatrix) ...[
                // Compact SKU visual overview strip (Wrap — zero nested Scrollable)
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final p in options)
                      _SkuHeaderCard(
                        product: p,
                        width: options.length == 2
                            ? ((screenWidth - 42) / 2).clamp(140.0, 220.0)
                            : 148.0,
                        isCurrent: p.id == widget.currentId,
                        isFocused: p.id == _focusedId,
                        onTap: () => setState(() => _focusedId = p.id),
                      ),
                  ],
                ),
                const SizedBox(height: 12),

                // Side-by-side comparison matrix (fits cleanly without nested Scrollable)
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: KonniColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        color: KonniColors.surfaceSubtle,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        child: Row(
                          children: [
                            const SizedBox(
                              width: 92,
                              child: Text(
                                'Tiêu chí',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: KonniColors.inkMuted,
                                ),
                              ),
                            ),
                            for (final p in matrixOptions)
                              Expanded(
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 6),
                                  child: Text(
                                    p.displayUnit.isNotEmpty
                                        ? p.displayUnit
                                        : p.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: p.id == widget.currentId
                                          ? KonniColors.brand
                                          : KonniColors.ink,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const Divider(height: 1, color: KonniColors.border),
                      for (var r = 0; r < specRows.length; r++) ...[
                        if (r > 0)
                          const Divider(height: 1, color: KonniColors.border),
                        Container(
                          color: r.isEven
                              ? Colors.white
                              : KonniColors.surfaceSubtle
                                  .withValues(alpha: 0.6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 9),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 92,
                                child: Text(
                                  specRows[r].$1,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: KonniColors.inkMuted,
                                  ),
                                ),
                              ),
                              for (final p in matrixOptions)
                                Expanded(
                                  child: _MatrixCell(
                                    text: specRows[r].$2(p),
                                    highlight: specRows[r].$1 == 'Giá hiện tại',
                                    isStockRow: specRows[r].$1 == 'Tình trạng',
                                    inStock: p.stock > 0,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                const Padding(
                  padding: EdgeInsets.only(bottom: 8, left: 2),
                  child: Text(
                    'Chi tiết từng quy cách',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: KonniColors.ink,
                    ),
                  ),
                ),
              ],

              // Complete per-SKU cards with real ProductImage (always keeps Key('compare-${product.id}'))
              for (final product in options)
                Container(
                  key: Key('compare-${product.id}'),
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: product.id == _focusedId
                          ? KonniColors.brand
                          : KonniColors.border,
                      width: product.id == _focusedId ? 1.4 : 1,
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              width: 48,
                              height: 48,
                              color: KonniColors.surfaceMuted,
                              child: ProductImage(src: product.image),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  product.name,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: KonniColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (product.id == widget.currentId)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: KonniColors.brandSoft,
                                          border: Border.all(
                                              color: KonniColors.brandBorder),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: const Text(
                                          'Sản phẩm đang xem',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: KonniColors.brand,
                                          ),
                                        ),
                                      ),
                                    Text(
                                      product.purchasable
                                          ? vnd(product.price)
                                          : 'Đang cập nhật thông tin',
                                      style: KonniText.price(
                                        fontSize: 14,
                                        color: KonniColors.ink,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Divider(height: 1, color: KonniColors.border),
                      for (var r = 0; r < specRows.length; r++) ...[
                        if (r > 0)
                          const Divider(height: 1, color: KonniColors.border),
                        _SpecLine(
                          label: specRows[r].$1,
                          value: specRows[r].$2(product),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SkuHeaderCard extends StatelessWidget {
  const _SkuHeaderCard({
    required this.product,
    required this.width,
    required this.isCurrent,
    required this.isFocused,
    required this.onTap,
  });

  final Product product;
  final double width;
  final bool isCurrent;
  final bool isFocused;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final inStock = product.stock > 0;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: width,
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isFocused ? KonniColors.brand : KonniColors.border,
              width: isFocused ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: AspectRatio(
                  aspectRatio: 1.4,
                  child: Container(
                    color: KonniColors.surfaceMuted,
                    child: ProductImage(src: product.image),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              if (isCurrent)
                Container(
                  margin: const EdgeInsets.only(bottom: 4),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: KonniColors.brandSoft,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'Đang xem',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: KonniColors.brand,
                    ),
                  ),
                ),
              Text(
                product.displayUnit.isNotEmpty
                    ? product.displayUnit
                    : product.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: KonniColors.ink,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                product.purchasable ? vnd(product.price) : 'Đang cập nhật',
                style: KonniText.price(fontSize: 13, color: KonniColors.ink),
              ),
              const SizedBox(height: 3),
              Text(
                inStock ? 'Còn hàng' : 'Hết hàng',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: inStock ? KonniColors.success : KonniColors.danger,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MatrixCell extends StatelessWidget {
  const _MatrixCell({
    required this.text,
    required this.highlight,
    required this.isStockRow,
    required this.inStock,
  });

  final String text;
  final bool highlight;
  final bool isStockRow;
  final bool inStock;

  @override
  Widget build(BuildContext context) {
    final clean = text.trim().isEmpty ? 'Chưa có' : text.trim();
    final color = isStockRow
        ? (inStock ? KonniColors.success : KonniColors.danger)
        : (text.trim().isEmpty ? KonniColors.inkSubtle : KonniColors.ink);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Text(
        clean,
        style: TextStyle(
          fontSize: 12,
          height: 1.35,
          fontWeight:
              highlight || isStockRow ? FontWeight.w700 : FontWeight.w500,
          color: color,
          fontFeatures:
              highlight ? const [FontFeature.tabularFigures()] : null,
        ),
      ),
    );
  }
}

class _SpecLine extends StatelessWidget {
  const _SpecLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final clean = value.trim().isEmpty ? 'Chưa có thông tin' : value.trim();
    final stack = MediaQuery.textScalerOf(context).scale(14) >= 20 ||
        MediaQuery.sizeOf(context).width < 340;
    if (stack) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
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
              clean,
              style: TextStyle(
                fontSize: 13,
                fontWeight:
                    value.trim().isEmpty ? FontWeight.w400 : FontWeight.w600,
                color: value.trim().isEmpty
                    ? KonniColors.inkMuted
                    : KonniColors.ink,
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: KonniColors.inkMuted,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              clean,
              style: TextStyle(
                fontSize: 13,
                fontWeight:
                    value.trim().isEmpty ? FontWeight.w400 : FontWeight.w600,
                color: value.trim().isEmpty
                    ? KonniColors.inkMuted
                    : KonniColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
