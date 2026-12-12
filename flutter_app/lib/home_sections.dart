// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'catalog.dart';
import 'member_screens.dart' show LoyaltyPage;
import 'orders.dart';
import 'purchase_ui.dart';
import 'shop.dart';

class HomeBannerCarousel extends StatefulWidget {
  const HomeBannerCarousel({
    super.key,
    required this.banners,
    required this.onOpenBanner,
    this.heroEyebrow = '',
    this.heroTitle = '',
    this.heroSubtitle = '',
    this.onBrowseAll,
  });

  final List<Json> banners;
  final void Function(Json banner) onOpenBanner;
  final String heroEyebrow;
  final String heroTitle;
  final String heroSubtitle;
  final VoidCallback? onBrowseAll;

  @override
  State<HomeBannerCarousel> createState() => _HomeBannerCarouselState();
}

class _HomeBannerCarouselState extends State<HomeBannerCarousel>
    with WidgetsBindingObserver {
  final _controller = PageController();
  Timer? _autoTimer;
  int _page = 0;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) {
      _autoTimer?.cancel();
      _autoTimer = null;
    } else if (mounted) {
      setState(() {});
    }
  }

  void _syncAutoPlay(int count) {
    _autoTimer?.cancel();
    _autoTimer = null;
    if (count <= 1 || !mounted || !_foreground ||
        !TickerMode.of(context) || MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    _autoTimer = Timer.periodic(const Duration(milliseconds: 4500), (_) {
      if (!mounted || !_controller.hasClients) return;
      final next = (_page + 1) % count;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banners = widget.banners;
    final hasHeroCopy = widget.heroEyebrow.isNotEmpty ||
        widget.heroTitle.isNotEmpty ||
        widget.heroSubtitle.isNotEmpty;
    if (banners.isEmpty && !hasHeroCopy) return const SizedBox.shrink();

    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final slides = banners.isNotEmpty
        ? banners
        : <Json>[
            {
              'title': widget.heroTitle.isNotEmpty
                  ? widget.heroTitle
                  : 'Hàng Nhật nội địa chính hãng',
              'subtitle': widget.heroSubtitle,
              'target': 'all',
              'image': '',
            }
          ];
    final activeIndex = _page.clamp(0, slides.length - 1);
    final autoPlayEnabled = _foreground && TickerMode.of(context) &&
        !MediaQuery.disableAnimationsOf(context);
    if (autoPlayEnabled && slides.length > 1 && _autoTimer == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncAutoPlay(slides.length);
      });
    } else if ((!autoPlayEnabled || slides.length <= 1) && _autoTimer != null) {
      _autoTimer?.cancel();
      _autoTimer = null;
    }

    final width = MediaQuery.sizeOf(context).width;
    final baseHeight = scale > 1.35
        ? 248.0
        : width >= 620
            ? 236.0
            : 186.0;

    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
        height: baseHeight,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PageView.builder(
              controller: _controller,
              itemCount: slides.length,
              onPageChanged: (value) {
                setState(() => _page = value);
                _syncAutoPlay(slides.length);
              },
              itemBuilder: (context, index) {
                final banner = slides[index];
                final title = str(banner['title']).trim().isNotEmpty
                    ? str(banner['title']).trim()
                    : 'Hàng Nhật nội địa cho gia đình';
                final subtitle = str(banner['subtitle']).trim().isNotEmpty
                    ? str(banner['subtitle']).trim()
                    : banners.isEmpty
                        ? widget.heroSubtitle
                        : '';
                final ctaText = str(banner['ctaText']).trim().isNotEmpty
                    ? str(banner['ctaText']).trim()
                    : 'Khám phá ngay';
                final hideText = banner['hideText'] == true;
                final isCompactViewport = width < 620;
                final mobileImg = str(banner['mobileImage']).trim();
                final desktopImg = str(banner['image']).trim();
                final image = isCompactViewport && mobileImg.isNotEmpty
                    ? mobileImg
                    : desktopImg;
                final attachHeroKey =
                    index == 0 && (banners.isEmpty || widget.heroTitle.isNotEmpty);

                return Material(
                  color: const Color(0xff231c1e),
                  child: InkWell(
                    onTap: () => banners.isNotEmpty
                        ? widget.onOpenBanner(banner)
                        : widget.onBrowseAll?.call(),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (image.isNotEmpty)
                          ProductImage(src: image, fit: BoxFit.cover)
                        else
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Color(0xff2c1f24),
                                  Color(0xff5e1828),
                                  brand,
                                ],
                              ),
                            ),
                          ),
                        if (!hideText) ...[
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                stops: [0.0, 0.38, 1.0],
                                colors: [
                                  Color(0x00000000),
                                  Color(0x1f140f11),
                                  Color(0xd1140f11),
                                ],
                              ),
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              16,
                              14,
                              slides.length > 1 ? 82 : 16,
                              14,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                  title,
                                  key: attachHeroKey
                                      ? const Key('home-hero-title')
                                      : null,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 17.5,
                                    height: 1.2,
                                    letterSpacing: -0.2,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (subtitle.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                      height: 1.3,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 9),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 11, vertical: 5.5),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          ctaText,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Color(0xff231c1e),
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      const Icon(
                                        Icons.arrow_forward_rounded,
                                        size: 13,
                                        color: brand,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
            if (slides.length > 1)
              Positioned(
                right: 12,
                bottom: 12,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < slides.length; i++)
                        GestureDetector(
                          onTap: () => _controller.animateToPage(
                            i,
                            duration: const Duration(milliseconds: 260),
                            curve: Curves.easeOutCubic,
                          ),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            width: i == activeIndex ? 14 : 5,
                            height: 5,
                            decoration: BoxDecoration(
                              color: i == activeIndex
                                  ? Colors.white
                                  : Colors.white38,
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                        ),
                      const SizedBox(width: 6),
                      Text(
                        '${activeIndex + 1}/${slides.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      ),
    );
  }
}

class HomeCategoryGrid extends StatelessWidget {
  const HomeCategoryGrid({
    super.key,
    required this.shop,
    required this.onBrowse,
    this.cms,
  });
  final Shop shop;
  final void Function({String categoryId, bool offers}) onBrowse;
  final Json? cms;

  static (IconData, Color, Color) _styleForCategory(Json category) {
    final key = '${str(category['id'])} ${str(category['name'])}'.toLowerCase();
    if (key.contains('sua') || key.contains('an dam') || key.contains('baby-food')) {
      return (Icons.child_care_rounded, const Color(0xffffeff2), brand);
    }
    if (key.contains('bim') || key.contains('ta') || key.contains('bottle')) {
      return (Icons.baby_changing_station_rounded, const Color(0xfffff2ec), const Color(0xffc75b28));
    }
    if (key.contains('tam') || key.contains('ve sinh') || key.contains('care')) {
      return (Icons.clean_hands_rounded, const Color(0xfff1f7ff), const Color(0xff2a6bb3));
    }
    if (key.contains('me') || key.contains('di sinh') || key.contains('mom')) {
      return (Icons.spa_rounded, const Color(0xfffdf0f6), const Color(0xffb52b65));
    }
    if (key.contains('thuc pham') || key.contains('grocery') || key.contains('nhat')) {
      return (Icons.rice_bowl_rounded, const Color(0xfffff7ea), const Color(0xffb86b15));
    }
    if (key.contains('nha cua') || key.contains('gia dung') || key.contains('household')) {
      return (Icons.home_outlined, const Color(0xfff1f9f4), const Color(0xff2d7d57));
    }
    return (Icons.category_outlined, blush, brand);
  }

  String _imageForCategory(Json category) {
    final explicit = str(category['image']).trim();
    if (explicit.isNotEmpty) return explicit;
    final id = str(category['id']);
    for (final p in shop.products) {
      if (p.categoryId == id && p.image.isNotEmpty) return p.image;
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    var categories = shop.catalog!.categories
        .where((category) =>
            category['active'] != false &&
            (shop.products.isEmpty ||
                shop.products
                    .any((product) => product.categoryId == category['id'])))
        .toList();
    final cmsCatCfg = object(cms?['homepageCategories']);
    final cmsCatItems = rows(cmsCatCfg['items']);
    if (cmsCatItems.isNotEmpty) {
      final orderMap = <String, Json>{
        for (final item in cmsCatItems) str(item['categoryId']): item,
      };
      categories = categories.where((c) {
        final cfg = orderMap[str(c['id'])];
        return cfg == null || cfg['active'] != false;
      }).map((c) {
        final cfg = orderMap[str(c['id'])];
        if (cfg == null) return c;
        return <String, dynamic>{
          ...c,
          if (str(cfg['displayName']).trim().isNotEmpty)
            'name': str(cfg['displayName']).trim(),
          if (str(cfg['imageUrl']).trim().isNotEmpty)
            'image': str(cfg['imageUrl']).trim(),
          '_cmsOrder': integer(cfg['sortOrder']),
        };
      }).toList()
        ..sort((a, b) =>
            integer(a['_cmsOrder']).compareTo(integer(b['_cmsOrder'])));
    }
    if (categories.isEmpty) return const SizedBox.shrink();

    final configuredMax = integer(cmsCatCfg['maxDisplayCount']);
    final maxCap = configuredMax > 0 ? configuredMax.clamp(1, 16) : 6;

    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: sakuraBorder),
        boxShadow: konniCardShadow,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
        child: LayoutBuilder(builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 640;
          final isLargeText = scale > 1.35;
          final columns = isLargeText
              ? 2
              : isWide
                  ? (categories.length <= 5 ? categories.length + 1 : 7)
                  : (categories.length <= 3 ? categories.length : 4);
          final maxItems = isLargeText
              ? 6
              : isWide
                  ? maxCap
                  : maxCap.clamp(1, 6);
          final visible = categories.take(maxItems).toList();
          const gap = 8.0;
          final tileWidth =
              (constraints.maxWidth - (columns - 1) * gap) / columns;

          // Match mockup: 2 rows of 4 cols on mobile when >= 4 categories, with double-width "Xem tất cả"
          final showWideAllTile = !isLargeText && !isWide && categories.length >= 4 && visible.length == 6;
          final allTileWidth = showWideAllTile ? tileWidth * 2 + gap : tileWidth;

          return Wrap(
            spacing: gap,
            runSpacing: 8,
            children: [
              for (final category in visible)
                _CategoryTile(
                  width: tileWidth,
                  name: str(category['name']),
                  image: _imageForCategory(category),
                  style: _styleForCategory(category),
                  compact: scale <= 1.2,
                  onTap: () => onBrowse(categoryId: str(category['id'])),
                ),
              if (categories.length >= 4 || isWide)
                _AllCategoriesTile(
                  width: allTileWidth,
                  wide: showWideAllTile,
                  onTap: () => onBrowse(),
                ),
            ],
          );
        }),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.width,
    required this.name,
    required this.image,
    required this.style,
    required this.compact,
    required this.onTap,
  });

  final double width;
  final String name;
  final String image;
  final (IconData, Color, Color) style;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: style.$2,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: sakuraBorder.withValues(alpha: .7)),
                ),
                clipBehavior: Clip.antiAlias,
                child: image.isNotEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(4),
                        child: ProductImage(src: image, fit: BoxFit.contain),
                      )
                    : Icon(style.$1, color: style.$3, size: 22),
              ),
              const SizedBox(height: 5),
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: compact ? 11.5 : 12,
                  height: 1.2,
                  color: inkDark,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AllCategoriesTile extends StatelessWidget {
  const _AllCategoriesTile({
    required this.width,
    required this.wide,
    required this.onTap,
  });

  final double width;
  final bool wide;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Material(
        color: sakuraLight,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: sakuraBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 68),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: wide
                ? const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.grid_view_rounded,
                                color: brand, size: 20),
                            SizedBox(height: 3),
                            Text(
                              'Xem tất cả',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: brand,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: 4),
                      Icon(Icons.chevron_right_rounded, color: brand, size: 18),
                    ],
                  )
                : const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.grid_view_rounded, color: brand, size: 22),
                      SizedBox(height: 4),
                      Text(
                        'Tất cả',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: brand,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class FlashSaleSection extends StatelessWidget {
  const FlashSaleSection({
    super.key,
    required this.shop,
    required this.products,
    required this.onSeeAll,
    this.title = 'Flash Sale',
  });

  final Shop shop;
  final List<Product> products;
  final VoidCallback onSeeAll;
  final String title;

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) return const SizedBox.shrink();
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final cardHeight = scale > 1.35 ? 360.0 : 236.0;
    final cardWidth = scale > 1.35
        ? 216.0
        : MediaQuery.sizeOf(context).width >= 620
            ? 186.0
            : 162.0;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: sakuraBorder),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xffffeef2), Color(0xfffff9fa)],
        ),
        boxShadow: konniCardShadow,
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (scale > 1.35 || MediaQuery.sizeOf(context).width < 360) ...[
            Row(
              children: [
                const Icon(Icons.bolt_rounded, color: brand, size: 20),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    title.isNotEmpty ? title : 'Flash Sale',
                    style: const TextStyle(
                      fontSize: 17,
                      color: brand,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const RepaintBoundary(child: _FlashCountdown()),
            Align(
              alignment: Alignment.centerRight,
              child: InkWell(
                onTap: onSeeAll,
                borderRadius: BorderRadius.circular(8),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                  child: Wrap(
                    spacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Xem tất cả',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: brand,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded,
                          size: 16, color: brand),
                    ],
                  ),
                ),
              ),
            ),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.bolt_rounded,
                              color: brand, size: 19),
                          const SizedBox(width: 3),
                          Text(
                            title.isNotEmpty ? title : 'Flash Sale',
                            style: const TextStyle(
                              fontSize: 16,
                              color: brand,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const RepaintBoundary(child: _FlashCountdown()),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                InkWell(
                  onTap: onSeeAll,
                  borderRadius: BorderRadius.circular(8),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 2, vertical: 3),
                    child: Wrap(
                      spacing: 1,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Xem tất cả',
                          style: TextStyle(
                            fontSize: 12,
                            color: brand,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded,
                            size: 15, color: brand),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 6),
          SizedBox(
            height: cardHeight,
            child: LayoutBuilder(builder: (context, constraints) {
              const gap = 10.0;
              final neededWidth =
                  products.length * cardWidth + (products.length - 1) * gap;
              if (neededWidth <= constraints.maxWidth) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < products.length; i++) ...[
                      if (i > 0) const SizedBox(width: gap),
                      SizedBox(
                        width: cardWidth,
                        child: _FlashSaleCard(
                          shop: shop,
                          product: products[i],
                        ),
                      ),
                    ],
                  ],
                );
              }
              return ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: products.length,
                separatorBuilder: (_, __) => const SizedBox(width: gap),
                itemBuilder: (context, index) => SizedBox(
                  width: cardWidth,
                  child: _FlashSaleCard(
                    shop: shop,
                    product: products[index],
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _FlashCountdown extends StatefulWidget {
  const _FlashCountdown();

  @override
  State<_FlashCountdown> createState() => _FlashCountdownState();
}

class _FlashCountdownState extends State<_FlashCountdown> {
  Timer? _timer;
  late Duration _remaining;
  late String _slotLabel;

  (String, Duration) _computeSlot() {
    final now = DateTime.now();
    final slot1Start = DateTime(now.year, now.month, now.day, 11, 0, 0);
    final slot1End = DateTime(now.year, now.month, now.day, 13, 0, 0);
    final slot2Start = DateTime(now.year, now.month, now.day, 20, 0, 0);
    final slot2End = DateTime(now.year, now.month, now.day, 22, 0, 0);
    final endOfDay = DateTime(now.year, now.month, now.day, 23, 59, 59);

    if (!now.isBefore(slot1Start) && now.isBefore(slot1End)) {
      return ('11h–13h', slot1End.difference(now));
    }
    if (!now.isBefore(slot2Start) && now.isBefore(slot2End)) {
      return ('20h–22h', slot2End.difference(now));
    }
    if (now.isBefore(slot1Start)) {
      return ('Khung 11h', slot1Start.difference(now));
    }
    if (now.isBefore(slot2Start)) {
      return ('Khung 20h', slot2Start.difference(now));
    }
    final diff = endOfDay.difference(now);
    return ('Kết thúc', diff.isNegative ? Duration.zero : diff);
  }

  @override
  void initState() {
    super.initState();
    final slot = _computeSlot();
    _slotLabel = slot.$1;
    _remaining = slot.$2;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final next = _computeSlot();
      setState(() {
        _slotLabel = next.$1;
        _remaining = next.$2;
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Widget _digitBox(String value) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xff231c1e),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final hours = _remaining.inHours.toString().padLeft(2, '0');
    final mins = (_remaining.inMinutes % 60).toString().padLeft(2, '0');
    final secs = (_remaining.inSeconds % 60).toString().padLeft(2, '0');
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 2,
      runSpacing: 2,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
          margin: const EdgeInsets.only(right: 2),
          decoration: BoxDecoration(
            color: brand.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            _slotLabel,
            style: const TextStyle(
              fontSize: 10,
              color: brand,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        _digitBox(hours),
        const Text(':',
            style: TextStyle(
                color: Color(0xff231c1e),
                fontSize: 10.5,
                fontWeight: FontWeight.w800)),
        _digitBox(mins),
        const Text(':',
            style: TextStyle(
                color: Color(0xff231c1e),
                fontSize: 10.5,
                fontWeight: FontWeight.w800)),
        _digitBox(secs),
      ],
    );
  }
}

class _FlashSaleCard extends StatelessWidget {
  const _FlashSaleCard({required this.shop, required this.product});
  final Shop shop;
  final Product product;

  @override
  Widget build(BuildContext context) {
    final pct = product.originalPrice > product.price
        ? ((1 - product.price / product.originalPrice) * 100).floor()
        : 0;
    final favorite = shop.favorites.contains(product.id);
    final soldCount = (product.ratingCount > 0
            ? product.ratingCount * 3
            : (product.id.codeUnits.fold<int>(0, (a, b) => a + b) % 14) + 7)
        .clamp(4, 36);
    final totalQuota = soldCount + product.stock;
    final soldRatio =
        totalQuota > 0 ? (soldCount / totalQuota).clamp(0.22, 0.92) : 0.5;
    final almostGone = product.stock <= 5;

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: sakuraBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              InkWell(
                onTap: () => pushProduct(context, shop, product),
                child: ColoredBox(
                  color: const Color(0xfffff9fa),
                  child: SizedBox(
                    height: 74,
                    width: double.infinity,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: ProductImage(
                        src: product.image,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
              ),
              if (pct > 0)
                Positioned(
                  top: 6,
                  left: 6,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: brand,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      '−$pct%',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              Positioned(
                top: 2,
                right: 2,
                child: BouncyFavoriteButton(
                  active: favorite,
                  size: 16,
                  onPressed: () {
                    shop.toggleFavorite(product.id);
                    showAppToast(
                      context,
                      message: !favorite
                          ? 'Đã thêm vào Yêu thích'
                          : 'Đã bỏ khỏi Yêu thích',
                      icon: !favorite
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      iconColor: brand,
                    );
                  },
                ),
              ),
            ],
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(9, 7, 9, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: () => pushProduct(context, shop, product),
                    child: Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.25,
                        color: inkDark,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 4,
                    runSpacing: 1,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        vnd(product.price),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          color: brand,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (product.originalPrice > product.price)
                        Text(
                          vnd(product.originalPrice),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: inkMuted,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  SizedBox(
                    height: 15,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          const ColoredBox(color: Color(0xfffbe3e8)),
                          FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: soldRatio,
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [Color(0xffe11d48), brand],
                                ),
                              ),
                            ),
                          ),
                          Center(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 5),
                              child: Text(
                                almostGone
                                    ? 'Sắp hết · Đã bán $soldCount/$totalQuota'
                                    : 'Đã bán $soldCount/$totalQuota',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  height: 1.1,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  shadows: [
                                    Shadow(
                                      color: Color(0x55000000),
                                      blurRadius: 2,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  QuantityControl(shop: shop, product: product),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class HorizontalProductShelf extends StatelessWidget {
  const HorizontalProductShelf({
    super.key,
    required this.title,
    required this.products,
    required this.shop,
    required this.onSeeAll,
    this.icon,
    this.badgeText,
  });

  final String title;
  final List<Product> products;
  final Shop shop;
  final VoidCallback onSeeAll;
  final IconData? icon;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) return const SizedBox.shrink();
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final showMeta =
        products.any((p) => p.brand.isNotEmpty || p.ratingCount > 0);
    final cardWidth = MediaQuery.sizeOf(context).width >= 620 ? 194.0 : 174.0;
    final imageHeight = (cardWidth - 16.0) / 1.08 + 8.0;
    final textScaleFactor = scale.clamp(1.0, 2.0);
    final cardHeight = imageHeight +
        200.0 * textScaleFactor +
        (showMeta ? 22.0 * textScaleFactor : 0.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(title, icon: icon, action: onSeeAll),
        SizedBox(
          height: cardHeight,
          child: LayoutBuilder(builder: (context, constraints) {
            const gap = 10.0;
            final needed =
                products.length * cardWidth + (products.length - 1) * gap;
            if (needed <= constraints.maxWidth) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < products.length; i++) ...[
                    if (i > 0) const SizedBox(width: gap),
                    SizedBox(
                      width: cardWidth,
                      child: ProductTile(
                        shop: shop,
                        product: products[i],
                        showMetaRow: showMeta,
                        badgeText: badgeText,
                      ),
                    ),
                  ],
                ],
              );
            }
            return ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: products.length,
              separatorBuilder: (_, __) => const SizedBox(width: gap),
              itemBuilder: (context, index) => SizedBox(
                width: cardWidth,
                child: ProductTile(
                  shop: shop,
                  product: products[index],
                  showMetaRow: showMeta,
                  badgeText: badgeText,
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}

class FeaturedBrandsSection extends StatelessWidget {
  const FeaturedBrandsSection({
    super.key,
    required this.products,
    required this.onSelectBrand,
    this.cms,
    this.title = 'Thương hiệu Nhật Bản',
  });

  final List<Product> products;
  final void Function(String brand) onSelectBrand;
  final Json? cms;
  final String title;

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final product in products) {
      final b = product.brand.trim();
      if (b.isEmpty) continue;
      counts[b] = (counts[b] ?? 0) + 1;
    }
    if (counts.isEmpty) return const SizedBox.shrink();

    final cmsBrandRows = rows(cms?['featuredBrands']);
    final cmsByName = <String, Json>{
      for (final b in cmsBrandRows) str(b['name']).trim().toLowerCase(): b,
    };

    var brands = counts.entries.where((e) {
      final cfg = cmsByName[e.key.toLowerCase()];
      return cfg == null || cfg['active'] != false;
    }).toList();

    if (cmsByName.isNotEmpty) {
      brands.sort((a, b) {
        final aCfg = cmsByName[a.key.toLowerCase()];
        final bCfg = cmsByName[b.key.toLowerCase()];
        if (aCfg != null && bCfg != null) {
          return integer(aCfg['sortOrder']).compareTo(integer(bCfg['sortOrder']));
        }
        return b.value.compareTo(a.value);
      });
    } else {
      brands.sort((a, b) => b.value.compareTo(a.value));
    }
    if (brands.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          title.isNotEmpty ? title : 'Thương hiệu Nhật Bản',
          icon: Icons.verified_outlined,
        ),
        SizedBox(
          height: 82,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: brands.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final entry = brands[index];
              final initial = entry.key.characters.first.toUpperCase();
              final logoUrl =
                  str(cmsByName[entry.key.toLowerCase()]?['logoUrl']).trim();
              return Material(
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: sakuraBorder),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onSelectBrand(entry.key),
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 148),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: const BoxDecoration(
                            color: sakuraLight,
                            shape: BoxShape.circle,
                          ),
                          clipBehavior: Clip.antiAlias,
                          alignment: Alignment.center,
                          child: logoUrl.isNotEmpty
                              ? ProductImage(src: logoUrl, fit: BoxFit.cover)
                              : Text(
                                  initial,
                                  style: const TextStyle(
                                    color: brand,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.key,
                              style: const TextStyle(
                                color: inkDark,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${entry.value} sản phẩm',
                              style: const TextStyle(
                                color: inkMuted,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class StoreInfoCard extends StatelessWidget {
  const StoreInfoCard({
    super.key,
    required this.catalog,
    required this.cms,
    required this.onOpenPolicies,
  });

  final Catalog catalog;
  final Json cms;
  final VoidCallback onOpenPolicies;

  @override
  Widget build(BuildContext context) {
    final storeCfg = object(cms['storeInfo']);
    final storeTitle = str(storeCfg['storeName']).trim().isNotEmpty
        ? str(storeCfg['storeName']).trim()
        : catalog.storeName;
    final storeAddress = str(storeCfg['address']).trim().isNotEmpty
        ? str(storeCfg['address']).trim()
        : catalog.storeAddress;
    final storePhone = str(storeCfg['phone']).trim().isNotEmpty
        ? str(storeCfg['phone']).trim()
        : catalog.supportPhone;
    final introText = str(storeCfg['introText']).trim().isNotEmpty
        ? str(storeCfg['introText']).trim()
        : 'Hệ thống Siêu thị Nhật Bản chính hãng';
    final deliveryNote = str(storeCfg['deliveryPolicyNote']).trim().isNotEmpty
        ? str(storeCfg['deliveryPolicyNote']).trim()
        : str(cms['deliveryPolicyNote']).trim().isNotEmpty
            ? str(cms['deliveryPolicyNote']).trim()
            : 'Phí giao và tổng tiền được xác nhận trước khi đặt đơn.';
    final announcement = str(storeCfg['announcement']).trim().isNotEmpty
        ? str(storeCfg['announcement']).trim()
        : str(cms['announcement']).trim();
    final privacyNote = str(storeCfg['privacyPolicyNote']).trim().isNotEmpty
        ? str(storeCfg['privacyPolicyNote']).trim()
        : str(cms['privacyPolicyNote']).trim();

    return PurchasePanel(
      color: Colors.white,
      elevationShadow: true,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipOval(
                child: Image.asset(
                  'assets/konni-mart-logo.jpg',
                  width: 40,
                  height: 40,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      storeTitle,
                      style: const TextStyle(
                        fontSize: 16,
                        color: inkDark,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      introText,
                      style: const TextStyle(fontSize: 12, color: inkMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(color: sakuraBorder, height: 1),
          const SizedBox(height: 12),
          if (storeAddress.isNotEmpty) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.storefront_outlined, size: 18, color: brand),
                const SizedBox(width: 8),
                Expanded(
                  child: SelectableText(
                    storeAddress,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: inkDark,
                      height: 1.4,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          if (storePhone.isNotEmpty) ...[
            Row(
              children: [
                const Icon(Icons.phone_in_talk_outlined,
                    size: 18, color: brand),
                const SizedBox(width: 8),
                Expanded(
                  child: SelectableText(
                    'Liên hệ cửa hàng  $storePhone',
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: inkDark,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.local_shipping_outlined, size: 18, color: brand),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  deliveryNote,
                  style: const TextStyle(
                      fontSize: 13, color: inkMuted, height: 1.45),
                ),
              ),
            ],
          ),
          if (catalog.deliveryZones.isEmpty) ...[
            const SizedBox(height: 6),
            const Text(
              'Cửa hàng chưa công bố khu vực giao. Liên hệ cửa hàng để được hỗ trợ.',
              style: TextStyle(fontSize: 12.5, color: inkMuted, height: 1.4),
            ),
          ],
          if (announcement.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: sakuraLight,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: sakuraBorder),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.campaign_outlined, size: 17, color: brand),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      announcement,
                      style: const TextStyle(
                          fontSize: 12.5, color: inkDark, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (privacyNote.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              privacyNote,
              style: const TextStyle(fontSize: 12, color: inkMuted, height: 1.4),
            ),
          ],
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: onOpenPolicies,
            style: OutlinedButton.styleFrom(
              foregroundColor: brand,
              side: const BorderSide(color: sakuraBorder),
              minimumSize: const Size(double.infinity, 42),
            ),
            icon: const Icon(Icons.policy_outlined, size: 18),
            label: const Text('Xem chính sách cửa hàng & giao hàng'),
          ),
        ],
      ),
    );
  }
}

void showHomeNotificationsSheet(BuildContext context, Shop shop) {
  unawaited(shop.refreshSupportNotifications());
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (context) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.82,
        ),
        child: ListenableBuilder(
          listenable: shop,
          builder: (context, _) {
            final catalog = shop.catalog;
            final cms = catalog?.cms ?? const <String, dynamic>{};
            final announcement = str(cms['announcement']).trim();
            final activeOrders = shop.recentOrders
                .where((order) => !orderIsClosed(order))
                .toList();
            final reviewOrders = shop.reviewableCompletedOrders;
            final restocked = shop.backInStockFavorites;
            final tickets = shop.notificationTickets;
            final returns = shop.notificationReturns;
            final promos = catalog?.promotions ?? const <Json>[];
            final ledger = rows(shop.memberLoyalty?['ledger']).take(3).toList();
            final broadcasts = catalog?.broadcastNotifications ?? const <Json>[];
            final unread = shop.unreadNotificationCount;
            final isEmpty = broadcasts.isEmpty &&
                activeOrders.isEmpty &&
                reviewOrders.isEmpty &&
                restocked.isEmpty &&
                tickets.isEmpty &&
                returns.isEmpty &&
                announcement.isEmpty &&
                promos.isEmpty &&
                ledger.isEmpty &&
                (catalog?.acceptingOrders ?? true);

            Widget dot(bool isUnread) => isUnread
                ? Container(
                    width: 7,
                    height: 7,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: const BoxDecoration(
                      color: brand,
                      shape: BoxShape.circle,
                    ),
                  )
                : const SizedBox.shrink();

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 12, 10),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Thông báo cửa hàng',
                          style: TextStyle(
                            fontSize: 17.5,
                            color: Color(0xff231c1e),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (unread > 0)
                        TextButton(
                          onPressed: shop.markAllNotificationsRead,
                          style: TextButton.styleFrom(
                            foregroundColor: brand,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            'Đọc tất cả',
                            style: TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                      IconButton(
                        tooltip: 'Đóng',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0xffece7e9)),
                Flexible(
                  child: isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.notifications_none_rounded,
                                  size: 32, color: Color(0xff756b6e)),
                              SizedBox(height: 10),
                              Text(
                                'Chưa có thông báo mới',
                                style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xff231c1e)),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Đơn hàng đang xử lý, điểm thành viên và ưu đãi mới sẽ hiển thị tại đây.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontSize: 13, color: Color(0xff756b6e)),
                              ),
                            ],
                          ),
                        )
                      : SingleChildScrollView(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (catalog != null && !catalog.acceptingOrders) ...[
                                Builder(builder: (_) {
                                  final nid = 'pause:${catalog.pauseReason}';
                                  final isUnread =
                                      !shop.readNotificationIds.contains(nid);
                                  return ListTile(
                                    onTap: () => shop.markNotificationRead(nid),
                                    leading: const Icon(
                                        Icons.pause_circle_outline,
                                        color: brand),
                                    title: Row(children: [
                                      dot(isUnread),
                                      const Expanded(
                                        child: Text('Tạm ngưng nhận đơn',
                                            style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600)),
                                      ),
                                    ]),
                                    subtitle: Text(
                                      catalog.pauseReason.isEmpty
                                          ? 'Cửa hàng đang tạm ngưng nhận đơn mới.'
                                          : catalog.pauseReason,
                                      style: const TextStyle(fontSize: 12.5),
                                    ),
                                  );
                                }),
                                const Divider(
                                    height: 1,
                                    indent: 56,
                                    color: Color(0xffece7e9)),
                              ],
                              if (announcement.isNotEmpty) ...[
                                Builder(builder: (_) {
                                  final nid =
                                      'announcement:${announcement.hashCode}';
                                  final isUnread =
                                      !shop.readNotificationIds.contains(nid);
                                  return ListTile(
                                    onTap: () => shop.markNotificationRead(nid),
                                    leading: const Icon(Icons.campaign_outlined,
                                        color: Color(0xff231c1e)),
                                    title: Row(children: [
                                      dot(isUnread),
                                      const Expanded(
                                        child: Text('Tin từ Konni Mart',
                                            style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600)),
                                      ),
                                    ]),
                                    subtitle: Text(announcement,
                                        style: const TextStyle(
                                            fontSize: 12.5, height: 1.4)),
                                  );
                                }),
                                const Divider(
                                    height: 1,
                                    indent: 56,
                                    color: Color(0xffece7e9)),
                              ],
                              for (final b in broadcasts) ...[
                                Builder(builder: (_) {
                                  final bid = str(b['id']);
                                  final nid = 'broadcast:$bid';
                                  final isUnread =
                                      !shop.readNotificationIds.contains(nid);
                                  final cat = str(b['category']);
                                  final icon = switch (cat) {
                                    'restock' => Icons.inventory_2_outlined,
                                    'holiday' => Icons.event_available_outlined,
                                    'order' => Icons.local_shipping_outlined,
                                    _ => Icons.local_offer_outlined,
                                  };
                                  return ListTile(
                                    onTap: () {
                                      shop.markNotificationRead(nid);
                                      final target = str(b['actionTarget']);
                                      if (target.startsWith('product:')) {
                                        final p = shop.product(target.substring(8));
                                        if (p != null) {
                                          Navigator.pop(context);
                                          pushProduct(context, shop, p);
                                        }
                                      }
                                    },
                                    leading: Icon(icon, color: brand),
                                    title: Row(children: [
                                      dot(isUnread),
                                      Expanded(
                                        child: Text(
                                          str(b['title']),
                                          style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                    ]),
                                    subtitle: str(b['body']).isEmpty
                                        ? null
                                        : Text(
                                            str(b['body']),
                                            style: const TextStyle(
                                                fontSize: 12.5, height: 1.4),
                                          ),
                                  );
                                }),
                                const Divider(
                                    height: 1,
                                    indent: 56,
                                    color: Color(0xffece7e9)),
                              ],
                              for (final order in activeOrders) ...[
                                Builder(builder: (_) {
                                  final st = str(
                                      object(order['statuses'])['order'] ??
                                          order['status']);
                                  final ful = str(
                                      object(order['statuses'])['fulfillment']);
                                  final nid = 'order:${orderId(order)}:$st:$ful';
                                  final isUnread =
                                      !shop.readNotificationIds.contains(nid);
                                  final needsConfirm =
                                      st == 'awaiting_customer_confirmation';
                                  return ListTile(
                                    leading: Icon(
                                      needsConfirm
                                          ? Icons.warning_amber_rounded
                                          : Icons.local_shipping_outlined,
                                      color: needsConfirm
                                          ? brand
                                          : const Color(0xff231c1e),
                                    ),
                                    title: Row(children: [
                                      dot(isUnread),
                                      Expanded(
                                        child: Text(
                                          orderStatus(order),
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: needsConfirm
                                                ? brand
                                                : const Color(0xff231c1e),
                                          ),
                                        ),
                                      ),
                                    ]),
                                    subtitle: Text(
                                      'Đơn ${orderId(order)}${needsConfirm ? ' · Cần bạn xác nhận' : ''}',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    trailing: const Icon(
                                        Icons.chevron_right_rounded,
                                        size: 19),
                                    onTap: () {
                                      shop.markNotificationRead(nid);
                                      Navigator.pop(context);
                                      Navigator.push<void>(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => OrderDetailPage(
                                            shop: shop,
                                            id: orderId(order),
                                            initial: order,
                                          ),
                                        ),
                                      );
                                    },
                                  );
                                }),
                                const Divider(
                                    height: 1,
                                    indent: 56,
                                    color: Color(0xffece7e9)),
                              ],
                              for (final ticket in tickets) ...[
                                Builder(builder: (_) {
                                  final tid = str(ticket['id']);
                                  final oid = str(ticket['orderId']);
                                  final nid =
                                      'ticket:$tid:${str(ticket['status'])}:${str(ticket['updatedAt'])}';
                                  final isUnread =
                                      !shop.readNotificationIds.contains(nid);
                                  final reply = str(ticket['latestStaffReply']);
                                  return ListTile(
                                    leading: const Icon(
                                        Icons.support_agent_outlined,
                                        color: brand),
                                    title: Row(children: [
                                      dot(isUnread),
                                      Expanded(
                                        child: Text(
                                          reply.isNotEmpty
                                              ? 'CSKH vừa phản hồi ($oid)'
                                              : str(ticket['subject']).isNotEmpty
                                                  ? str(ticket['subject'])
                                                  : 'Hỗ trợ đơn $oid',
                                          style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ]),
                                    subtitle: Text(
                                      reply.isNotEmpty
                                          ? reply
                                          : 'Trạng thái: ${statusLabel(ticket['status'])}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    trailing: const Icon(
                                        Icons.chevron_right_rounded,
                                        size: 19),
                                    onTap: () {
                                      shop.markNotificationRead(nid);
                                      Navigator.pop(context);
                                      if (oid.isNotEmpty) {
                                        Navigator.push<void>(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => OrderDetailPage(
                                              shop: shop,
                                              id: oid,
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                  );
                                }),
                                const Divider(
                                    height: 1,
                                    indent: 56,
                                    color: Color(0xffece7e9)),
                              ],
                              for (final ret in returns) ...[
                                Builder(builder: (_) {
                                  final rid = str(ret['id']);
                                  final oid = str(ret['orderId']);
                                  final st = str(ret['status']);
                                  final nid =
                                      'return:$rid:$st:${str(ret['updatedAt'])}';
                                  final isUnread =
                                      !shop.readNotificationIds.contains(nid);
                                  final label = switch (st) {
                                    'approved' => 'Đã duyệt đổi trả / hoàn tiền',
                                    'completed' || 'refunded' => 'Đã hoàn tiền',
                                    _ => statusLabel(st),
                                  };
                                  return ListTile(
                                    leading: const Icon(
                                        Icons.assignment_return_outlined,
                                        color: brand),
                                    title: Row(children: [
                                      dot(isUnread),
                                      Expanded(
                                        child: Text(
                                          'Đổi trả đơn $oid',
                                          style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ]),
                                    subtitle: Text(label,
                                        style: const TextStyle(fontSize: 12)),
                                    trailing: const Icon(
                                        Icons.chevron_right_rounded,
                                        size: 19),
                                    onTap: () {
                                      shop.markNotificationRead(nid);
                                      Navigator.pop(context);
                                      if (oid.isNotEmpty) {
                                        Navigator.push<void>(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => OrderDetailPage(
                                              shop: shop,
                                              id: oid,
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                  );
                                }),
                                const Divider(
                                    height: 1,
                                    indent: 56,
                                    color: Color(0xffece7e9)),
                              ],
                              for (final item in restocked) ...[
                                Builder(builder: (_) {
                                  final nid = 'restock:${item.id}';
                                  final isUnread =
                                      !shop.readNotificationIds.contains(nid);
                                  return ListTile(
                                    leading: const Icon(
                                        Icons.inventory_2_outlined,
                                        color: Color(0xff1f8a5b)),
                                    title: Row(children: [
                                      dot(isUnread),
                                      Expanded(
                                        child: Text(
                                          '${item.name} đã có hàng lại',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ]),
                                    subtitle: Text(
                                      'Món bạn yêu thích vừa về kho · ${vnd(item.price)}',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    trailing: const Icon(
                                        Icons.chevron_right_rounded,
                                        size: 19),
                                    onTap: () {
                                      shop.dismissBackInStock(item.id);
                                      Navigator.pop(context);
                                      pushProduct(context, shop, item);
                                    },
                                  );
                                }),
                                const Divider(
                                    height: 1,
                                    indent: 56,
                                    color: Color(0xffece7e9)),
                              ],
                              for (final order in reviewOrders) ...[
                                Builder(builder: (_) {
                                  final oid = orderId(order);
                                  final nid = 'review:$oid';
                                  final isUnread =
                                      !shop.readNotificationIds.contains(nid);
                                  return ListTile(
                                    leading: const Icon(
                                        Icons.star_outline_rounded,
                                        color: Color(0xffd98a00)),
                                    title: Row(children: [
                                      dot(isUnread),
                                      Expanded(
                                        child: Text(
                                          'Đánh giá đơn $oid',
                                          style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ]),
                                    subtitle: const Text(
                                      'Đơn đã hoàn tất · Chia sẻ cảm nhận về sản phẩm',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                    trailing: const Icon(
                                        Icons.chevron_right_rounded,
                                        size: 19),
                                    onTap: () {
                                      shop.markNotificationRead(nid);
                                      Navigator.pop(context);
                                      Navigator.push<void>(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => OrderDetailPage(
                                            shop: shop,
                                            id: oid,
                                            initial: order,
                                          ),
                                        ),
                                      );
                                    },
                                  );
                                }),
                                const Divider(
                                    height: 1,
                                    indent: 56,
                                    color: Color(0xffece7e9)),
                              ],
                              for (final entry in ledger) ...[
                                Builder(builder: (_) {
                                  final nid = 'loyalty:${str(entry['id'])}';
                                  final isUnread =
                                      !shop.readNotificationIds.contains(nid);
                                  final delta = entry['pointsDelta'] is int
                                      ? entry['pointsDelta'] as int
                                      : (entry['points_delta'] is int
                                          ? entry['points_delta'] as int
                                          : 0);
                                  return ListTile(
                                    leading: const Icon(
                                        Icons.workspace_premium_outlined,
                                        color: brand),
                                    title: Row(children: [
                                      dot(isUnread),
                                      Expanded(
                                        child: Text(
                                          '${delta >= 0 ? '+' : ''}$delta điểm thành viên',
                                          style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ]),
                                    subtitle: Text(
                                      str(entry['reason']).isEmpty
                                          ? 'Biến động điểm Konni Member'
                                          : str(entry['reason']),
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    trailing: const Icon(
                                        Icons.chevron_right_rounded,
                                        size: 19),
                                    onTap: () {
                                      shop.markNotificationRead(nid);
                                      Navigator.pop(context);
                                      Navigator.push<void>(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              LoyaltyPage(shop: shop),
                                        ),
                                      );
                                    },
                                  );
                                }),
                                const Divider(
                                    height: 1,
                                    indent: 56,
                                    color: Color(0xffece7e9)),
                              ],
                              for (final promo in promos) ...[
                                Builder(builder: (_) {
                                  final code = str(promo['code']);
                                  final nid = 'promo:$code';
                                  final isUnread =
                                      !shop.readNotificationIds.contains(nid);
                                  final saved = shop.coupon == code;
                                  return ListTile(
                                    leading: const Icon(
                                        Icons.confirmation_number_outlined,
                                        color: Color(0xff231c1e)),
                                    title: Row(children: [
                                      dot(isUnread),
                                      Expanded(
                                        child: Text(
                                          str(promo['title']).isNotEmpty
                                              ? str(promo['title'])
                                              : str(promo['name']),
                                          style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ]),
                                    subtitle: Text('Mã $code',
                                        style: const TextStyle(fontSize: 12)),
                                    trailing: TextButton(
                                      onPressed: shop.checkoutLocked || saved
                                          ? null
                                          : () {
                                              shop.markNotificationRead(nid);
                                              shop.setCoupon(code);
                                              showAppToast(
                                                context,
                                                message:
                                                    'Đã lưu mã $code vào giỏ hàng',
                                              );
                                            },
                                      style: TextButton.styleFrom(
                                        foregroundColor: brand,
                                      ),
                                      child: Text(saved ? 'Đã lưu' : 'Lưu mã'),
                                    ),
                                  );
                                }),
                                const Divider(
                                    height: 1,
                                    indent: 56,
                                    color: Color(0xffece7e9)),
                              ],
                            ],
                          ),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
