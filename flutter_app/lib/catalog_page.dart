// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'catalog.dart'
    show BrowseSearch, CatalogAvailability, ProductGrid, ProductImage;
import 'catalog_state.dart';
import 'motion_ui.dart' show KonniShimmer, KonniSkeletonBox;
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

  List<Product>? _remoteItems;
  int? _remoteTotal;
  int? _nextOffset;
  bool _hasMore = false;
  bool _loadingPage = false;
  bool _loadingMore = false;
  bool _remoteFailed = false;
  String _activeSignature = '';
  int _browseGen = 0;

  @override
  void initState() {
    super.initState();
    if (shop.catalog != null) widget.state.bindBranch(shop.catalog!.branchId);
    scroll = ScrollController(
        initialScrollOffset: widget.state.offset, keepScrollOffset: false)
      ..addListener(_onScroll);
  }

  void _onScroll() {
    widget.state.offset = scroll.offset;
    final catalog = shop.catalog;
    if (catalog == null || !catalog.hasBrowsePagination) return;
    if (_hasMore &&
        !_loadingPage &&
        !_loadingMore &&
        scroll.hasClients &&
        scroll.position.pixels >= scroll.position.maxScrollExtent - 320) {
      unawaited(_loadBrowse(catalog, reset: false));
    }
  }

  String _signature(Catalog catalog) => [
        catalog.branchId,
        query.category,
        query.brand,
        query.origin,
        query.sale,
        query.inStock,
        query.minPrice,
        query.maxPrice,
        query.sort.name,
        widget.state.revision,
      ].join('|');

  String _sortParam(CatalogSort sort) => switch (sort) {
        CatalogSort.store => 'store',
        CatalogSort.newest => 'newest',
        CatalogSort.bestSelling => 'best_selling',
        CatalogSort.biggestDiscount => 'biggest_discount',
        CatalogSort.priceLow => 'price_low',
        CatalogSort.priceHigh => 'price_high',
        CatalogSort.name => 'name',
      };

  Future<void> _loadBrowse(Catalog catalog, {required bool reset}) async {
    if (!catalog.hasBrowsePagination) return;
    if (!reset && (!_hasMore || _loadingPage || _loadingMore)) return;
    final offset = reset ? 0 : (_nextOffset ?? _remoteItems?.length ?? 0);
    final gen = reset ? ++_browseGen : _browseGen;
    setState(() {
      if (reset) {
        _loadingPage = true;
        _remoteFailed = false;
      } else {
        _loadingMore = true;
      }
    });
    try {
      final page = await shop.api.browseProducts(
        branchId: catalog.branchId,
        categoryId: query.category,
        brand: query.brand,
        origin: query.origin,
        inStock: query.inStock,
        sale: query.sale,
        minPrice: query.minPrice,
        maxPrice: query.maxPrice,
        sort: _sortParam(query.sort),
        offset: offset,
      );
      if (!mounted || gen != _browseGen) return;
      setState(() {
        if (reset) {
          _remoteItems = page.items;
        } else {
          final merged = List<Product>.from(_remoteItems ?? const []);
          final seen = merged.map((p) => p.id).toSet();
          for (final item in page.items) {
            if (seen.add(item.id)) merged.add(item);
          }
          _remoteItems = merged;
        }
        _remoteTotal = page.total;
        _hasMore = page.hasMore;
        _nextOffset = page.nextOffset;
        _loadingPage = false;
        _loadingMore = false;
        _remoteFailed = false;
      });
    } catch (_) {
      if (!mounted || gen != _browseGen) return;
      setState(() {
        _loadingPage = false;
        _loadingMore = false;
        if (reset) _remoteFailed = true;
      });
    }
  }

  Future<void> _refreshAll() async {
    await shop.refresh();
    final catalog = shop.catalog;
    if (mounted && catalog != null && catalog.hasBrowsePagination) {
      _activeSignature = _signature(catalog);
      await _loadBrowse(catalog, reset: true);
    }
  }

  @override
  void dispose() {
    scroll.removeListener(_onScroll);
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

  static const _sheetShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(
      top: Radius.circular(KonniRadius.sheetLarge),
    ),
  );

  Future<void> chooseCategory() async {
    final result = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: KonniColors.canvas,
        shape: _sheetShape,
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
        backgroundColor: KonniColors.canvas,
        shape: _sheetShape,
        builder: (_) => _FilterSheet(shop: shop, initial: query));
    if (mounted && result != null) update(result);
  }

  Future<void> sort() async {
    final result = await showModalBottomSheet<CatalogSort>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: KonniColors.canvas,
        shape: _sheetShape,
        builder: (context) => SafeArea(
              top: false,
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const _SheetTitle('Sắp xếp sản phẩm'),
                    const SizedBox(height: 8),
                    for (final value in CatalogSort.values)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Material(
                          color: value == query.sort
                              ? KonniColors.brandSoft
                              : KonniColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(14),
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            minTileHeight: 50,
                            visualDensity: VisualDensity.standard,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 2,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            title: Text(
                              value.label,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: value == query.sort
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: value == query.sort
                                    ? KonniColors.brand
                                    : KonniColors.ink,
                              ),
                            ),
                            selected: value == query.sort,
                            trailing: value == query.sort
                                ? const Icon(
                                    Icons.check_rounded,
                                    color: KonniColors.brand,
                                    size: 20,
                                  )
                                : null,
                            onTap: () => Navigator.pop(context, value),
                          ),
                        ),
                      ),
                  ]),
                ),
              ),
            ));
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
        final sig = _signature(catalog);
        if (catalog.hasBrowsePagination &&
            !missing &&
            _activeSignature != sig) {
          _activeSignature = sig;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) unawaited(_loadBrowse(catalog, reset: true));
          });
        }
        final useRemote = catalog.hasBrowsePagination &&
            !missing &&
            !_remoteFailed &&
            _remoteItems != null;
        final products = missing
            ? <Product>[]
            : useRemote
                ? _remoteItems!
                : query.apply(shop.products);
        final displayTotal =
            useRemote ? (_remoteTotal ?? products.length) : products.length;
        final title =
            query.category.isEmpty ? 'Tất cả sản phẩm' : str(selected?['name']);
        final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;

        final listingHeader = <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: BrowseSearch(shop: shop, label: 'Tìm toàn bộ sản phẩm'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (selected != null && str(selected['image']).isNotEmpty) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: ProductImage(src: str(selected['image'])),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        missing ? 'Nhóm sản phẩm đã thay đổi' : title,
                        style: const TextStyle(
                          fontSize: 19.5,
                          height: 1.22,
                          letterSpacing: -0.2,
                          fontWeight: FontWeight.w700,
                          color: Color(0xff111827),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${displayTotal} sản phẩm${query.filterCount > 0 ? ' phù hợp' : ''}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w400,
                          color: KonniColors.inkMuted,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 11, 16, 8),
            child: _controlsBar(
              largeText: largeText,
              categoryLabel:
                  query.category.isEmpty ? 'Danh mục' : str(selected?['name']),
            ),
          ),
          if (query.filterCount > 0) _activeFilterChips(context),
        ];

        final items = <Widget>[
          if (_loadingPage && _remoteItems == null && products.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator(
                  minHeight: 2, color: brand, backgroundColor: sakuraBorder),
            ),
          if (shop.error != null)
            _Notice(
              'Chưa cập nhật được sản phẩm. Đang hiển thị dữ liệu lần trước.',
              action: 'Thử lại',
              onTap: shop.loading ? null : _refreshAll,
            ),
          if (!catalog.acceptingOrders)
            _Notice(
              catalog.pauseReason.isEmpty
                  ? 'Cửa hàng đang tạm ngưng nhận đơn. Bạn vẫn có thể xem sản phẩm.'
                  : catalog.pauseReason,
            ),
          if (shop.checkoutLocked) PendingOrderCard(shop: shop),
          if (_loadingPage && _remoteItems == null && products.isEmpty)
            const _CatalogGridSkeleton(),
          if (missing)
            PurchaseEmpty(
              'Nhóm này không còn được bán.',
              icon: Icons.grid_view_outlined,
              message: 'Chọn một nhóm khác để tiếp tục đi chợ.',
              action: FilledButton.tonal(
                onPressed: chooseCategory,
                child: const Text('Chọn nhóm khác'),
              ),
            )
          else if (products.isEmpty && !(_loadingPage && _remoteItems == null))
            PurchaseEmpty(
              query.filterCount > 0
                  ? 'Chưa có món phù hợp với bộ lọc.'
                  : 'Nhóm này đang được bổ sung sản phẩm.',
              icon: Icons.search_off_rounded,
              message: query.filterCount > 0
                  ? 'Thử mở rộng khoảng giá hoặc bỏ bớt bộ lọc.'
                  : 'Bạn có thể chọn nhóm khác để tiếp tục.',
              action: FilledButton.tonal(
                onPressed: query.filterCount > 0
                    ? () => update(query.clearFilters())
                    : chooseCategory,
                child: Text(
                  query.filterCount > 0 ? 'Xóa bộ lọc' : 'Chọn nhóm khác',
                ),
              ),
            )
          else ...[
            if (products.every((p) => p.stock <= 0))
              const _Notice(
                'Các sản phẩm trong nhóm đang hết hàng. Cửa hàng sẽ cập nhật khi có hàng mới.',
              ),
            ProductGrid(products: products, shop: shop),
            if (useRemote && _hasMore)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Center(
                  child: FilledButton.tonalIcon(
                    key: const Key('catalog-load-more'),
                    onPressed: _loadingMore
                        ? null
                        : () => unawaited(_loadBrowse(catalog, reset: false)),
                    style: FilledButton.styleFrom(
                      backgroundColor: KonniColors.surfaceMuted,
                      foregroundColor: KonniColors.ink,
                      minimumSize: const Size(0, 46),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      visualDensity: VisualDensity.standard,
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    icon: _loadingMore
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: KonniColors.brand,
                            ),
                          )
                        : const Icon(Icons.expand_more_rounded, size: 18),
                    label: Text(_loadingMore
                        ? 'Đang tải thêm…'
                        : 'Tải thêm sản phẩm (${products.length}/$displayTotal)'),
                  ),
                ),
              ),
          ],
        ];

        return LayoutBuilder(builder: (context, constraints) {
          final showSidebar = constraints.maxWidth >= 1024 && !largeText;
          if (showSidebar) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1320),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: BrowseSearch(
                              shop: shop,
                              label: 'Tìm toàn bộ sản phẩm',
                            ),
                          ),
                          const SizedBox(width: 16),
                          _pillButton(
                            key: const Key('catalog-sort'),
                            icon: Icons.swap_vert_rounded,
                            label: query.sort == CatalogSort.store
                                ? 'Sắp xếp'
                                : query.sort.label,
                            active: query.sort != CatalogSort.store,
                            onTap: sort,
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: sakuraBorder),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 268,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(16),
                              child: _DesktopFilterSidebar(
                                shop: shop,
                                query: query,
                                onUpdate: update,
                              ),
                            ),
                          ),
                          const VerticalDivider(width: 1, color: sakuraBorder),
                          Expanded(
                            child: RefreshIndicator(
                              color: brand,
                              onRefresh: _refreshAll,
                              child: ListView(
                                controller: scroll,
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding:
                                    const EdgeInsets.fromLTRB(20, 16, 20, 28),
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          missing
                                              ? 'Nhóm sản phẩm đã thay đổi'
                                              : title,
                                          style: const TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w700,
                                            color: KonniColors.ink,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '$displayTotal sản phẩm${query.filterCount > 0 ? ' phù hợp' : ''}',
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          color: KonniColors.inkMuted,
                                          fontFeatures: [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (query.filterCount > 0)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 10),
                                      child: _activeFilterChips(context,
                                          padding: EdgeInsets.zero),
                                    ),
                                  const SizedBox(height: 14),
                                  ...items,
                                ],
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

          final list = RefreshIndicator(
            color: brand,
            onRefresh: _refreshAll,
            child: largeText
                ? ListView(
                    controller: scroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 98),
                    children: [
                      ...listingHeader,
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: items),
                      )
                    ],
                  )
                : CustomScrollView(
                    controller: scroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      const SliverToBoxAdapter(child: SizedBox(height: 4)),
                      for (final item in items)
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          sliver: item is ProductGrid
                              ? item.asSliver()
                              : SliverToBoxAdapter(child: item),
                        ),
                      const SliverToBoxAdapter(child: SizedBox(height: 98)),
                    ],
                  ),
          );

          return largeText
              ? list
              : Column(children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1120),
                      child: Column(children: listingHeader),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: list,
                      ),
                    ),
                  ),
                ]);
        });
      });

  Widget _controlsBar({
    required bool largeText,
    required String categoryLabel,
  }) {
    final categoryBtn = _pillButton(
      key: const Key('catalog-category'),
      label: categoryLabel.isEmpty ? 'Danh mục' : categoryLabel,
      trailingIcon: Icons.keyboard_arrow_down_rounded,
      active: query.category.isNotEmpty,
      onTap: chooseCategory,
    );
    final filterBtn = _pillButton(
      key: const Key('catalog-filters'),
      icon: Icons.tune_rounded,
      label: query.filterCount == 0 ? 'Bộ lọc' : 'Lọc (${query.filterCount})',
      active: query.filterCount > 0,
      onTap: filters,
    );
    final sortBtn = _pillButton(
      key: const Key('catalog-sort'),
      icon: Icons.swap_vert_rounded,
      label: query.sort == CatalogSort.store ? 'Sắp xếp' : query.sort.label,
      active: query.sort != CatalogSort.store,
      onTap: sort,
    );

    if (largeText) {
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [categoryBtn, filterBtn, sortBtn],
      );
    }

    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth < 340) {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              categoryBtn,
              const SizedBox(width: 8),
              filterBtn,
              const SizedBox(width: 8),
              sortBtn,
            ],
          ),
        );
      }
      return Row(
        children: [
          Expanded(child: categoryBtn),
          const SizedBox(width: 8),
          Expanded(child: filterBtn),
          const SizedBox(width: 8),
          Expanded(child: sortBtn),
        ],
      );
    });
  }

  Widget _pillButton({
    Key? key,
    IconData? icon,
    IconData? trailingIcon,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    final fillColor =
        active ? KonniColors.brandSoft : KonniColors.surfaceMuted;
    final fgColor = active ? KonniColors.brand : KonniColors.ink;
    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: Material(
        key: key,
        color: fillColor,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              child: ExcludeSemantics(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 16, color: fgColor),
                      const SizedBox(width: 5),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                          color: fgColor,
                        ),
                      ),
                    ),
                    if (trailingIcon != null) ...[
                      const SizedBox(width: 2),
                      Icon(trailingIcon, size: 18, color: fgColor),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _activeFilterChips(
    BuildContext context, {
    EdgeInsetsGeometry padding = const EdgeInsets.fromLTRB(16, 0, 16, 10),
  }) {
    InputChip buildPillChip({
      required Widget label,
      required VoidCallback onDeleted,
    }) =>
        InputChip(
          backgroundColor: KonniColors.brandSoft,
          side: BorderSide.none,
          shape: const StadiumBorder(),
          labelStyle: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: KonniColors.brand,
          ),
          deleteIconColor: KonniColors.brand,
          visualDensity: VisualDensity.standard,
          materialTapTargetSize: MaterialTapTargetSize.padded,
          label: label,
          onDeleted: onDeleted,
        );

    return Padding(
      padding: padding,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (query.inStock)
              buildPillChip(
                label: const Text('Còn hàng'),
                onDeleted: () => update(query.copyWith(inStock: false)),
              ),
            if (query.sale)
              buildPillChip(
                label: const Text('Đang giảm giá'),
                onDeleted: () => update(query.copyWith(sale: false)),
              ),
            if (query.brand.isNotEmpty)
              buildPillChip(
                label: Text('Thương hiệu: ${query.brand}'),
                onDeleted: () => update(query.copyWith(brand: '')),
              ),
            if (query.origin.isNotEmpty)
              buildPillChip(
                label: Text('Xuất xứ: ${query.origin}'),
                onDeleted: () => update(query.copyWith(origin: '')),
              ),
            if (query.minPrice != null || query.maxPrice != null)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width - 32,
                ),
                child: Tooltip(
                  message: _priceLabel(query),
                  child: buildPillChip(
                    label: Text(
                      _priceLabel(query),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    onDeleted: () => update(query.copyWith(clearPrice: true)),
                  ),
                ),
              ),
            TextButton(
              onPressed: () => update(query.clearFilters()),
              style: TextButton.styleFrom(
                foregroundColor: KonniColors.brand,
                minimumSize: const Size(44, 44),
                visualDensity: VisualDensity.standard,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('Xóa bộ lọc'),
            ),
          ],
        ),
      ),
    );
  }
}

