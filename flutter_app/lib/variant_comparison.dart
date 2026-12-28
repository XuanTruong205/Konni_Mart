// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'api.dart';
import 'konni_theme.dart';
import 'shop.dart';

/// Read-only comparison; never derives stage, suitability or an alternative SKU.
class VariantComparison extends StatelessWidget {
  const VariantComparison(
      {super.key,
      required this.shop,
      required this.groupId,
      required this.currentId});
  final Shop shop;
  final String groupId, currentId;
  @override
  Widget build(BuildContext context) {
    const bgBand = Color(0xfff4f5f7);
    const hairline = Color(0xffe5e7eb);
    const charcoal = Color(0xff111827);
    const subText = Color(0xff6b7280);
    const brandRed = KonniColors.brand;

    return Scaffold(
      backgroundColor: bgBand,
      appBar: AppBar(
        title: const Text('So sánh quy cách',
            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: hairline),
        ),
      ),
      body: ListenableBuilder(
        listenable: shop,
        builder: (context, _) {
          final options = shop.products
              .where((p) => groupId.isNotEmpty && p.groupId == groupId)
              .toList();
          final attributes = {
            for (final p in options) ...p.variantAttributes.keys
          };
          String label(String key) => switch (key) {
                'size' => 'Size',
                'stage' => 'Số / giai đoạn',
                'pack' => 'Đóng gói',
                'color' => 'Màu sắc',
                'flavour' => 'Hương vị',
                'capacity' => 'Dung tích',
                'age' => 'Độ tuổi sử dụng',
                'material' => 'Chất liệu',
                _ => key
              };
          Widget field(String k, String v) {
            final clean = v.trim().isEmpty ? 'Chưa có thông tin' : v.trim();
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 112,
                    child: Text(k,
                        style: const TextStyle(fontSize: 12.5, color: subText)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      clean,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: v.trim().isEmpty
                            ? FontWeight.w400
                            : FontWeight.w600,
                        color: v.trim().isEmpty ? subText : charcoal,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }

          return ListView(
            key: const Key('variant-comparison'),
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: const Text(
                  'Đối chiếu thông tin cửa hàng đã khai báo. Xem so sánh không thay đổi sản phẩm đang chọn hoặc giỏ hàng.',
                  style: TextStyle(fontSize: 12.5, height: 1.4, color: subText),
                ),
              ),
              if (options.isEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 8),
                  color: Colors.white,
                  padding: const EdgeInsets.all(20),
                  child: const Text(
                    'Nhóm sản phẩm này hiện không còn được bán.',
                    style: TextStyle(fontSize: 14, color: subText),
                  ),
                ),
              for (final product in options) ...[
                const SizedBox(height: 8),
                Container(
                  key: Key('compare-${product.id}'),
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            product.name,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: charcoal,
                            ),
                          ),
                          if (product.id == currentId)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                border: Border.all(color: brandRed),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'Sản phẩm đang xem',
                                style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: brandRed),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Divider(height: 1, color: hairline),
                      field('Quy cách', product.displayUnit),
                      const Divider(height: 1, color: hairline),
                      field(
                        'Giá hiện tại',
                        product.purchasable
                            ? vnd(product.price)
                            : 'Đang cập nhật thông tin',
                      ),
                      const Divider(height: 1, color: hairline),
                      field('Tình trạng',
                          product.stock > 0 ? 'Còn hàng' : 'Hết hàng'),
                      for (final key in attributes) ...[
                        const Divider(height: 1, color: hairline),
                        field(label(key), product.variantAttributes[key] ?? ''),
                      ],
                      const Divider(height: 1, color: hairline),
                      field('Thương hiệu', product.brand),
                      const Divider(height: 1, color: hairline),
                      field('Xuất xứ', product.origin),
                      const Divider(height: 1, color: hairline),
                      field('Thị trường', product.targetMarket),
                      const Divider(height: 1, color: hairline),
                      field('Nguồn nhập', product.importChannel),
                      const Divider(height: 1, color: hairline),
                      field('Mã vạch', product.barcode),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
