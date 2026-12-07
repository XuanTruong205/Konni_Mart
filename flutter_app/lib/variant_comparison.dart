// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'api.dart';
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
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('So sánh quy cách')),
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
                    _ => key
                  };
              Widget field(String label, String value) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label,
                            style: Theme.of(context).textTheme.labelMedium),
                        Text(
                            value.trim().isEmpty ? 'Chưa có thông tin' : value),
                      ]));
              return ListView(
                  key: const Key('variant-comparison'),
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Text(
                        'Đối chiếu thông tin cửa hàng đã khai báo. Xem so sánh không thay đổi sản phẩm đang chọn hoặc giỏ hàng.'),
                    if (options.isEmpty)
                      const Text('Nhóm sản phẩm này hiện không còn được bán.'),
                    for (final product in options)
                      Card(
                          key: Key('compare-${product.id}'),
                          margin: const EdgeInsets.symmetric(vertical: 10),
                          child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(product.name,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium),
                                    if (product.id == currentId)
                                      const Text('Sản phẩm đang xem'),
                                    field('Quy cách', product.displayUnit),
                                    field(
                                        'Giá hiện tại',
                                        product.purchasable
                                            ? vnd(product.price)
                                            : 'Đang cập nhật thông tin'),
                                    field(
                                        'Tình trạng',
                                        product.stock > 0
                                            ? 'Còn hàng'
                                            : 'Hết hàng'),
                                    for (final key in attributes)
                                      field(label(key),
                                          product.variantAttributes[key] ?? ''),
                                    field('Thương hiệu', product.brand),
                                    field('Xuất xứ', product.origin),
                                    field('Thị trường', product.targetMarket),
                                    field('Nguồn nhập', product.importChannel),
                                    field('Mã vạch', product.barcode),
                                  ]))),
                  ]);
            }),
      );
}
