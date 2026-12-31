// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'about_shop_page.dart';
import 'api.dart';
import 'catalog.dart';
import 'motion_ui.dart';
import 'purchase_ui.dart';
import 'quick_add_sheet.dart';
import 'shop.dart';
import 'zalo_bridge.dart';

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

    final reduce = MediaQuery.disableAnimationsOf(context);
    final width = MediaQuery.sizeOf(context).width;
    final baseHeight = scale > 1.35
        ? 248.0
        : width >= 620
            ? (width.clamp(620.0, 960.0) / 2.9).clamp(236.0, 310.0)
            : 186.0;

    double currentPageValue() {
      if (_controller.hasClients && _controller.position.haveDimensions) {
        return _controller.page ?? activeIndex.toDouble();
      }
      return activeIndex.toDouble();
    }

    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(KonniRadius.banner),
        child: SizedBox(
          height: baseHeight,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final slideWidth =
                  constraints.maxWidth.isFinite && constraints.maxWidth > 0
                      ? constraints.maxWidth
                      : width;
              // Background image overscales 1.08x (0.04 slack per side), so clamping
              // horizontal parallax to 0.036x preserves sharpness and avoids edge gaps.
              final maxBgParallax = slideWidth * 0.036;
              const maxFgParallax = 16.0;
              final compactDots = slides.length > 5;
              final dotHeight = compactDots ? 5.0 : 5.5;
              final dotInactiveW = compactDots ? 5.0 : 5.5;
              final dotActiveW = compactDots ? 16.0 : 19.0;
              final dotMarginH = compactDots ? 2.0 : 2.5;

              return Stack(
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
                      final attachHeroKey = index == 0 &&
                          (banners.isEmpty || widget.heroTitle.isNotEmpty);

                      final bgImage = image.isNotEmpty
                          ? ProductImage(src: image, fit: BoxFit.cover)
                          : null;

                      final copyContent = !hideText
                          ? Padding(
                              padding: EdgeInsets.fromLTRB(
                                18,
                                16,
                                slides.length > 1 ? 88 : 24,
                                16,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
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
                                      fontSize: 19.5,
                                      height: 1.18,
                                      letterSpacing: -0.35,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (subtitle.isNotEmpty) ...[
                                    const SizedBox(height: 5),
                                    Text(
                                      subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color:
                                            Colors.white.withValues(alpha: 0.86),
                                        fontSize: 12.5,
                                        height: 1.3,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 12),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 13, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(999),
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
                                              color: KonniColors.ink,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        const Icon(
                                          Icons.arrow_forward_rounded,
                                          size: 13.5,
                                          color: KonniColors.brand,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : null;

                      return ClipRect(
                        child: Material(
                          color: KonniColors.brandHero,
                          child: InkWell(
                            onTap: () => banners.isNotEmpty
                                ? widget.onOpenBanner(banner)
                                : widget.onBrowseAll?.call(),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                if (bgImage != null)
                                  AnimatedBuilder(
                                    animation: _controller,
                                    child: bgImage,
                                    builder: (_, child) {
                                      if (reduce || slides.length <= 1) {
                                        return child!;
                                      }
                                      final delta = (index - currentPageValue())
                                          .clamp(-1.0, 1.0);
                                      return Transform.translate(
                                        offset: Offset(
                                          -delta * maxBgParallax,
                                          0,
                                        ),
                                        child: Transform.scale(
                                          scale: 1.08,
                                          child: child,
                                        ),
                                      );
                                    },
                                  )
                                else ...[
                                  const DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          KonniColors.brandHeroDark,
                                          KonniColors.brandHero,
                                          KonniColors.brand,
                                        ],
                                      ),
                                    ),
                                  ),
                                  AnimatedBuilder(
                                    animation: _controller,
                                    builder: (_, __) {
                                      final delta =
                                          (reduce || slides.length <= 1)
                                              ? 0.0
                                              : (index - currentPageValue())
                                                  .clamp(-1.0, 1.0);
                                      return Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          Positioned(
                                            right: -28 + delta * 24.0,
                                            top: -22,
                                            child: IgnorePointer(
                                              child: Container(
                                                width: 156,
                                                height: 156,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: Colors.white
                                                      .withValues(alpha: 0.08),
                                                ),
                                              ),
                                            ),
                                          ),
                                          Positioned(
                                            right: 18 + delta * 14.0,
                                            bottom: -36,
                                            child: IgnorePointer(
                                              child: Container(
                                                width: 118,
                                                height: 118,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: Colors.white
                                                      .withValues(alpha: 0.06),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                ],
                                if (copyContent != null) ...[
                                  if (image.isNotEmpty)
                                    const DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.centerLeft,
                                          end: Alignment.centerRight,
                                          stops: [0.0, 0.58, 1.0],
                                          colors: [
                                            Color(0xe08b0d22),
                                            Color(0x8c111827),
                                            Color(0x12000000),
                                          ],
                                        ),
                                      ),
                                    ),
                                  AnimatedBuilder(
                                    animation: _controller,
                                    child: copyContent,
                                    builder: (_, child) {
                                      if (reduce || slides.length <= 1) {
                                        return child!;
                                      }
                                      final delta = (index - currentPageValue())
                                          .clamp(-1.0, 1.0);
                                      return Transform.translate(
                                        offset: Offset(
                                          delta * maxFgParallax,
                                          0,
                                        ),
                                        child: child,
                                      );
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  if (slides.length > 1)
                    Positioned(
                      right: 12,
                      bottom: 10,
                      child: Container(
                        key: const Key('home-banner-dots'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: AnimatedBuilder(
                          animation: _controller,
                          builder: (_, __) {
                            final current = reduce
                                ? activeIndex.toDouble()
                                : currentPageValue();
                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (var i = 0; i < slides.length; i++)
                                  Builder(
                                    builder: (_) {
                                      final proximity = reduce
                                          ? (i == activeIndex ? 1.0 : 0.0)
                                          : (1.0 - (current - i).abs())
                                              .clamp(0.0, 1.0);
                                      final dotW = dotInactiveW +
                                          (dotActiveW - dotInactiveW) *
                                              proximity;
                                      final dotColor = Color.lerp(
                                        Colors.white.withValues(alpha: 0.46),
                                        Colors.white,
                                        proximity,
                                      )!;
                                      return Semantics(
                                        button: true,
                                        selected: i == activeIndex,
                                        label:
                                            'Banner ${i + 1} / ${slides.length}',
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () {
                                            if (reduce) {
                                              _controller.jumpToPage(i);
                                            } else {
                                              _controller.animateToPage(
                                                i,
                                                duration: KonniMotion.normal,
                                                curve: KonniMotion.curve,
                                              );
                                            }
                                          },
                                          child: Padding(
                                            padding: EdgeInsets.symmetric(
                                              horizontal: dotMarginH,
                                              vertical: 3,
                                            ),
                                            child: Container(
                                              width: dotW,
                                              height: dotHeight,
                                              decoration: BoxDecoration(
                                                color: dotColor,
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                              ],
                            );
                          },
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
      return (Icons.child_care_rounded, const Color(0xfffef3f2), brand);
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
    final maxCap = configuredMax > 0 ? configuredMax.clamp(1, 16) : 10;

    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 6, 0, 10),
      child: LayoutBuilder(builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 640;
        final isLargeText = scale > 1.35;
        final useFiveCols = !isLargeText &&
            !isWide &&
            constraints.maxWidth >= 370 &&
            (categories.length == 5 || categories.length >= 9);
        final columns = isLargeText
            ? 2
            : isWide
                ? (categories.length <= 6 ? categories.length : 6)
                : useFiveCols
                    ? 5
                    : 4;
        final maxItems = isLargeText
            ? 6
            : isWide
                ? maxCap
                : maxCap.clamp(1, columns * 2);
        final visible = categories.take(maxItems).toList();
        const gap = 8.0;
        final tileWidth =
            (constraints.maxWidth - (columns - 1) * gap) / columns;

        return Wrap(
          spacing: gap,
          runSpacing: 12,
          children: [
            for (final (catIdx, category) in visible.indexed)
              KonniStaggerIn(
                index: catIdx,
                stepMs: 28,
                baseMs: 260,
                maxStaggerIndex: 9,
                offsetY: 10,
                scaleFrom: 0.92,
                child: KonniSpringTap(
                  pressScale: 0.93,
                  child: _CategoryTile(
                    width: tileWidth,
                    name: str(category['name']),
                    image: _imageForCategory(category),
                    style: _styleForCategory(category),
                    compact: scale <= 1.2,
                    onTap: () => onBrowse(categoryId: str(category['id'])),
                  ),
                ),
              ),
          ],
        );
      }),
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
    final boxSize = width < 68 ? 48.0 : 54.0;
    return SizedBox(
      width: width,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: boxSize,
                height: boxSize,
                decoration: BoxDecoration(
                  color: KonniColors.surfaceStage,
                  borderRadius: BorderRadius.circular(18),
                ),
                clipBehavior: Clip.antiAlias,
                child: image.isNotEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(5),
                        child: ProductImage(src: image, fit: BoxFit.contain),
                      )
                    : Icon(style.$1, color: style.$3, size: 24),
              ),
              const SizedBox(height: 6),
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: compact ? 11.5 : 12,
                  height: 1.2,
                  color: KonniColors.ink,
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
    final cardWidth = scale > 1.35
        ? 210.0
        : MediaQuery.sizeOf(context).width >= 620
            ? 182.0
            : 162.0;
    final imageHeight = scale > 1.35 ? 144.0 : 138.0;
    final showSold = products.any((p) => p.soldCount > 0);
    final cardHeight = imageHeight +
        (showSold ? 110.0 : 92.0) * scale.clamp(1.0, 2.0);

    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                title.isNotEmpty ? title : 'Ưu đãi hôm nay',
                style: const TextStyle(
                  fontSize: 18,
                  color: KonniColors.ink,
                  letterSpacing: -0.3,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const RepaintBoundary(child: _FlashCountdown()),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: onSeeAll,
                    borderRadius: BorderRadius.circular(999),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: KonniColors.inkMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: cardHeight,
            child: LayoutBuilder(builder: (context, constraints) {
              const gap = 12.0;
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
                          imageHeight: imageHeight,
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
                    imageHeight: imageHeight,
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

  Duration _computeRemaining() {
    final now = DateTime.now();
    final slot1End = DateTime(now.year, now.month, now.day, 13, 0, 0);
    final slot2End = DateTime(now.year, now.month, now.day, 22, 0, 0);
    final endOfDay = DateTime(now.year, now.month, now.day, 23, 59, 59);

    if (now.isBefore(slot1End)) return slot1End.difference(now);
    if (now.isBefore(slot2End)) return slot2End.difference(now);
    final diff = endOfDay.difference(now);
    return diff.isNegative ? Duration.zero : diff;
  }

  @override
  void initState() {
    super.initState();
    _remaining = _computeRemaining();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _remaining = _computeRemaining());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Widget _digitBox(String value) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: KonniColors.surfaceMuted,
          borderRadius: BorderRadius.circular(6),
        ),
        child: DuoPriceCounter(
          text: value,
          style: const TextStyle(
            color: KonniColors.ink,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final hours = _remaining.inHours.toString().padLeft(2, '0');
    final mins = (_remaining.inMinutes % 60).toString().padLeft(2, '0');
    final secs = (_remaining.inSeconds % 60).toString().padLeft(2, '0');
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _digitBox(hours),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 2.5),
          child: Text(
            ':',
            style: TextStyle(
              color: KonniColors.inkMuted,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        _digitBox(mins),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 2.5),
          child: Text(
            ':',
            style: TextStyle(
              color: KonniColors.inkMuted,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        _digitBox(secs),
      ],
    );
  }
}

class _FlashSaleCard extends StatelessWidget {
  const _FlashSaleCard({
    required this.shop,
    required this.product,
    required this.imageHeight,
  });
  final Shop shop;
  final Product product;
  final double imageHeight;

  @override
  Widget build(BuildContext context) {
    final pct = product.originalPrice > product.price
        ? ((1 - product.price / product.originalPrice) * 100).floor()
        : 0;

    return KonniSpringTap(
      pressScale: 0.965,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
        SizedBox(
          height: imageHeight,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(KonniRadius.productImage),
                child: Material(
                  color: KonniColors.surfaceStage,
                  child: InkWell(
                    onTap: () => pushProduct(context, shop, product),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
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
                  top: 8,
                  left: 8,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: KonniColors.brand,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3.5),
                      child: Text(
                        '-$pct%',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          height: 1.1,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                right: 6,
                bottom: 6,
                child: KonniCornerQuickAdd(shop: shop, product: product),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        InkWell(
          onTap: () => pushProduct(context, shop, product),
          child: Text(
            product.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.25,
              color: KonniColors.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 3),
        Wrap(
          spacing: 5,
          runSpacing: 1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              vnd(product.price),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KonniText.price(
                fontSize: 14.5,
                color: KonniColors.brand,
              ),
            ),
            if (product.originalPrice > product.price)
              Text(
                vnd(product.originalPrice),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KonniText.price(
                  fontSize: 11,
                  fontWeight: FontWeight.w400,
                  color: KonniColors.inkMuted,
                  decoration: TextDecoration.lineThrough,
                ),
              ),
          ],
        ),
        if (product.soldCount > 0) ...[
          const SizedBox(height: 3),
          Text(
            'Đã bán ${formatCompactSoldCount(product.soldCount)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: KonniColors.inkMuted,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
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
    final showSold = products.any((p) => p.soldCount > 0);
    final cardWidth = MediaQuery.sizeOf(context).width >= 620 ? 186.0 : 164.0;
    final imageHeight = cardWidth / 1.04;
    final textScaleFactor = scale.clamp(1.0, 2.0);
    final cardHeight = imageHeight +
        96.0 * textScaleFactor +
        (showMeta ? 22.0 * textScaleFactor : 0.0) +
        (showSold ? 19.0 * textScaleFactor : 0.0);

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
                color: KonniColors.surfaceStage,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onSelectBrand(entry.key),
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 144),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          clipBehavior: Clip.antiAlias,
                          alignment: Alignment.center,
                          child: logoUrl.isNotEmpty
                              ? ProductImage(src: logoUrl, fit: BoxFit.cover)
                              : Text(
                                  initial,
                                  style: const TextStyle(
                                    color: KonniColors.brand,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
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

/// Interactive "What are you craving?" filter chip bar + animated horizontal
/// product shelf (00:07 of reference video), backed strictly by real catalog data.
class HomeCravingSection extends StatefulWidget {
  const HomeCravingSection({
    super.key,
    required this.shop,
    required this.onBrowse,
  });

  final Shop shop;
  final void Function({String categoryId, bool offers}) onBrowse;

  @override
  State<HomeCravingSection> createState() => _HomeCravingSectionState();
}

class _HomeCravingSectionState extends State<HomeCravingSection> {
  String _selectedId = 'recommended';
  int _slideDirection = 1; // +1 = incoming from right, -1 = incoming from left
  final GlobalKey _chipTrackKey = GlobalKey();
  final Map<String, GlobalKey> _chipKeys = {};
  Rect? _activePillRect;
  String? _measuredKeySignature;

  GlobalKey _keyFor(String id) => _chipKeys.putIfAbsent(id, GlobalKey.new);

  void _scheduleMeasure(String activeId, String signature) {
    if (_measuredKeySignature == signature) return;
    _measuredKeySignature = signature;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final trackBox =
          _chipTrackKey.currentContext?.findRenderObject() as RenderBox?;
      final chipBox =
          _chipKeys[activeId]?.currentContext?.findRenderObject() as RenderBox?;
      if (trackBox == null || chipBox == null || !chipBox.hasSize) return;
      final offset = chipBox.localToGlobal(Offset.zero, ancestor: trackBox);
      final next = Rect.fromLTWH(
        offset.dx,
        offset.dy,
        chipBox.size.width,
        chipBox.size.height,
      );
      if (_activePillRect != next) {
        setState(() => _activePillRect = next);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final catalog = widget.shop.catalog;
    if (catalog == null) return const SizedBox.shrink();
    final stocked = widget.shop.products
        .where((p) => p.stock > 0 && p.purchasable)
        .toList();
    if (stocked.length < 3) return const SizedBox.shrink();

    final saleItems =
        stocked.where((p) => p.originalPrice > p.price).toList();
    final bestItems = [...stocked]
      ..sort((a, b) => b.ratingCount.compareTo(a.ratingCount));
    final newItems = stocked
        .where((p) => p.tags.any(
            (t) => t.toLowerCase() == 'moi' || t.toLowerCase() == 'new'))
        .toList();
    final comboItems = stocked
        .where((p) =>
            p.name.toLowerCase().contains('combo') ||
            p.categoryId.toLowerCase().contains('combo') ||
            p.tags.any((t) => t.toLowerCase().contains('combo')))
        .toList();
    final under200k = stocked.where((p) => p.price <= 200000).toList();

    final buckets = <({String id, String label, List<Product> items})>[
      (id: 'recommended', label: 'Gợi ý hôm nay', items: stocked),
      if (saleItems.isNotEmpty)
        (id: 'deals', label: 'Ưu đãi tốt', items: saleItems),
      if (bestItems.isNotEmpty)
        (id: 'popular', label: 'Ưa chuộng', items: bestItems),
      if (newItems.isNotEmpty)
        (id: 'fresh', label: 'Mới lên kệ', items: newItems),
      if (comboItems.isNotEmpty)
        (id: 'bundle', label: 'Gói tiết kiệm', items: comboItems),
      if (under200k.isNotEmpty && under200k.length < stocked.length)
        (id: 'value', label: 'Dưới 200K', items: under200k),
    ];
    if (buckets.length <= 1) return const SizedBox.shrink();

    var activeIndex = buckets.indexWhere((b) => b.id == _selectedId);
    if (activeIndex < 0) activeIndex = 0;
    final activeBucket = buckets[activeIndex];
    final activeId = activeBucket.id;
    final filtered = activeBucket.items.take(8).toList();

    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final viewWidth = MediaQuery.sizeOf(context).width;
    final cardWidth = viewWidth >= 620 ? 182.0 : 162.0;
    final showSold = filtered.any((p) => p.soldCount > 0);
    final cardHeight = cardWidth / 1.04 +
        (showSold ? 118.0 : 98.0) * scale.clamp(1.0, 2.0);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final chipHeight = 38 * scale.clamp(1.0, 1.45);
    final bucketIds = buckets.map((b) => b.id).toSet();
    _chipKeys.removeWhere((id, _) => !bucketIds.contains(id));
    final signature =
        '$activeId|${buckets.map((b) => b.id).join(',')}|${scale.toStringAsFixed(2)}|${viewWidth.round()}';
    _scheduleMeasure(activeId, signature);
    final hasSlidingPill = _activePillRect != null;

    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Bạn đang tìm gì?',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: KonniColors.ink,
                  ),
                ),
              ),
              InkWell(
                onTap: () => widget.onBrowse(
                  offers: activeId == 'deals',
                ),
                borderRadius: BorderRadius.circular(8),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Text(
                    'Xem thêm',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: KonniColors.brand,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: chipHeight + 12,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 3, 0, 9),
                child: Stack(
                  key: _chipTrackKey,
                  children: [
                    // Layer 0: muted inactive capsule backgrounds (below sliding pill)
                    IgnorePointer(
                      child: ExcludeSemantics(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var index = 0;
                                index < buckets.length;
                                index++) ...[
                              if (index > 0) const SizedBox(width: 8),
                              Container(
                                height: chipHeight,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 15),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: hasSlidingPill
                                      ? KonniColors.surfaceMuted
                                      : (buckets[index].id == activeId
                                          ? KonniColors.brand
                                          : KonniColors.surfaceMuted),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  buckets[index].label,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: buckets[index].id == activeId
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color: Colors.transparent,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    // Layer 1: continuous sliding crimson pill (never occluded by intermediate chips)
                    if (hasSlidingPill)
                      AnimatedPositioned(
                        duration:
                            reduceMotion ? Duration.zero : KonniMotion.normal,
                        curve: KonniMotion.curve,
                        left: _activePillRect!.left,
                        top: _activePillRect!.top,
                        width: _activePillRect!.width,
                        height: _activePillRect!.height,
                        child: const IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: KonniColors.brand,
                              borderRadius:
                                  BorderRadius.all(Radius.circular(999)),
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0x28c8102e),
                                  blurRadius: 10,
                                  offset: Offset(0, 3),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    // Layer 2: interactive transparent chip labels
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var index = 0; index < buckets.length; index++) ...[
                          if (index > 0) const SizedBox(width: 8),
                          Builder(
                            builder: (_) {
                              final chip = buckets[index];
                              final active = chip.id == activeId;
                              return Semantics(
                                button: true,
                                selected: active,
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    key: ValueKey('craving-chip-${chip.id}'),
                                    borderRadius: BorderRadius.circular(999),
                                    onTap: () {
                                      if (active) return;
                                      HapticFeedback.selectionClick();
                                      setState(() {
                                        _slideDirection =
                                            index >= activeIndex ? 1 : -1;
                                        _selectedId = chip.id;
                                        _measuredKeySignature = null;
                                      });
                                    },
                                    child: Container(
                                      key: _keyFor(chip.id),
                                      height: chipHeight,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 15),
                                      alignment: Alignment.center,
                                      child: AnimatedDefaultTextStyle(
                                        duration: reduceMotion
                                            ? Duration.zero
                                            : KonniMotion.fast,
                                        curve: KonniMotion.curve,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: active
                                              ? FontWeight.w700
                                              : FontWeight.w600,
                                          color: active
                                              ? Colors.white
                                              : KonniColors.inkSecondary,
                                        ),
                                        child: Text(
                                          chip.label,
                                          maxLines: 1,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: cardHeight,
            child: ClipRect(
              child: AnimatedSwitcher(
                duration: reduceMotion ? Duration.zero : KonniMotion.normal,
                switchInCurve: KonniMotion.curve,
                switchOutCurve: Curves.easeInCubic,
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  alignment: Alignment.topLeft,
                  children: [
                    ...previousChildren,
                    if (currentChild != null) currentChild,
                  ],
                ),
                transitionBuilder: (child, anim) {
                  final isIncoming =
                      child.key == ValueKey('craving-list-$activeId');
                  final beginDx = isIncoming
                      ? 0.10 * _slideDirection
                      : -0.08 * _slideDirection;
                  return FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: Offset(beginDx, 0),
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  );
                },
                child: LayoutBuilder(
                  key: ValueKey('craving-list-$activeId'),
                  builder: (context, constraints) {
                    const gap = 12.0;
                    final needed = filtered.length * cardWidth +
                        (filtered.length - 1) * gap;
                    if (needed <= constraints.maxWidth) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < filtered.length; i++) ...[
                            if (i > 0) const SizedBox(width: gap),
                            SizedBox(
                              width: cardWidth,
                              child: ProductTile(
                                shop: widget.shop,
                                product: filtered[i],
                                showMetaRow: false,
                              ),
                            ),
                          ],
                        ],
                      );
                    }
                    return ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(width: gap),
                      itemBuilder: (context, index) => SizedBox(
                        width: cardWidth,
                        child: ProductTile(
                          shop: widget.shop,
                          product: filtered[index],
                          showMetaRow: false,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact "Order again" horizontal strip driven by real order history.
class OrderAgainStrip extends StatelessWidget {
  const OrderAgainStrip({
    super.key,
    required this.shop,
    required this.products,
  });

  final Shop shop;
  final List<Product> products;

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              'Mua lại nhanh',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: KonniColors.ink,
              ),
            ),
          ),
          SizedBox(
            height: 78,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: products.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final product = products[index];
                return KonniSpringTap(
                  pressScale: 0.97,
                  child: Material(
                  color: KonniColors.surfaceStage,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => pushProduct(context, shop, product),
                    child: SizedBox(
                      width: 242,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 10),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: ColoredBox(
                                color: Colors.white,
                                child: SizedBox(
                                  width: 54,
                                  height: 54,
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
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    product.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: KonniColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${vnd(product.price)} · Đã mua',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: KonniColors.inkMuted,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            KonniCornerQuickAdd(shop: shop, product: product),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Prominent blush-tinted Zalo OA follow banner matching Konni Mart brand tokens.
class ZaloOaFollowBanner extends StatefulWidget {
  const ZaloOaFollowBanner({super.key, required this.shop, required this.cms});

  final Shop shop;
  final Json cms;

  @override
  State<ZaloOaFollowBanner> createState() => _ZaloOaFollowBannerState();
}

class _ZaloOaFollowBannerState extends State<ZaloOaFollowBanner> {
  bool _submitting = false;

  Future<void> _onFollowTap() async {
    if (_submitting) return;
    final shop = widget.shop;
    final oaId = str(shop.catalog?.zaloMiniApp['oaId']).trim();
    final supportPhone = shop.catalog?.supportPhone.trim() ?? '';
    final cleanPhone =
        (supportPhone.isNotEmpty ? supportPhone : '0906 50 01 04')
            .replaceAll(RegExp(r'\s+'), '');

    setState(() => _submitting = true);
    try {
      if (oaId.isNotEmpty && isZaloMiniAppRuntime()) {
        final followRes = await followZaloOfficialAccount(oaId);
        if (followRes.ok) {
          if (shop.isMemberSignedIn) {
            final res = await shop.markZaloOaFollowed();
            final pts = integer(res['pointsAwarded']);
            if (mounted) {
              showAppToast(
                context,
                message: pts > 0
                    ? 'Đã quan tâm Zalo OA! +$pts điểm thưởng đã vào tài khoản.'
                    : 'Cảm ơn bạn đã quan tâm Zalo OA Konni Mart!',
                icon: Icons.check_circle_rounded,
              );
            }
          } else if (mounted) {
            showAppToast(
              context,
              message:
                  'Đã quan tâm Zalo OA! Đăng nhập thành viên để nhận điểm thưởng.',
              icon: Icons.info_outline_rounded,
            );
          }
          return;
        }
      }
      await Clipboard.setData(ClipboardData(text: cleanPhone));
      if (oaId.isNotEmpty) {
        openExternalUrl('https://zalo.me/$oaId');
      }
      if (mounted) {
        showAppToast(
          context,
          message: oaId.isNotEmpty
              ? 'Đang mở Zalo OA Konni Mart (đã sao chép Zalo $cleanPhone)'
              : 'Đã sao chép Zalo OA $cleanPhone — tìm Konni Mart trên Zalo',
          icon: Icons.chat_outlined,
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cfg = object(widget.cms['zaloOaBanner']);
    if (cfg['visible'] == false) return const SizedBox.shrink();

    final followed = widget.shop.memberCustomer?['zaloFollowedOa'] == true;
    final hideAfterFollow = cfg['hideAfterFollow'] == true;
    if (followed && hideAfterFollow) return const SizedBox.shrink();

    final headline = str(cfg['headline']).trim().isNotEmpty
        ? str(cfg['headline']).trim()
        : 'Quan tâm OA để nhận các chương trình đặc quyền ưu đãi';
    final oaName = str(cfg['oaName']).trim().isNotEmpty
        ? str(cfg['oaName']).trim()
        : (str(widget.shop.catalog?.zaloMiniApp['oaName']).trim().isNotEmpty
            ? str(widget.shop.catalog?.zaloMiniApp['oaName']).trim()
            : 'Konni Mart Cam Ranh');
    final avatarUrl = productImageUrl(str(cfg['oaAvatarUrl']).trim(), null);
    final ctaLabel = str(cfg['ctaLabel']).trim().isNotEmpty
        ? str(cfg['ctaLabel']).trim()
        : 'Quan tâm';
    final rawReward = cfg['rewardPoints'];
    final rewardPoints = rawReward == null ? 20 : integer(rawReward);

    return Container(
      key: const Key('home-zalo-oa-banner'),
      decoration: BoxDecoration(
        color: const Color(0xfffff5f6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xfff2d0d6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  headline,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: KonniColors.ink,
                    height: 1.35,
                  ),
                ),
                if (!followed && rewardPoints > 0)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xfff2d0d6)),
                    ),
                    child: Text(
                      '+$rewardPoints điểm',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: KonniColors.brand,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xfff2dfe3)),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
            child: LayoutBuilder(builder: (context, constraints) {
              final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final stacked = constraints.maxWidth < 300 || textScale > 1.35;

              final avatar = SizedBox(
                width: 44,
                height: 44,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ClipOval(
                      child: Container(
                        width: 42,
                        height: 42,
                        color: KonniColors.brand,
                        alignment: Alignment.center,
                        child: avatarUrl.isNotEmpty
                            ? ProductImage(src: avatarUrl, fit: BoxFit.cover)
                            : const Text(
                                'KM',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 17,
                        height: 17,
                        decoration: BoxDecoration(
                          color: const Color(0xfff59e0b),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          size: 11,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              );

              final nameWidget = Text(
                oaName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: KonniColors.ink,
                  height: 1.25,
                ),
              );

              final ctaWidget = followed
                  ? Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0xffb8e6cd)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.check_circle_rounded,
                              size: 15, color: Color(0xff16794f)),
                          SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'Đã quan tâm',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xff16794f),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : FilledButton(
                      key: const Key('home-zalo-oa-cta'),
                      onPressed: _submitting ? null : _onFollowTap,
                      style: FilledButton.styleFrom(
                        backgroundColor: KonniColors.brand,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        shape: const StadiumBorder(),
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: Text(
                        _submitting ? 'Đang mở...' : ctaLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );

              if (stacked) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        avatar,
                        const SizedBox(width: 10),
                        Expanded(child: nameWidget),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ctaWidget,
                  ],
                );
              }

              return Row(
                children: [
                  avatar,
                  const SizedBox(width: 10),
                  Expanded(child: nameWidget),
                  const SizedBox(width: 10),
                  ctaWidget,
                ],
              );
            }),
          ),
        ],
      ),
    );
  }
}

/// Compact Home card introducing the store; taps open [AboutShopPage].
class HomeAboutShopCard extends StatelessWidget {
  const HomeAboutShopCard({super.key, required this.shop, required this.cms});

  final Shop shop;
  final Json cms;

  @override
  Widget build(BuildContext context) {
    final info = object(cms['storeInfo']);
    final title = str(info['aboutTitle']).trim().isNotEmpty
        ? str(info['aboutTitle']).trim()
        : 'Về Konni Mart';
    final intro = str(info['introText']).trim().isNotEmpty
        ? str(info['introText']).trim()
        : 'Hệ thống Siêu thị Nhật Bản — Hàng nội địa Nhật chính hãng cho mẹ, bé & gia đình.';
    final hours = str(info['openingHours']).trim().isNotEmpty
        ? str(info['openingHours']).trim()
        : '08:00 – 21:30 hàng ngày';
    final address = str(info['address']).trim().isNotEmpty
        ? str(info['address']).trim()
        : (shop.catalog?.storeAddress.trim() ?? '');
    final cover = productImageUrl(str(info['coverImageUrl']).trim(), null);

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: KonniColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('home-about-shop-card'),
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => AboutShopPage(shop: shop)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 68,
                  height: 68,
                  child: cover.isNotEmpty
                      ? ProductImage(src: cover, fit: BoxFit.cover)
                      : Container(
                          color: const Color(0xfffff5f6),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.storefront_rounded,
                            size: 28,
                            color: KonniColors.brand,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: KonniColors.ink,
                            ),
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded,
                            size: 20, color: KonniColors.inkMuted),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      intro,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: KonniColors.inkMuted,
                        height: 1.38,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      address.isNotEmpty ? '$hours · $address' : hours,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: KonniColors.brand,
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