String _priceLabel(CatalogQuery q) => q.minPrice == null
    ? 'Đến ${vnd(q.maxPrice!)}'
    : q.maxPrice == null
        ? 'Từ ${vnd(q.minPrice!)}'
        : '${vnd(q.minPrice!)} – ${vnd(q.maxPrice!)}';

List<String> _distinctValues(
  List<Product> products,
  String Function(Product p) getter,
) {
  final map = <String, String>{};
  for (final p in products) {
    final val = getter(p).trim();
    if (val.isEmpty) continue;
    map.putIfAbsent(val.toLowerCase(), () => val);
  }
  final out = map.values.toList()..sort();
  return out;
}

class _DesktopFilterSidebar extends StatelessWidget {
  const _DesktopFilterSidebar({
    required this.shop,
    required this.query,
    required this.onUpdate,
  });

  final Shop shop;
  final CatalogQuery query;
  final ValueChanged<CatalogQuery> onUpdate;

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final p in shop.products) {
      counts.update(p.categoryId, (n) => n + 1, ifAbsent: () => 1);
    }
    final categories = shop.catalog!.categories
        .where((c) =>
            c['active'] != false &&
            (shop.products.isEmpty || (counts[c['id']] ?? 0) > 0))
        .toList();
    final brands = _distinctValues(shop.products, (p) => p.brand);
    final origins = _distinctValues(shop.products, (p) => p.origin);

    return Material(
      color: KonniColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Bộ lọc',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: KonniColors.ink),
                ),
              ),
              if (query.filterCount > 0 || query.category.isNotEmpty)
                TextButton(
                  onPressed: () => onUpdate(
                    const CatalogQuery().copyWith(sort: query.sort),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: KonniColors.brand,
                    minimumSize: const Size(44, 44),
                    shape: const StadiumBorder(),
                  ),
                  child: const Text('Đặt lại'),
                ),
            ],
          ),
          Divider(color: KonniColors.border.withValues(alpha: 0.6)),
          const SizedBox(height: 6),
          const Text('Danh mục',
              style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: KonniColors.ink)),
          const SizedBox(height: 6),
          _sideCategory(
            label: 'Tất cả sản phẩm',
            count: shop.products.length,
            selected: query.category.isEmpty,
            onTap: () => onUpdate(query.copyWith(category: '')),
          ),
          for (final c in categories)
            _sideCategory(
              label: str(c['name']),
              count: counts[c['id']] ?? 0,
              selected: query.category == c['id'],
              onTap: () => onUpdate(query.copyWith(category: str(c['id']))),
            ),
          Divider(height: 20, color: KonniColors.border.withValues(alpha: 0.6)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Chỉ hiện món còn hàng',
                style: TextStyle(fontSize: 13.5)),
            value: query.inStock,
            onChanged: (v) => onUpdate(query.copyWith(inStock: v)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title:
                const Text('Đang giảm giá', style: TextStyle(fontSize: 13.5)),
            value: query.sale,
            onChanged: (v) => onUpdate(query.copyWith(sale: v)),
          ),
          if (brands.isNotEmpty) ...[
            Divider(height: 20, color: KonniColors.border.withValues(alpha: 0.6)),
            const Text('Thương hiệu',
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: KonniColors.ink)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final b in brands)
                  _filterChoiceChip(
                    label: b,
                    fontSize: 12,
                    selected: query.brand.toLowerCase() == b.toLowerCase(),
                    onSelected: (sel) =>
                        onUpdate(query.copyWith(brand: sel ? b : '')),
                  ),
              ],
            ),
          ],
          if (origins.isNotEmpty) ...[
            Divider(height: 20, color: KonniColors.border.withValues(alpha: 0.6)),
            const Text('Xuất xứ',
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: KonniColors.ink)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final o in origins)
                  _filterChoiceChip(
                    label: o,
                    fontSize: 12,
                    selected: query.origin.toLowerCase() == o.toLowerCase(),
                    onSelected: (sel) =>
                        onUpdate(query.copyWith(origin: sel ? o : '')),
                  ),
              ],
            ),
          ],
          Divider(height: 20, color: KonniColors.border.withValues(alpha: 0.6)),
          const Text('Khoảng giá nhanh',
              style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: KonniColors.ink)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _pricePreset('Dưới 100k', null, 100000),
              _pricePreset('100k – 300k', 100000, 300000),
              _pricePreset('Trên 300k', 300000, null),
            ],
          ),
        ],
      ),
      ),
    );
  }

  Widget _sideCategory({
    required String label,
    required int count,
    required bool selected,
    required VoidCallback onTap,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Material(
          color: selected ? KonniColors.brandSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected ? KonniColors.brand : KonniColors.ink,
                        ),
                      ),
                    ),
                    Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 12,
                        color: selected
                            ? KonniColors.brand
                            : KonniColors.inkMuted,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  Widget _pricePreset(String label, int? minP, int? maxP) {
    final active = query.minPrice == minP && query.maxPrice == maxP;
    return _filterChoiceChip(
      label: label,
      fontSize: 12,
      selected: active,
      onSelected: (sel) => onUpdate(
        sel
            ? query.copyWith(clearPrice: true).copyWith(
                  minPrice: minP,
                  maxPrice: maxP,
                )
            : query.copyWith(clearPrice: true),
      ),
    );
  }
}

