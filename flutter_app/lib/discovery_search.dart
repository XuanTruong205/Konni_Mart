// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'package:flutter/material.dart';
import 'api.dart';
import 'konni_theme.dart';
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
      required this.imageBuilder,
      this.onPickKeyword});
  final Shop shop;
  final String query;
  final bool suggestions;
  final void Function(Product) onOpen;
  final VoidCallback onSubmit;
  final Widget Function(String) imageBuilder;
  final ValueChanged<String>? onPickKeyword;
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
    const bgBand = Color(0xfff4f5f7);
    const hairline = Color(0xffe5e7eb);
    const charcoal = Color(0xff111827);
    const subText = Color(0xff6b7280);

    if (input.isEmpty) {
      final hotKeywords = widget.shop.catalog?.hotKeywords ?? const <Json>[];
      return Container(
        color: bgBand,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (hotKeywords.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: hairline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.local_fire_department_rounded,
                            size: 18, color: KonniColors.brand),
                        SizedBox(width: 6),
                        Text(
                          'Tìm kiếm nổi bật',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: charcoal,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final item in hotKeywords)
                          InkWell(
                            onTap: widget.onPickKeyword == null
                                ? null
                                : () => widget.onPickKeyword!(str(item['keyword'])),
                            borderRadius: BorderRadius.circular(99),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(
                                color: const Color(0xfff4f5f7),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(color: const Color(0xffe5e7eb)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    str(item['keyword']),
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: charcoal,
                                    ),
                                  ),
                                  if (str(item['badge']).trim().isNotEmpty) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 1.5),
                                      decoration: BoxDecoration(
                                        color: KonniColors.brand,
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                      child: Text(
                                        str(item['badge']).trim(),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            const Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.search_rounded, size: 32, color: subText),
                  SizedBox(height: 10),
                  Text(
                    'Nhập tên, thương hiệu, quy cách hoặc mã sản phẩm.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13.5, color: subText),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      color: bgBand,
      child: ListView(
        controller: _scroll,
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.suggestions ? 'Gợi ý sản phẩm' : 'Kết quả tìm kiếm',
                  style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: charcoal),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Giá và tồn được kiểm tra lại khi mở sản phẩm.',
                  style: TextStyle(fontSize: 12, color: subText),
                ),
              ],
            ),
          ),
          if (_loading)
            const LinearProgressIndicator(
                minHeight: 2, color: KonniColors.brand),
          if (_error != null)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_error!,
                      style: TextStyle(
                          fontSize: 13.5,
                          color: Theme.of(context).colorScheme.error)),
                  const SizedBox(height: 2),
                  const Text('Chưa thể xác nhận kết quả mới nhất.',
                      style: TextStyle(fontSize: 12.5, color: subText)),
                  TextButton(
                    onPressed: _loading
                        ? null
                        : () => _load(more: _items.isNotEmpty),
                    child: const Text('Thử lại'),
                  ),
                ],
              ),
            ),
          if (!_loading && _error == null && _items.isEmpty)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
              child: const Column(
                children: [
                  Icon(Icons.search_off_rounded, size: 30, color: subText),
                  SizedBox(height: 8),
                  Text('Không tìm thấy sản phẩm phù hợp.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: subText)),
                ],
              ),
            ),
          if (_items.isNotEmpty)
            Material(
              color: Colors.white,
              child: Column(
                children: [
                  const Divider(height: 1, color: hairline),
                  for (var i = 0; i < _items.length; i++) ...[
                    if (i > 0)
                      const Divider(
                          height: 1,
                          indent: 80,
                          endIndent: 16,
                          color: hairline),
                    InkWell(
                      key: Key('search-sku-${_items[i].id}'),
                      onTap: () => widget.onOpen(_items[i]),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                width: 54,
                                height: 54,
                                color: const Color(0xfff4f5f7),
                                padding: const EdgeInsets.all(4),
                                child: widget.imageBuilder(_items[i].image),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (_items[i].brand.isNotEmpty)
                                    Text(
                                      _items[i].brand.toUpperCase(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          color: subText),
                                    ),
                                  Text(
                                    _items[i].name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 14,
                                        height: 1.3,
                                        fontWeight: FontWeight.w600,
                                        color: charcoal),
                                  ),
                                  if (_items[i].displayUnit.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      _items[i].displayUnit,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 12, color: subText),
                                    ),
                                  ],
                                  const SizedBox(height: 4),
                                  Text(
                                    !_items[i].purchasable
                                        ? 'Đang cập nhật thông tin'
                                        : _items[i].stock <= 0
                                            ? 'Hết hàng'
                                            : vnd(_items[i].price),
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: !_items[i].purchasable ||
                                              _items[i].stock <= 0
                                          ? subText
                                          : KonniColors.brand,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.only(top: 14),
                              child: Icon(Icons.chevron_right_rounded,
                                  size: 19, color: Color(0xff9ca3af)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (widget.suggestions && !_loading && _error == null)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: OutlinedButton(
                onPressed: widget.onSubmit,
                style: OutlinedButton.styleFrom(
                  foregroundColor: KonniColors.brand,
                  side: const BorderSide(color: Color(0xffe5e7eb)),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('Xem tất cả kết quả',
                    style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
          if (!widget.suggestions && _next != null && _error == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: OutlinedButton(
                onPressed: _loading ? null : () => _load(more: true),
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: KonniColors.brand,
                  side: const BorderSide(color: Color(0xffe5e7eb)),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('Xem thêm sản phẩm',
                    style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
        ],
      ),
    );
  }
}
