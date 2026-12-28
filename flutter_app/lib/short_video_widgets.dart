// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import 'api.dart';
import 'catalog.dart';
import 'purchase_ui.dart';
import 'shop.dart';
import 'short_video_player_surface.dart';

class ShortVideoItem {
  const ShortVideoItem({
    required this.product,
    required this.title,
    required this.caption,
    required this.tag,
    required this.durationLabel,
    this.videoUrl = '',
    this.coverImageUrl = '',
  });

  final Product product;
  final String title;
  final String caption;
  final String tag;
  final String durationLabel;
  final String videoUrl;
  final String coverImageUrl;

  String get displayCover =>
      coverImageUrl.isNotEmpty ? coverImageUrl : product.image;

  bool get hasVideo =>
      videoUrl.startsWith('https://') || videoUrl.startsWith('http://');
}

ShortVideoItem? findAdminShortVideoForProduct(Shop shop, Product product) {
  for (final row in shop.catalog?.shortVideos ?? const <Json>[]) {
    final pid = str(row['productId'] ?? row['product_id']);
    if (pid != product.id) continue;
    return ShortVideoItem(
      product: product,
      title: str(row['title']).isNotEmpty
          ? str(row['title'])
          : _videoTitleFor(product),
      caption: str(row['caption']).isNotEmpty
          ? str(row['caption'])
          : _videoCaptionFor(product),
      tag: str(row['tag']).isNotEmpty ? str(row['tag']) : _videoTagFor(product),
      durationLabel: str(row['durationLabel'] ?? row['duration_label']).isNotEmpty
          ? str(row['durationLabel'] ?? row['duration_label'])
          : '0:15',
      videoUrl: str(row['videoUrl'] ?? row['video_url']).trim(),
      coverImageUrl: str(row['coverImageUrl'] ?? row['cover_image_url']).trim(),
    );
  }
  return null;
}

List<ShortVideoItem> buildShortVideosForShop(Shop shop, {int limit = 6}) {
  final out = <ShortVideoItem>[];
  final usedProductIds = <String>{};

  // 1. Prioritize Admin-managed short videos from /api/v1/catalog
  for (final row in shop.catalog?.shortVideos ?? const <Json>[]) {
    final pid = str(row['productId'] ?? row['product_id']);
    final prod = shop.product(pid);
    if (prod == null || prod.stock <= 0 || !prod.purchasable) continue;
    if (!usedProductIds.add(prod.id)) continue;
    out.add(ShortVideoItem(
      product: prod,
      title: str(row['title']).isNotEmpty ? str(row['title']) : _videoTitleFor(prod),
      caption: str(row['caption']).isNotEmpty ? str(row['caption']) : _videoCaptionFor(prod),
      tag: str(row['tag']).isNotEmpty ? str(row['tag']) : _videoTagFor(prod),
      durationLabel: str(row['durationLabel'] ?? row['duration_label']).isNotEmpty
          ? str(row['durationLabel'] ?? row['duration_label'])
          : '0:15',
      videoUrl: str(row['videoUrl'] ?? row['video_url']).trim(),
      coverImageUrl: str(row['coverImageUrl'] ?? row['cover_image_url']).trim(),
    ));
    if (out.length >= limit) return out;
  }

  final stocked = shop.products
      .where((p) =>
          p.stock > 0 &&
          p.purchasable &&
          p.image.isNotEmpty &&
          !usedProductIds.contains(p.id))
      .toList();
  if (stocked.isEmpty) return out;

  final seenGroups = <String>{};
  for (final p in stocked) {
    final key = p.groupId.isNotEmpty ? p.groupId : p.id;
    if (seenGroups.add(key)) {
      out.add(ShortVideoItem(
        product: p,
        title: _videoTitleFor(p),
        caption: _videoCaptionFor(p),
        tag: _videoTagFor(p),
        durationLabel: '0:15',
      ));
    }
    if (out.length >= limit) break;
  }
  return out;
}

String _videoTagFor(Product p) {
  final lower = '${p.name} ${p.brand}'.toLowerCase();
  if (lower.contains('sữa') || lower.contains('meiji') || lower.contains('morinaga')) {
    return 'Soi Date & Cách pha';
  }
  if (lower.contains('bỉm') || lower.contains('merries') || lower.contains('moony')) {
    return 'Test thấm hút 15s';
  }
  if (lower.contains('bình') || lower.contains('pigeon') || lower.contains('tắm')) {
    return 'Mở hộp tại shop';
  }
  return 'Soi Date mới';
}

