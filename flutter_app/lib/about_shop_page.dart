// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'catalog.dart' show ProductImage;
import 'chat_page.dart' show openShopChat;
import 'purchase_ui.dart';
import 'shop.dart';
import 'zalo_bridge.dart';

/// Full brand story & store details page driven by Admin CMS `cms['storeInfo']`.
class AboutShopPage extends StatelessWidget {
  const AboutShopPage({super.key, required this.shop});

  final Shop shop;

  @override
  Widget build(BuildContext context) {
    final catalog = shop.catalog;
    final cms = catalog?.cms ?? const <String, dynamic>{};
    final info = object(cms['storeInfo']);

    String pick(String cmsKey, String fallback) {
      final v = str(info[cmsKey]).trim();
      return v.isNotEmpty ? v : fallback;
    }

    final storeName = pick(
        'storeName',
        (catalog?.branchName.trim().isNotEmpty ?? false)
            ? catalog!.branchName.trim()
            : 'Konni Mart Cam Ranh');
    final title = pick('aboutTitle', 'Về Konni Mart');
    final subtitle = pick('aboutSubtitle', 'Hệ thống Siêu thị Nhật Bản chính hãng');
    final story = pick(
      'aboutStory',
      'Konni Mart chuyên cung cấp hàng nội địa Nhật Bản, đồ dùng Mẹ & Bé, sữa công thức, bỉm tã, ăn dặm, mỹ phẩm và thực phẩm chức năng chọn lọc. Mỗi đơn hàng đều được kiểm tra kỹ và tư vấn tận tình qua Zalo trước khi giao.',
    );
    final openingHours = pick('openingHours', '08:00 – 21:30 hàng ngày');
    final address = pick('address', catalog?.storeAddress.trim() ?? '');
    final phone = pick(
        'phone',
        (catalog?.supportPhone.trim().isNotEmpty ?? false)
            ? catalog!.supportPhone.trim()
            : '0906 50 01 04');
    final coverUrl = productImageUrl(pick('coverImageUrl', ''), null);
    final deliveryNote = pick(
      'deliveryPolicyNote',
      str(cms['deliveryPolicyNote']).trim().isNotEmpty
          ? str(cms['deliveryPolicyNote']).trim()
          : 'Giao nhanh theo khung giờ chi nhánh. Phí giao và tổng tiền xác nhận rõ trước khi đặt đơn.',
    );

    final rawHighlights = rows(info['highlights']);
    final highlights = rawHighlights.isNotEmpty
        ? rawHighlights
        : <Json>[
            {
              'title': '100% Nội địa Nhật',
              'description': 'Nguồn gốc rõ ràng, hóa đơn minh bạch',
            },
            {
              'title': 'Tư vấn tận tâm',
              'description': 'Đồng hành chọn sữa, bỉm & đồ dùng cho mẹ và bé',
            },
            {
              'title': 'Giao nhanh Cam Ranh',
              'description': 'Đóng gói kỹ, hỗ trợ gửi hàng toàn quốc',
            },
          ];

    final gallery = (info['galleryImages'] is List)
        ? (info['galleryImages'] as List)
            .map((e) => productImageUrl(e, null))
            .where((u) => u.isNotEmpty)
            .toList()
        : const <String>[];

    final supportLinks = rows(info['supportLinks'])
        .where((l) => str(l['label']).trim().isNotEmpty && str(l['url']).trim().isNotEmpty)
        .toList();

    final cleanPhone = phone.replaceAll(RegExp(r'\s+'), '');

    return Scaffold(
      backgroundColor: KonniColors.canvas,
      appBar: AppBar(
        title: Text(title),
        centerTitle: false,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Cover Card
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      decoration: BoxDecoration(
                        color: KonniColors.surfaceMuted,
                        border: Border.all(color: KonniColors.border),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (coverUrl.isNotEmpty)
                            AspectRatio(
                              aspectRatio: 16 / 9,
                              child: ProductImage(src: coverUrl, fit: BoxFit.cover),
                            ),
                          Container(
                            color: Colors.white,
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      storeName,
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.3,
                                        color: KonniColors.ink,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: const Color(0xfffff5f6),
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(
                                            color: const Color(0xfff2d0d6)),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.verified_rounded,
                                              size: 13, color: Color(0xffd97706)),
                                          SizedBox(width: 4),
                                          Text(
                                            'Chính hãng',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: KonniColors.brand,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  subtitle,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    color: KonniColors.inkMuted,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Story Card
                  _AboutCard(
                    title: 'Câu chuyện cửa hàng',
                    icon: Icons.storefront_outlined,
                    child: Text(
                      story,
                      style: const TextStyle(
                        fontSize: 14.5,
                        height: 1.6,
                        color: KonniColors.ink,
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Highlights
                  _AboutCard(
                    title: 'Cam kết của Konni Mart',
                    icon: Icons.workspace_premium_outlined,
                    child: Column(
                      children: [
                        for (final (i, hl) in highlights.indexed) ...[
                          if (i > 0)
                            const Divider(
                                height: 18, thickness: 1, color: KonniColors.border),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: const Color(0xfffff5f6),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.check_rounded,
                                  size: 18,
                                  color: KonniColors.brand,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      str(hl['title']),
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: KonniColors.ink,
                                      ),
                                    ),
                                    if (str(hl['description']).trim().isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        str(hl['description']),
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: KonniColors.inkMuted,
                                          height: 1.4,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),

                  if (gallery.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _AboutCard(
                      title: 'Hình ảnh cửa hàng',
                      icon: Icons.photo_library_outlined,
                      child: SizedBox(
                        height: 140,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: gallery.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 10),
                          itemBuilder: (_, idx) => ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox(
                              width: 200,
                              child: ProductImage(
                                  src: gallery[idx], fit: BoxFit.cover),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 12),

                  // Contact & Hours Card
                  _AboutCard(
                    title: 'Thông tin liên hệ & Giờ mở cửa',
                    icon: Icons.location_on_outlined,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _InfoLine(
                          icon: Icons.schedule_rounded,
                          label: 'Giờ mở cửa',
                          value: openingHours,
                        ),
                        if (address.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          _InfoLine(
                            icon: Icons.place_outlined,
                            label: 'Địa chỉ',
                            value: address,
                          ),
                        ],
                        const SizedBox(height: 10),
                        _InfoLine(
                          icon: Icons.phone_outlined,
                          label: 'Hotline / Zalo',
                          value: phone,
                        ),
                        if (deliveryNote.isNotEmpty) ...[
                          const Divider(
                              height: 22, thickness: 1, color: KonniColors.border),
                          Text(
                            deliveryNote,
                            style: const TextStyle(
                              fontSize: 13,
                              color: KonniColors.inkMuted,
                              height: 1.45,
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed: () => openShopChat(context, shop),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 44),
                                backgroundColor: KonniColors.brand,
                              ),
                              icon: const Icon(Icons.chat_bubble_outline_rounded,
                                  size: 18),
                              label: const Text('Chat với shop'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () async {
                                await Clipboard.setData(
                                    ClipboardData(text: cleanPhone));
                                if (context.mounted) {
                                  showAppToast(
                                    context,
                                    message: 'Đã sao chép số hotline $phone',
                                    icon: Icons.phone_outlined,
                                  );
                                }
                              },
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 44),
                              ),
                              icon: const Icon(Icons.call_outlined, size: 18),
                              label: const Text('Sao chép SĐT'),
                            ),
                            if (address.isNotEmpty)
                              OutlinedButton.icon(
                                onPressed: () {
                                  final q = Uri.encodeComponent(address);
                                  openExternalUrl(
                                    'https://www.google.com/maps/search/?api=1&query=$q',
                                  );
                                },
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 44),
                                ),
                                icon: const Icon(Icons.directions_outlined,
                                    size: 18),
                                label: const Text('Chỉ đường'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  if (supportLinks.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _AboutCard(
                      title: 'Kênh hỗ trợ khác',
                      icon: Icons.link_rounded,
                      child: Column(
                        children: [
                          for (final link in supportLinks)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              minVerticalPadding: 8,
                              title: Text(
                                str(link['label']),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              trailing:
                                  const Icon(Icons.open_in_new_rounded, size: 18),
                              onTap: () => openExternalUrl(str(link['url'])),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AboutCard extends StatelessWidget {
  const _AboutCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: KonniColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: KonniColors.brand),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: KonniColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: KonniColors.inkMuted),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  color: KonniColors.inkMuted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: KonniColors.ink,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