ChoiceChip _filterChoiceChip({
  required String label,
  required bool selected,
  required ValueChanged<bool> onSelected,
  double fontSize = 13,
}) =>
    ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? KonniColors.brand : KonniColors.ink,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      selected: selected,
      showCheckmark: false,
      backgroundColor: KonniColors.surfaceMuted,
      selectedColor: KonniColors.brandSoft,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      onSelected: onSelected,
    );

class _Notice extends StatelessWidget {
  const _Notice(this.text, {this.action, this.onTap});
  final String text;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: KonniColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                text,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: KonniColors.inkSecondary,
                ),
              ),
              if (action != null) ...[
                const SizedBox(height: 6),
                TextButton(
                  onPressed: onTap,
                  style: TextButton.styleFrom(
                    foregroundColor: KonniColors.brand,
                    minimumSize: const Size(44, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    visualDensity: VisualDensity.standard,
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(action!),
                ),
              ],
            ],
          ),
        ),
      );
}

class _SheetTitle extends StatelessWidget {
  const _SheetTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: KonniColors.ink,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Đóng',
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          style: IconButton.styleFrom(
            backgroundColor: KonniColors.surfaceMuted,
            foregroundColor: KonniColors.inkSecondary,
          ),
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close_rounded, size: 20),
        ),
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
        final activeCats = shop.catalog!.categories
            .where((c) =>
                c['active'] != false &&
                (shop.products.isEmpty || (counts[c['id']] ?? 0) > 0))
            .toList();
        final catIds = activeCats.map((c) => str(c['id'])).toSet();
        final topLevel = activeCats
            .where((c) => !catIds.contains(str(c['parent_id'])))
            .toList();
        final childrenByParent = <String, List<Json>>{};
        for (final c in activeCats) {
          final parentId = str(c['parent_id']);
          if (parentId.isNotEmpty && catIds.contains(parentId)) {
            childrenByParent.putIfAbsent(parentId, () => []).add(c);
          }
        }

        Widget categoryTile(Json c, {bool child = false}) {
          final isSelected = c['id'] == selected;
          return Padding(
            padding: EdgeInsets.only(left: child ? 20 : 0, bottom: 8),
            child: Material(
              color: isSelected
                  ? KonniColors.brandSoft
                  : KonniColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                minTileHeight: child ? 52 : 60,
                visualDensity: VisualDensity.standard,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: child ? 40 : 46,
                    height: child ? 40 : 46,
                    child: ProductImage(src: str(c['image'])),
                  ),
                ),
                title: Text(
                  str(c['name']),
                  style: TextStyle(
                    fontSize: child ? 14 : 15,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    color: isSelected ? KonniColors.brand : KonniColors.ink,
                  ),
                ),
                subtitle: Text(
                  '${counts[c['id']] ?? 0} sản phẩm',
                  style: const TextStyle(
                    fontSize: 12,
                    color: KonniColors.inkMuted,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                trailing: isSelected
                    ? const Icon(
                        Icons.check_rounded,
                        color: KonniColors.brand,
                        size: 20,
                      )
                    : null,
                onTap: () => Navigator.pop(context, str(c['id'])),
              ),
            ),
          );
        }

        final allSelected = selected.isEmpty;
        return SafeArea(
            top: false,
            child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .78,
            child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(children: [
                  const _SheetTitle('Bạn muốn mua gì?'),
                  const SizedBox(height: 10),
                  Expanded(
                      child: ListView(children: [
                    Material(
                      color: allSelected
                          ? KonniColors.brandSoft
                          : KonniColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(16),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        minTileHeight: 60,
                        visualDensity: VisualDensity.standard,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 4),
                        leading: Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: allSelected
                                ? Colors.white
                                : KonniColors.surfaceMuted,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.grid_view_rounded,
                            color: KonniColors.brand,
                          ),
                        ),
                        title: Text(
                          'Tất cả sản phẩm',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: allSelected
                                ? KonniColors.brand
                                : KonniColors.ink,
                          ),
                        ),
                        subtitle: Text(
                          '${shop.products.length} sản phẩm',
                          style: const TextStyle(
                            fontSize: 12,
                            color: KonniColors.inkMuted,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        trailing: allSelected
                            ? const Icon(
                                Icons.check_rounded,
                                color: KonniColors.brand,
                                size: 20,
                              )
                            : null,
                        onTap: () => Navigator.pop(context, ''),
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (final c in topLevel) ...[
                      categoryTile(c),
                      for (final sub
                          in childrenByParent[str(c['id'])] ?? const [])
                        categoryTile(sub, child: true),
                    ],
                  ])),
                ]))));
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
  late String brandFilter = widget.initial.brand;
  late String originFilter = widget.initial.origin;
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
    if (min != null && max != null && min > max) {
      return 'Giá từ phải nhỏ hơn hoặc bằng giá đến.';
    }
    return null;
  }

  CatalogQuery get draft => CatalogQuery(
        category: widget.initial.category,
        brand: brandFilter,
        origin: originFilter,
        sort: widget.initial.sort,
        sale: sale,
        inStock: inStock,
        minPrice: int.tryParse(minimum.text),
        maxPrice: int.tryParse(maximum.text),
      );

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
        style: const TextStyle(
          fontSize: 14,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: label,
          suffixText: '₫',
          hintText: 'Không giới hạn',
          filled: true,
          fillColor: KonniColors.surfaceMuted,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: KonniColors.ink, width: 1.2),
          ),
        ),
      );

  void _applyPricePreset(int? minP, int? maxP) => setState(() {
        minimum.text = minP?.toString() ?? '';
        maximum.text = maxP?.toString() ?? '';
      });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: widget.shop,
      builder: (context, _) {
        final brands = _distinctValues(widget.shop.products, (p) => p.brand);
        final origins = _distinctValues(widget.shop.products, (p) => p.origin);
        final currentMin = int.tryParse(minimum.text);
        final currentMax = int.tryParse(maximum.text);
        final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
        final safeBottom = MediaQuery.paddingOf(context).bottom;
        final availableH = MediaQuery.sizeOf(context).height -
            bottomInset -
            MediaQuery.paddingOf(context).top -
            56;
        final sheetH = (MediaQuery.sizeOf(context).height * .82 - bottomInset)
            .clamp(160.0, availableH.clamp(160.0, 900.0));
        return Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: SafeArea(
              top: false,
              bottom: bottomInset == 0 && safeBottom > 0,
              child: SizedBox(
                height: sheetH,
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Column(children: [
                      const _SheetTitle('Lọc sản phẩm'),
                      Expanded(
                          child: SingleChildScrollView(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                            const SizedBox(height: 10),
                            const Text('Chọn sản phẩm phù hợp',
                                style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: KonniColors.ink)),
                            const SizedBox(height: 8),
                            Material(
                              color: KonniColors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(16),
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                children: [
                                  SwitchListTile(
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 2),
                                    title: const Text('Chỉ hiện món còn hàng',
                                        style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w500)),
                                    value: inStock,
                                    onChanged: (v) =>
                                        setState(() => inStock = v),
                                  ),
                                  Divider(
                                    height: 1,
                                    indent: 14,
                                    endIndent: 14,
                                    color: KonniColors.border
                                        .withValues(alpha: 0.6),
                                  ),
                                  SwitchListTile(
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 2),
                                    title: const Text('Đang giảm giá',
                                        style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w500)),
                                    value: sale,
                                    onChanged: (v) => setState(() => sale = v),
                                  ),
                                ],
                              ),
                            ),
                            if (brands.isNotEmpty) ...[
                              const SizedBox(height: 20),
                              const Text('Thương hiệu',
                                  style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: KonniColors.ink)),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final b in brands)
                                    _filterChoiceChip(
                                      label: b,
                                      selected: brandFilter.toLowerCase() ==
                                          b.toLowerCase(),
                                      onSelected: (sel) => setState(
                                          () => brandFilter = sel ? b : ''),
                                    ),
                                ],
                              ),
                            ],
                            if (origins.isNotEmpty) ...[
                              const SizedBox(height: 20),
                              const Text('Xuất xứ',
                                  style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: KonniColors.ink)),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final o in origins)
                                    _filterChoiceChip(
                                      label: o,
                                      selected: originFilter.toLowerCase() ==
                                          o.toLowerCase(),
                                      onSelected: (sel) => setState(
                                          () => originFilter = sel ? o : ''),
                                    ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 20),
                            const Text('Khoảng giá',
                                style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: KonniColors.ink)),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                _filterChoiceChip(
                                  label: 'Dưới 100k',
                                  selected: currentMin == null &&
                                      currentMax == 100000,
                                  onSelected: (sel) => sel
                                      ? _applyPricePreset(null, 100000)
                                      : _applyPricePreset(null, null),
                                ),
                                _filterChoiceChip(
                                  label: '100k – 300k',
                                  selected: currentMin == 100000 &&
                                      currentMax == 300000,
                                  onSelected: (sel) => sel
                                      ? _applyPricePreset(100000, 300000)
                                      : _applyPricePreset(null, null),
                                ),
                                _filterChoiceChip(
                                  label: 'Trên 300k',
                                  selected: currentMin == 300000 &&
                                      currentMax == null,
                                  onSelected: (sel) => sel
                                      ? _applyPricePreset(300000, null)
                                      : _applyPricePreset(null, null),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            LayoutBuilder(builder: (context, constraints) {
                              if (MediaQuery.textScalerOf(context).scale(14) >
                                  21) {
                                return Column(children: [
                                  priceField('Giá từ', minimum),
                                  const SizedBox(height: 12),
                                  priceField('Giá đến', maximum)
                                ]);
                              }
                              return Row(children: [
                                Expanded(child: priceField('Giá từ', minimum)),
                                const SizedBox(width: 12),
                                Expanded(child: priceField('Giá đến', maximum))
                              ]);
                            }),
                            if (error != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Text(
                                  error!,
                                  style: const TextStyle(
                                    color: KonniColors.danger,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 10),
                            TextButton(
                              onPressed: () => setState(() {
                                sale = false;
                                inStock = false;
                                brandFilter = '';
                                originFilter = '';
                                minimum.clear();
                                maximum.clear();
                              }),
                              style: TextButton.styleFrom(
                                foregroundColor: KonniColors.inkSecondary,
                                minimumSize: const Size(44, 44),
                                shape: const StadiumBorder(),
                                visualDensity: VisualDensity.standard,
                              ),
                              child: const Text('Đặt lại bộ lọc'),
                            ),
                            const SizedBox(height: 12),
                          ]))),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          key: const Key('apply-catalog-filters'),
                          onPressed: error == null
                              ? () => Navigator.pop(context, draft)
                              : null,
                          style: FilledButton.styleFrom(
                            elevation: 0,
                            backgroundColor: KonniColors.brand,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(double.infinity, 48),
                            visualDensity: VisualDensity.standard,
                            shape: const StadiumBorder(),
                            textStyle: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          child: Text(error == null
                              ? 'Xem ${draft.apply(widget.shop.products).length} sản phẩm'
                              : 'Kiểm tra lại khoảng giá'),
                        ),
                      ),
                    ])))));
      });
}

class _CatalogGridSkeleton extends StatelessWidget {
  const _CatalogGridSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget card() => Expanded(
          child: Container(
            height: 236,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: KonniColors.canvas,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: KonniColors.border),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KonniSkeletonBox(
                  height: 118,
                  width: double.infinity,
                  color: KonniColors.surfaceStage,
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                ),
                SizedBox(height: 10),
                KonniSkeletonBox(
                  height: 13,
                  width: double.infinity,
                ),
                SizedBox(height: 6),
                KonniSkeletonBox(
                  height: 13,
                  width: 96,
                ),
                Spacer(),
                KonniSkeletonBox(
                  height: 36,
                  width: double.infinity,
                  color: KonniColors.brandSoft,
                  borderRadius: BorderRadius.all(Radius.circular(10)),
                ),
              ],
            ),
          ),
        );

    return Semantics(
      label: 'Đang tải danh sách sản phẩm',
      child: ExcludeSemantics(
        child: KonniShimmer(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              children: [
                Row(children: [
                  card(),
                  const SizedBox(width: 10),
                  card(),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  card(),
                  const SizedBox(width: 10),
                  card(),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