String _videoTitleFor(Product p) {
  final lower = '${p.name} ${p.brand}'.toLowerCase();
  if (lower.contains('sữa') || lower.contains('meiji') || lower.contains('morinaga')) {
    return 'Soi hạn sử dụng & mẹo pha ${p.brand.isNotEmpty ? p.brand : p.name}';
  }
  if (lower.contains('bỉm') || lower.contains('merries') || lower.contains('moony')) {
    return 'Cận cảnh chất bông mềm ${p.brand.isNotEmpty ? p.brand : p.name}';
  }
  return 'Mở hộp & kiểm tra tem Nhật ${p.brand.isNotEmpty ? p.brand : p.name}';
}

String _videoCaptionFor(Product p) {
  final lower = '${p.name} ${p.brand}'.toLowerCase();
  if (lower.contains('sữa') || lower.contains('meiji') || lower.contains('morinaga')) {
    return 'Hàng nội địa Nhật chuẩn bill, date xa chính hãng tại Konni Mart. Pha nước 70°C giữ trọn dinh dưỡng cho bé.';
  }
  if (lower.contains('bỉm') || lower.contains('merries') || lower.contains('moony')) {
    return 'Lõi thấm thoáng khí kiểu Nhật, chống tràn đêm 12 giờ. Đủ size NB – XL giao nhanh trong ngày.';
  }
  return 'Quay trực tiếp tại cửa hàng Konni Mart — kiểm tra mã vạch JAN Nhật & hạn sử dụng mới trước khi giao.';
}

/// Horizontal 9:16 Shoppertainment strip for HomePage.
class ShortVideoShelf extends StatelessWidget {
  const ShortVideoShelf({super.key, required this.shop});
  final Shop shop;

