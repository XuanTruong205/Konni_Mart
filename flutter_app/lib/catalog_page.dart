// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'catalog.dart'
    show BrowseSearch, CatalogAvailability, ProductGrid, ProductImage;
import 'catalog_state.dart';
import 'orders.dart' show PendingOrderCard;
import 'purchase_ui.dart';
import 'shop.dart';

class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key, required this.shop, required this.state});
  final Shop shop;
  final CatalogBrowseState state;
  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  late final ScrollController scroll;
  CatalogQuery get query => widget.state.query;
  Shop get shop => widget.shop;

  @override
  void initState() {
    super.initState();
    if (shop.catalog != null) widget.state.bindBranch(shop.catalog!.branchId);
    scroll = ScrollController(
        initialScrollOffset: widget.state.offset, keepScrollOffset: false)
      ..addListener(() => widget.state.offset = scroll.offset);
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void update(CatalogQuery value) {
    setState(() {
      widget.state.query = value;
      widget.state.offset = 0;
    });
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Future<void> chooseCategory() async {
    final result = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: cream,
        builder: (_) => _CategorySheet(shop: shop, selected: query.category));
    if (mounted && result != null && result != query.category) {
      update(query.copyWith(category: result));
    }
  }

  Future<void> filters() async {
    final result = await showModalBottomSheet<CatalogQuery>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: cream,
        builder: (_) => _FilterSheet(shop: shop, initial: query));
    if (mounted && result != null) update(result);
  }

  Future<void> sort() async {
    final result = await showModalBottomSheet<CatalogSort>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: cream,
        builder: (context) => SingleChildScrollView(
            child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  _SheetTitle('Sắp xếp sản phẩm'),
                  for (final value in CatalogSort.values)
                    ListTile(
                        title: Text(value.label),
                        selected: value == query.sort,
                        trailing: value == query.sort
                            ? const Icon(Icons.check, color: brand)
                            : null,
                        onTap: () => Navigator.pop(context, value)),
                ]))));
    if (mounted && result != null) update(query.copyWith(sort: result));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: shop,
      builder: (context, _) {
        final catalog = shop.catalog;
        if (catalog == null) return CatalogAvailability(shop: shop);
        widget.state.bindBranch(catalog.branchId);
        final selected = catalog.categories
            .where((c) => c['id'] == query.category && c['active'] != false)
            .firstOrNull;
        final missing = query.category.isNotEmpty && selected == null;
        final products = missing ? <Product>[] : query.apply(shop.products);
        final name =
            query.category.isEmpty ? 'Tất cả sản phẩm' : str(selected?['name']);
        final header = <Widget>[
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: BrowseSearch(shop: shop, label: 'Tìm toàn bộ sản phẩm')),
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                      key: const Key('catalog-category'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: chooseCategory,
                      child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(children: [
                            if (selected != null) ...[
                              ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: SizedBox(
                                      width: 46,
                                      height: 46,
                                      child: ProductImage(
                                          src: str(selected['image'])))),
                              const SizedBox(width: 12),
                            ],
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text(
                                      missing
                                          ? 'Nhóm sản phẩm đã thay đổi'
                                          : name,
                                      style: const TextStyle(
                                          fontSize: 20,
                                          height: 1.25,
                                          fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 3),
                                  Text(
                                      '${products.length} sản phẩm${query.filterCount > 0 ? ' phù hợp' : ''}',
                                      style: const TextStyle(
                                          fontSize: 13,
                                          color: Color(0xff76666c))),
                                ])),
                            const SizedBox(width: 6),
                            const Icon(Icons.expand_more, color: brand),
                          ]))))),
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(children: [
                Expanded(
                    child: OutlinedButton(
                        onPressed: sort,
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 10)),
                        child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                  child: Text(query.sort.label,
                                      style: const TextStyle(fontSize: 13))),
                              const Icon(Icons.expand_more, size: 18),
                            ]))),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                    key: const Key('catalog-filters'),
                    onPressed: filters,
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        backgroundColor:
                            query.filterCount > 0 ? blush : Colors.white),
                    icon: const Icon(Icons.tune, size: 18),
                    label: Text(
                        query.filterCount == 0
                            ? 'Bộ lọc'
                            : 'Lọc (${query.filterCount})',
                        style: const TextStyle(fontSize: 13))),
              ])),
          if (query.filterCount > 0)
            Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(spacing: 6, runSpacing: 4, children: [
                      if (query.inStock)
                        InputChip(
                            label: const Text('Còn hàng'),
                            onDeleted: () =>
                                update(query.copyWith(inStock: false))),
                      if (query.sale)
                        InputChip(
                            label: const Text('Đang giảm giá'),
                            onDeleted: () =>
                                update(query.copyWith(sale: false))),
                      if (query.minPrice != null || query.maxPrice != null)
                        ConstrainedBox(
                            constraints: BoxConstraints(
                                maxWidth:
                                    MediaQuery.sizeOf(context).width - 32),
                            child: Tooltip(
                                message: _priceLabel(query),
                                child: InputChip(
                                    label: Text(_priceLabel(query),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis),
                                    onDeleted: () => update(
                                        query.copyWith(clearPrice: true))))),
                      TextButton(
                          onPressed: () => update(query.clearFilters()),
                          child: const Text('Xóa bộ lọc')),
                    ]))),
          const Divider(height: 1, color: Color(0xffecdde1)),
        ];
        final items = <Widget>[
          if (shop.error != null)
            _Notice(
                'Chưa cập nhật được sản phẩm. Đang hiển thị dữ liệu lần trước.',
                action: 'Thử lại',
                onTap: shop.loading ? null : shop.refresh),
          if (!catalog.acceptingOrders)
            _Notice(catalog.pauseReason.isEmpty
                ? 'Cửa hàng đang tạm ngưng nhận đơn. Bạn vẫn có thể xem sản phẩm.'
                : catalog.pauseReason),
          if (shop.checkoutLocked) PendingOrderCard(shop: shop),
          if (missing)
            PurchaseEmpty('Nhóm này không còn được bán.',
                icon: Icons.grid_view_outlined,
                message: 'Chọn một nhóm khác để tiếp tục đi chợ.',
                action: TextButton(
                    onPressed: chooseCategory,
                    child: const Text('Chọn nhóm khác')))
          else if (products.isEmpty)
            PurchaseEmpty(
                query.filterCount > 0
                    ? 'Chưa có món phù hợp với bộ lọc.'
                    : 'Nhóm này đang được bổ sung sản phẩm.',
                icon: Icons.search_off,
                message: query.filterCount > 0
                    ? 'Thử mở rộng khoảng giá hoặc bỏ bớt bộ lọc.'
                    : 'Bạn có thể chọn nhóm khác để tiếp tục.',
                action: TextButton(
                    onPressed: query.filterCount > 0
                        ? () => update(query.clearFilters())
                        : chooseCategory,
                    child: Text(query.filterCount > 0
                        ? 'Xóa bộ lọc'
                        : 'Chọn nhóm khác')))
          else ...[
            if (products.every((p) => p.stock <= 0))
              const _Notice(
                  'Các sản phẩm trong nhóm đang hết hàng. Cửa hàng sẽ cập nhật khi có hàng mới.'),
            ProductGrid(products: products, shop: shop),
          ],
        ];
        final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
        final list = RefreshIndicator(
            onRefresh: shop.refresh,
            child: ListView(
                controller: scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: largeText
                    ? const EdgeInsets.only(bottom: 24)
                    : const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: largeText
                    ? [
                        ...header,
                        Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: items))
                      ]
                    : items));
        return largeText
            ? list
            : Column(children: [...header, Expanded(child: list)]);
      });
}

