// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'catalog.dart';
import 'motion_ui.dart';
import 'purchase_ui.dart';
import 'quick_add_sheet.dart';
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
        borderRadius: BorderRadius.circular(KonniRadius.banner),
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
                  color: KonniColors.brandHero,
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
                                  KonniColors.brandHeroDark,
                                  KonniColors.brandHero,
                                  KonniColors.brand,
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
                                  Color(0x1f111827),
                                  Color(0xcc111827),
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
                                    fontWeight: FontWeight.w700,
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
                                            color: Color(0xff111827),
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
    final maxCap = configuredMax > 0 ? configuredMax.clamp(1, 16) : 6;

    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 6, 0, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
            if (scale > 1.35)
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  const Text(
                    'Danh mục sản phẩm',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: inkDark,
                    ),
                  ),
                  InkWell(
                    onTap: () => onBrowse(),
                    borderRadius: BorderRadius.circular(8),
                    child: const Padding(
                      padding:
                          EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              'Xem tất cả',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: brand,
                              ),
                            ),
                          ),
                          SizedBox(width: 2),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: brand,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Danh mục sản phẩm',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: inkDark,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => onBrowse(),
                    borderRadius: BorderRadius.circular(8),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Xem tất cả',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: brand,
                            ),
                          ),
                          SizedBox(width: 2),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: brand,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 12),
            LayoutBuilder(builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 640;
              final isLargeText = scale > 1.35;
              final columns = isLargeText
                  ? 2
                  : isWide
                      ? (categories.length <= 6 ? categories.length : 6)
                      : 3;
              final maxItems = isLargeText
                  ? 6
                  : isWide
                      ? maxCap
                      : maxCap.clamp(1, 6);
              final visible = categories.take(maxItems).toList();
              const gap = 10.0;
              final tileWidth =
                  (constraints.maxWidth - (columns - 1) * gap) / columns;

              return Wrap(
                spacing: gap,
                runSpacing: 12,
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
                ],
              );
            }),
          ],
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
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: KonniColors.surfaceStage,
                  borderRadius: BorderRadius.circular(16),
                ),
                clipBehavior: Clip.antiAlias,
                child: image.isNotEmpty
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: ProductImage(src: image, fit: BoxFit.cover),
                      )
                    : Icon(style.$1, color: KonniColors.inkSecondary, size: 24),
              ),
              const SizedBox(height: 7),
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: compact ? 12 : 12.5,
                  height: 1.25,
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
          colors: [Color(0xfffef3f2), Color(0xfff4f5f7)],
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
          color: const Color(0xff111827),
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
                color: Color(0xff111827),
                fontSize: 10.5,
                fontWeight: FontWeight.w800)),
        _digitBox(mins),
        const Text(':',
            style: TextStyle(
                color: Color(0xff111827),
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
                  color: const Color(0xfff4f5f7),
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
                child: DuoHeartPop(
                  isFavorite: favorite,
                  size: 17,
                  tooltip: favorite ? 'Bỏ yêu thích' : 'Yêu thích',
                  onTap: () {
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
                          const ColoredBox(color: Color(0xffffe4e6)),
                          FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: soldRatio,
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    KonniColors.brand,
                                    KonniColors.brandPressed,
                                  ],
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

/// Compact "Order again" horizontal strip driven by real order history.
class OrderAgainStrip extends StatelessWidget {
  const OrderAgainStrip({
    super.key,
    required this.shop,
    required this.products,
  });

  final Shop shop;
  final List<Product> products;

  Future<void> _quickAdd(BuildContext context, Product product) =>
      handleSmartQuickAdd(context, shop: shop, product: product);

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              'Mua lại nhanh',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
                color: KonniColors.ink,
              ),
            ),
          ),
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: products.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final product = products[index];
                return Material(
                  color: KonniColors.surfaceStage,
                  borderRadius: BorderRadius.circular(KonniRadius.productImage),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => pushProduct(context, shop, product),
                    child: SizedBox(
                      width: 224,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 10),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: SizedBox(
                                width: 52,
                                height: 52,
                                child: ProductImage(
                                  src: product.image,
                                  fit: BoxFit.cover,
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
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: KonniColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    vnd(product.price),
                                    maxLines: 1,
                                    style: KonniText.price(
                                      fontSize: 13,
                                      color: KonniColors.brand,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Semantics(
                              button: true,
                              label: 'Thêm ${product.name}',
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: () => _quickAdd(context, product),
                                child: const SizedBox(
                                  width: 34,
                                  height: 34,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: KonniColors.brand,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.add_rounded,
                                      size: 19,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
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
