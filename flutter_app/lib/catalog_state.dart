import 'api.dart';

enum CatalogSort {
  store('Cửa hàng đề xuất'),
  priceLow('Giá thấp đến cao'),
  priceHigh('Giá cao đến thấp'),
  name('Tên A–Z');

  const CatalogSort(this.label);
  final String label;
}

class CatalogQuery {
  const CatalogQuery(
      {this.category = '',
      this.sale = false,
      this.inStock = false,
      this.minPrice,
      this.maxPrice,
      this.sort = CatalogSort.store});

  final String category;
  final bool sale, inStock;
  final int? minPrice, maxPrice;
  final CatalogSort sort;
  int get filterCount =>
      (sale ? 1 : 0) +
      (inStock ? 1 : 0) +
      (minPrice != null || maxPrice != null ? 1 : 0);

  CatalogQuery copyWith(
          {String? category,
          bool? sale,
          bool? inStock,
          CatalogSort? sort,
          int? minPrice,
          int? maxPrice,
          bool clearPrice = false}) =>
      CatalogQuery(
          category: category ?? this.category,
          sale: sale ?? this.sale,
          inStock: inStock ?? this.inStock,
          sort: sort ?? this.sort,
          minPrice: clearPrice ? null : minPrice ?? this.minPrice,
          maxPrice: clearPrice ? null : maxPrice ?? this.maxPrice);

  CatalogQuery clearFilters() => CatalogQuery(category: category, sort: sort);

  List<Product> apply(List<Product> source) {
    final result = source
        .where((p) =>
            (category.isEmpty || p.categoryId == category) &&
            (!sale || p.originalPrice > p.price) &&
            (!inStock || p.stock > 0) &&
            (minPrice == null || p.price >= minPrice!) &&
            (maxPrice == null || p.price <= maxPrice!))
        .toList();
    if (sort == CatalogSort.store) return result;
    final positions = {for (var i = 0; i < source.length; i++) source[i].id: i};
    result.sort((a, b) {
      final comparison = switch (sort) {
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