String _priceLabel(CatalogQuery q) => q.minPrice == null
    ? 'Đến ${vnd(q.maxPrice!)}'
    : q.maxPrice == null
        ? 'Từ ${vnd(q.minPrice!)}'
        : '${vnd(q.minPrice!)} – ${vnd(q.maxPrice!)}';

class _Notice extends StatelessWidget {
  const _Notice(this.text, {this.action, this.onTap});
  final String text;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PurchasePanel(
          color: purchaseTint,
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text, style: const TextStyle(fontSize: 13, height: 1.5)),
            if (action != null)
              TextButton(onPressed: onTap, child: Text(action!)),
          ])));
}

class _SheetTitle extends StatelessWidget {
  const _SheetTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
            child: Text(text,
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w700))),
        IconButton(
            tooltip: 'Đóng',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close)),
      ]);
}

class _CategorySheet extends StatelessWidget {
  const _CategorySheet({required this.shop, required this.selected});
  final Shop shop;
  final String selected;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: shop,
      builder: (context, _) {
        final counts = <String, int>{};
        for (final product in shop.products) {
          counts.update(product.categoryId, (n) => n + 1, ifAbsent: () => 1);
        }
        final categories = shop.catalog!.categories.where((c) =>
            c['active'] != false &&
            (shop.products.isEmpty || (counts[c['id']] ?? 0) > 0));
        return SizedBox(
            height: MediaQuery.sizeOf(context).height * .78,
            child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(children: [
                  const _SheetTitle('Bạn muốn mua gì?'),
                  Expanded(
                      child: ListView(children: [
                    ListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 8),
                        leading: const SizedBox(
                            width: 48,
                            child:
                                Icon(Icons.grid_view_outlined, color: brand)),
                        title: const Text('Tất cả sản phẩm'),
                        subtitle: Text('${shop.products.length} sản phẩm'),
                        trailing: selected.isEmpty
                            ? const Icon(Icons.check, color: brand)
                            : null,
                        onTap: () => Navigator.pop(context, '')),
                    const Divider(),
                    for (final c in categories)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Material(
                              color: c['id'] == selected
                                  ? blush
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              child: ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  leading: ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: SizedBox(
                                          width: 48,
                                          height: 48,
                                          child: ProductImage(
                                              src: str(c['image'])))),
                                  title: Text(str(c['name']),
                                      style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600)),
                                  subtitle: Text(
                                      '${counts[c['id']] ?? 0} sản phẩm',
                                      style: const TextStyle(fontSize: 12)),
                                  trailing: c['id'] == selected
                                      ? const Icon(Icons.check, color: brand)
                                      : null,
                                  onTap: () =>
                                      Navigator.pop(context, str(c['id']))))),
                  ])),
                ])));
      });
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.shop, required this.initial});
  final Shop shop;
  final CatalogQuery initial;
  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late bool sale = widget.initial.sale, inStock = widget.initial.inStock;
  late final minimum =
      TextEditingController(text: widget.initial.minPrice?.toString() ?? '');
  late final maximum =
      TextEditingController(text: widget.initial.maxPrice?.toString() ?? '');
  String? get error {
    final min = int.tryParse(minimum.text), max = int.tryParse(maximum.text);
    if ((minimum.text.isNotEmpty && min == null) ||
        (maximum.text.isNotEmpty && max == null) ||
        (min ?? 0) > 1000000000 ||
        (max ?? 0) > 1000000000) return 'Nhập giá từ 0 đến 1 tỷ đồng.';
    if (min != null && max != null && min > max)
      return 'Giá từ phải nhỏ hơn hoặc bằng giá đến.';
    return null;
  }

  CatalogQuery get draft => CatalogQuery(
      category: widget.initial.category,
      sort: widget.initial.sort,
      sale: sale,
      inStock: inStock,
      minPrice: int.tryParse(minimum.text),
      maxPrice: int.tryParse(maximum.text));
  @override
  void dispose() {
    minimum.dispose();
    maximum.dispose();
    super.dispose();
  }

  Widget priceField(String label, TextEditingController controller) =>
      TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(12)
          ],
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
              labelText: label, suffixText: '₫', hintText: 'Không giới hạn'));
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: widget.shop,
      builder: (context, _) => Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: SizedBox(
              height: (MediaQuery.sizeOf(context).height * .8 -
                      MediaQuery.viewInsetsOf(context).bottom)
                  .clamp(220, 900),
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(children: [
                    const _SheetTitle('Lọc sản phẩm'),
                    Expanded(
                        child: SingleChildScrollView(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                          const SizedBox(height: 8),
                          const Text('Chọn sản phẩm phù hợp',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w600)),
                          SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Chỉ hiện món còn hàng'),
                              value: inStock,
                              onChanged: (v) => setState(() => inStock = v)),
                          SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Đang giảm giá'),
                              value: sale,
                              onChanged: (v) => setState(() => sale = v)),
                          const Divider(height: 30),
                          const Text('Khoảng giá',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 16),
                          LayoutBuilder(builder: (context, constraints) {
                            if (MediaQuery.textScalerOf(context).scale(14) > 21)
                              return Column(children: [
                                priceField('Giá từ', minimum),
                                const SizedBox(height: 16),
                                priceField('Giá đến', maximum)
                              ]);
                            return Row(children: [
                              Expanded(child: priceField('Giá từ', minimum)),
                              const SizedBox(width: 12),
                              Expanded(child: priceField('Giá đến', maximum))
                            ]);
                          }),
                          if (error != null)
                            Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Text(error!,
                                    style: const TextStyle(color: brand))),
                          const SizedBox(height: 12),
                          TextButton(
                              onPressed: () => setState(() {
                                    sale = false;
                                    inStock = false;
                                    minimum.clear();
                                    maximum.clear();
                                  }),
                              child: const Text('Đặt lại bộ lọc')),
                          const SizedBox(height: 16),
                        ]))),
                    SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                            key: const Key('apply-catalog-filters'),
                            onPressed: error == null
                                ? () => Navigator.pop(context, draft)
                                : null,
                            child: Text(error == null
                                ? 'Xem ${draft.apply(widget.shop.products).length} sản phẩm'
                                : 'Kiểm tra lại khoảng giá'))),
                  ])))));
}
