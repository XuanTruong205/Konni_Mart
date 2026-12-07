// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'package:flutter/material.dart';
import 'api.dart';
import 'shop.dart';

/// A route-local search session. Query, mode and branch changes invalidate all
/// outstanding pages; going to product detail leaves this state/scroll intact.
class DiscoverySearchResults extends StatefulWidget {
  const DiscoverySearchResults(
      {super.key,
      required this.shop,
      required this.query,
      required this.suggestions,
      required this.onOpen,
      required this.onSubmit,
      required this.imageBuilder});
  final Shop shop;
  final String query;
  final bool suggestions;
  final void Function(Product) onOpen;
  final VoidCallback onSubmit;
  final Widget Function(String) imageBuilder;
  @override
  State<DiscoverySearchResults> createState() => _DiscoverySearchResultsState();
}

class _DiscoverySearchResultsState extends State<DiscoverySearchResults> {
  Timer? _timer;
  int _generation = 0;
  List<Product> _items = [];
  bool _loading = false;
  String? _error;
  int? _next;
  String _branch = '';
  final _scroll = ScrollController();
  String get input => widget.query.trim();
  @override
  void initState() {
    super.initState();
    _branch = widget.shop.catalog?.branchId ?? '';
    widget.shop.addListener(_shopChanged);
    _restart();
  }

  @override
  void didUpdateWidget(covariant DiscoverySearchResults old) {
    super.didUpdateWidget(old);
    if (old.shop != widget.shop) {
      old.shop.removeListener(_shopChanged);
      widget.shop.addListener(_shopChanged);
    }
    if (old.query != widget.query ||
        old.suggestions != widget.suggestions ||
        old.shop != widget.shop) {
      _branch = widget.shop.catalog?.branchId ?? '';
      _restart();
    }
  }

  void _shopChanged() {
    final branch = widget.shop.catalog?.branchId ?? '';
    if (branch != _branch) {
      _branch = branch;
      setState(_restart);
    }
  }

  void _restart() {
    _timer?.cancel();
    _generation++;
    _items = [];
    _error = null;
    _next = null;
    _loading = input.isNotEmpty;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (input.isEmpty) return;
    _timer = Timer(
        Duration(milliseconds: widget.suggestions ? 220 : 0), () => _load());
  }

  Future<void> _load({bool more = false}) async {
    final generation = _generation;
    final offset = more ? _next ?? 0 : 0;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.shop.api.searchProducts(input, _branch,
          suggestions: widget.suggestions, offset: offset);
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = more
            ? {
                for (final p in [..._items, ...result.items]) p.id: p
              }.values.toList()
            : result.items;
        _next = result.nextOffset;
      });
    } catch (error) {
      if (mounted && generation == _generation)
        setState(() => _error = error is ApiError
            ? error.message
            : 'Chưa tìm kiếm được. Hãy thử lại.');
    } finally {
      if (mounted && generation == _generation)
        setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _generation++;
    widget.shop.removeListener(_shopChanged);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (input.isEmpty)
      return const Padding(
          padding: EdgeInsets.all(24),
          child: Text('Nhập tên, thương hiệu, quy cách hoặc mã sản phẩm.'));
    return ListView(
        controller: _scroll,
        padding: const EdgeInsets.all(16),
        children: [
          Text(widget.suggestions ? 'Gợi ý sản phẩm' : 'Kết quả tìm kiếm',
              style: Theme.of(context).textTheme.titleMedium),
          const Text('Giá và tồn được kiểm tra lại khi mở sản phẩm.'),
          const SizedBox(height: 12),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          if (_error != null)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                      const Text('Chưa thể xác nhận kết quả mới nhất.'),
                      TextButton(
                          onPressed: _loading
                              ? null
                              : () => _load(more: _items.isNotEmpty),
                          child: const Text('Thử lại')),
                    ])),
          if (!_loading && _error == null && _items.isEmpty)
            const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text('Không tìm thấy sản phẩm phù hợp.')),
          for (final product in _items)
            Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                    margin: EdgeInsets.zero,
                    child: InkWell(
                      key: Key('search-sku-${product.id}'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => widget.onOpen(product),
                      child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                    width: 48,
                                    height: 48,
                                    child: widget.imageBuilder(product.image)),
                                const SizedBox(width: 12),
                                Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                      Text(product.name,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall),
                                      if (product.displayUnit.isNotEmpty)
                                        Text(product.displayUnit),
                                      if (product.brand.isNotEmpty)
                                        Text(product.brand),
                                      Text(
                                          !product.purchasable
                                              ? 'Đang cập nhật thông tin'
                                              : product.stock <= 0
                                                  ? 'Hết hàng'
                                                  : vnd(product.price),
                                          style: TextStyle(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .primary,
                                              fontWeight: FontWeight.w600)),
                                    ])),
                              ])),
                    ))),
          if (widget.suggestions && !_loading && _error == null)
            TextButton(
                onPressed: widget.onSubmit,
                child: const Text('Xem tất cả kết quả')),
          if (!widget.suggestions && _next != null && _error == null)
            TextButton(
                onPressed: _loading ? null : () => _load(more: true),
                child: const Text('Xem thêm sản phẩm')),
        ]);
  }
}