  @override
  Widget build(BuildContext context) {
    final items = buildShortVideosForShop(shop);
    if (items.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Icon(Icons.play_circle_outline_rounded, size: 18, color: brand),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                'Review 15s · Soi Date & Mở hộp',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: inkDark,
                ),
              ),
            ),
            Text(
              'Quay tại shop',
              style: TextStyle(
                fontSize: 11.5,
                color: inkMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 196,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final item = items[index];
              return _ShortVideoCard(
                item: item,
                onTap: () => openShortVideoReel(
                  context,
                  shop: shop,
                  items: items,
                  initialIndex: index,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ShortVideoCard extends StatelessWidget {
  const _ShortVideoCard({required this.item, required this.onTap});
  final ShortVideoItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 124,
      child: Material(
        color: const Color(0xff111827),
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ProductImage(src: item.displayCover, fit: BoxFit.cover),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x44000000),
                      Color(0x11000000),
                      Color(0xd9111827),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 7,
                left: 7,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.play_arrow_rounded,
                          size: 12, color: Colors.white),
                      const SizedBox(width: 2),
                      Text(
                        item.durationLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Center(
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Colors.black45,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white70, width: 1.2),
                  ),
                  child: const Icon(Icons.play_arrow_rounded,
                      color: Colors.white, size: 22),
                ),
              ),
              Positioned(
                left: 8,
                right: 8,
                bottom: 8,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: brand,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        item.tag,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        height: 1.2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      vnd(item.product.price),
                      style: const TextStyle(
                        color: Color(0xffe5e7eb),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact 1-tap Review 15s banner for Product Detail page.
class ProductShortVideoBanner extends StatelessWidget {
  const ProductShortVideoBanner({
    super.key,
    required this.shop,
    required this.product,
  });

  final Shop shop;
  final Product product;

  @override
  Widget build(BuildContext context) {
    final item = findAdminShortVideoForProduct(shop, product) ??
        ShortVideoItem(
          product: product,
          title: _videoTitleFor(product),
          caption: _videoCaptionFor(product),
          tag: _videoTagFor(product),
          durationLabel: '0:15',
        );
    return Material(
      color: const Color(0xfff4f5f7),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: Color(0xffe5e7eb)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openShortVideoReel(
          context,
          shop: shop,
          items: [item],
          initialIndex: 0,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: brand,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.play_arrow_rounded,
                    color: Colors.white, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: inkDark,
                      ),
                    ),
                    Text(
                      item.caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: inkMuted),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded,
                  size: 18, color: inkMuted),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> openShortVideoReel(
  BuildContext context, {
  required Shop shop,
  required List<ShortVideoItem> items,
  int initialIndex = 0,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _ShortVideoReelPlayer(
        shop: shop,
        items: items,
        initialIndex: initialIndex,
      ),
    ),
  );
}

class _ShortVideoReelPlayer extends StatefulWidget {
  const _ShortVideoReelPlayer({
    required this.shop,
    required this.items,
    required this.initialIndex,
  });

  final Shop shop;
  final List<ShortVideoItem> items;
  final int initialIndex;

  @override
  State<_ShortVideoReelPlayer> createState() => _ShortVideoReelPlayerState();
}

class _ShortVideoReelPlayerState extends State<_ShortVideoReelPlayer>
    with SingleTickerProviderStateMixin {
  late final PageController _pageController =
      PageController(initialPage: widget.initialIndex);
  late final AnimationController _progress = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 15),
  );
  late int _currentPage = widget.initialIndex;
  bool _paused = false;
  bool _muted = true;
  double? _videoProgress;

  @override
  void initState() {
    super.initState();
    _progress.repeat();
  }

  @override
  void dispose() {
    _progress.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _togglePlay() {
    setState(() => _paused = !_paused);
    if (_paused) {
      _progress.stop();
    } else {
      _progress.repeat();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: PageView.builder(
        controller: _pageController,
        scrollDirection: Axis.vertical,
        onPageChanged: (page) {
          setState(() {
            _currentPage = page;
            _videoProgress = null;
          });
          if (!_paused) _progress.forward(from: 0);
        },
        itemCount: widget.items.length,
        itemBuilder: (context, index) {
          final item = widget.items[index];
          final product = item.product;
          return GestureDetector(
            onTap: _togglePlay,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (item.hasVideo)
                  ShortVideoPlayerSurface(
                    videoUrl: item.videoUrl,
                    coverUrl: item.displayCover,
                    paused: _paused || index != _currentPage,
                    muted: _muted,
                    onProgress: (p) {
                      if (index == _currentPage && mounted) {
                        setState(() => _videoProgress = p);
                      }
                    },
                  )
                else
                  AnimatedBuilder(
                    animation: _progress,
                    builder: (_, child) => Transform.scale(
                      scale: 1.0 + (_progress.value * 0.08),
                      child: child,
                    ),
                    child: Container(
                      color: const Color(0xff111827),
                      alignment: Alignment.center,
                      child: ProductImage(
                          src: item.displayCover, fit: BoxFit.contain),
                    ),
                  ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x99000000),
                        Color(0x00000000),
                        Color(0x00000000),
                        Color(0xe6111827),
                      ],
                    ),
                  ),
                ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AnimatedBuilder(
                          animation: _progress,
                          builder: (_, __) => ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: item.hasVideo && index == _currentPage
                                  ? (_videoProgress ?? _progress.value)
                                  : _progress.value,
                              minHeight: 3,
                              backgroundColor: Colors.white24,
                              valueColor:
                                  const AlwaysStoppedAnimation(Colors.white),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            ClipOval(
                              child: Image.asset(
                                'assets/konni-mart-logo.jpg',
                                width: 32,
                                height: 32,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Konni Mart',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    'Hệ thống siêu thị · Hàng nội địa Nhật',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (item.hasVideo)
                              IconButton(
                                tooltip: _muted ? 'Bật tiếng' : 'Tắt tiếng',
                                onPressed: () =>
                                    setState(() => _muted = !_muted),
                                icon: Icon(
                                  _muted
                                      ? Icons.volume_off_rounded
                                      : Icons.volume_up_rounded,
                                  color: Colors.white,
                                ),
                              ),
                            IconButton(
                              tooltip: 'Đóng',
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.close_rounded,
                                  color: Colors.white),
                            ),
                          ],
                        ),
                        const Spacer(),
                        if (_paused)
                          const Center(
                            child: Icon(Icons.play_circle_filled_rounded,
                                size: 64, color: Colors.white70),
                          ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          margin: const EdgeInsets.only(bottom: 6),
                          decoration: BoxDecoration(
                            color: brand,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            item.tag,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          item.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.caption,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: SizedBox(
                                  width: 46,
                                  height: 46,
                                  child: ProductImage(
                                      src: product.image, fit: BoxFit.cover),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      product.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: inkDark,
                                      ),
                                    ),
                                    Text(
                                      vnd(product.price),
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: brand,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              OutlinedButton(
                                onPressed: () {
                                  Navigator.pop(context);
                                  pushProduct(context, widget.shop, product);
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: inkDark,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10),
                                  minimumSize: const Size(0, 36),
                                ),
                                child: const Text('Xem'),
                              ),
                              const SizedBox(width: 6),
                              FilledButton(
                                onPressed: () async {
                                  final res = await widget.shop.addToCart(
                                    product.id,
                                    1,
                                    expectedBranch:
                                        widget.shop.catalog?.branchId ?? '',
                                    expectedPrice: product.price,
                                    expectedUnit: product.displayUnit,
                                  );
                                  if (!context.mounted || res.quantity <= 0) {
                                    return;
                                  }
                                  showAddedToCartToast(
                                    context,
                                    productName: product.name,
                                    addedQuantity: res.quantity,
                                    totalInCart: widget.shop.count,
                                  );
                                },
                                style: FilledButton.styleFrom(
                                  backgroundColor: brand,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12),
                                  minimumSize: const Size(0, 36),
                                ),
                                child: const Text('+ Giỏ'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
