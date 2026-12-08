import 'api.dart';

enum CatalogSort {
  store('Cửa hàng đề xuất'),
  newest('Mới nhất'),
  bestSelling('Bán chạy'),
  biggestDiscount('Giảm giá nhiều nhất'),
  priceLow('Giá thấp đến cao'),
  priceHigh('Giá cao đến thấp'),
  name('Tên A–Z');

  const CatalogSort(this.label);
  final String label;
}

class CatalogQuery {
  const CatalogQuery({
    this.category = '',
    this.brand = '',
    this.origin = '',
    this.sale = false,
    this.inStock = false,
    this.minPrice,
    this.maxPrice,
    this.sort = CatalogSort.store,
  });

  final String category, brand, origin;
  final bool sale, inStock;
  final int? minPrice, maxPrice;
  final CatalogSort sort;
  int get filterCount =>
      (brand.isNotEmpty ? 1 : 0) +
      (origin.isNotEmpty ? 1 : 0) +
      (sale ? 1 : 0) +
      (inStock ? 1 : 0) +
      (minPrice != null || maxPrice != null ? 1 : 0);

  CatalogQuery copyWith({
    String? category,
    String? brand,
    String? origin,
    bool? sale,
    bool? inStock,
    CatalogSort? sort,
    int? minPrice,
    int? maxPrice,
    bool clearPrice = false,
  }) =>
      CatalogQuery(
        category: category ?? this.category,
        brand: brand ?? this.brand,
        origin: origin ?? this.origin,
        sale: sale ?? this.sale,
        inStock: inStock ?? this.inStock,
        sort: sort ?? this.sort,
        minPrice: clearPrice ? null : minPrice ?? this.minPrice,
        maxPrice: clearPrice ? null : maxPrice ?? this.maxPrice,
      );

  CatalogQuery clearFilters() => CatalogQuery(category: category, sort: sort);

  List<Product> apply(List<Product> source) {
    final brandNeedle = brand.trim().toLowerCase();
    final originNeedle = origin.trim().toLowerCase();
    final result = source
        .where((p) =>
            (category.isEmpty || p.categoryId == category) &&
            (brandNeedle.isEmpty ||
                p.brand.trim().toLowerCase() == brandNeedle) &&
            (originNeedle.isEmpty ||
                p.origin.trim().toLowerCase() == originNeedle) &&
            (!sale || p.originalPrice > p.price) &&
            (!inStock || p.stock > 0) &&
            (minPrice == null || p.price >= minPrice!) &&
            (maxPrice == null || p.price <= maxPrice!))
        .toList();
    if (sort == CatalogSort.store) return result;
    final positions = {for (var i = 0; i < source.length; i++) source[i].id: i};
    double discountRatio(Product p) => p.originalPrice > p.price && p.originalPrice > 0
        ? (p.originalPrice - p.price) / p.originalPrice
        : 0;
    bool hasTag(Product p, List<String> needles) => p.tags.any((t) {
          final lower = t.toLowerCase();
          return needles.any(lower.contains);
        });
    result.sort((a, b) {
      final comparison = switch (sort) {
        CatalogSort.newest =>
          (hasTag(b, const ['new', 'moi', 'mới']) ? 1 : 0)
              .compareTo(hasTag(a, const ['new', 'moi', 'mới']) ? 1 : 0),
        CatalogSort.bestSelling => (() {
            final tagCmp = (hasTag(b, const ['best', 'ban chay', 'bán chạy', 'hot'])
                    ? 1
                    : 0)
                .compareTo(
                    hasTag(a, const ['best', 'ban chay', 'bán chạy', 'hot'])
                        ? 1
                        : 0);
            if (tagCmp != 0) return tagCmp;
            return b.ratingCount.compareTo(a.ratingCount);
          })(),
        CatalogSort.biggestDiscount =>
          discountRatio(b).compareTo(discountRatio(a)),
        CatalogSort.priceLow => a.price.compareTo(b.price),
        CatalogSort.priceHigh => b.price.compareTo(a.price),
        CatalogSort.name =>
          foldVietnamese(a.name).compareTo(foldVietnamese(b.name)),
        CatalogSort.store => 0,
      };
      return comparison != 0
          ? comparison
          : positions[a.id]!.compareTo(positions[b.id]!);
    });
    return result;
  }
}

/// Owned by StoreShell, so leaving the tab does not lose browsing context.
/// Never persisted together with buyer credentials or checkout drafts.
class CatalogBrowseState {
  CatalogBrowseState({this.query = const CatalogQuery()});
  CatalogQuery query;
  double offset = 0;
  String? branchId;
  int revision = 0;

  void open({String category = '', bool sale = false}) {
    query = query.copyWith(category: category, sale: sale);
    offset = 0;
    revision++;
  }

  void bindBranch(String branch) {
    if (branchId != null && branchId != branch) {
      query = const CatalogQuery();
      offset = 0;
    }
    branchId = branch;
  }
}
