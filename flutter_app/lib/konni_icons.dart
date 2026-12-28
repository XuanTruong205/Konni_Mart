// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import 'konni_theme.dart';

/// Semantic 3D icon types backed by locally bundled Microsoft Fluent UI Emoji 3D
/// assets (`assets/icons/*.png`), with automatic Material icon fallback.
enum KonniIconKind {
  loyaltyMedal,
  coin,
  gift,
  ticket,
  megaphone,
  packageBox,
  truck,
  shoppingBags,
  receipt,
  checkBadge,
  supportHeadset,
  locationPin,
  heartRed,
  warningAlert,
  qrBarcode,
}

class _KonniIconSpec {
  const _KonniIconSpec({
    required this.asset,
    required this.fallbackIcon,
    required this.fallbackColor,
    required this.bgTop,
    required this.bgBottom,
    required this.borderColor,
  });

  final String asset;
  final IconData fallbackIcon;
  final Color fallbackColor;
  final Color bgTop;
  final Color bgBottom;
  final Color borderColor;
}

const Map<KonniIconKind, _KonniIconSpec> _specs = {
  KonniIconKind.loyaltyMedal: _KonniIconSpec(
    asset: 'assets/icons/loyalty_medal.png',
    fallbackIcon: Icons.workspace_premium_outlined,
    fallbackColor: Color(0xffd97706),
    bgTop: Color(0xfffffbeb),
    bgBottom: Color(0xfffef3c7),
    borderColor: Color(0xfffde68a),
  ),
  KonniIconKind.coin: _KonniIconSpec(
    asset: 'assets/icons/coin.png',
    fallbackIcon: Icons.monetization_on_outlined,
    fallbackColor: Color(0xffd97706),
    bgTop: Color(0xfffffbeb),
    bgBottom: Color(0xfffef3c7),
    borderColor: Color(0xfffde68a),
  ),
  KonniIconKind.gift: _KonniIconSpec(
    asset: 'assets/icons/gift.png',
    fallbackIcon: Icons.card_giftcard_outlined,
    fallbackColor: KonniColors.brand,
    bgTop: Color(0xfffef5f4),
    bgBottom: Color(0xfffee4e2),
    borderColor: Color(0xfffecaca),
  ),
  KonniIconKind.ticket: _KonniIconSpec(
    asset: 'assets/icons/ticket.png',
    fallbackIcon: Icons.confirmation_number_outlined,
    fallbackColor: KonniColors.brand,
    bgTop: Color(0xfffef5f4),
    bgBottom: Color(0xfffee4e2),
    borderColor: Color(0xfffecaca),
  ),
  KonniIconKind.megaphone: _KonniIconSpec(
    asset: 'assets/icons/megaphone.png',
    fallbackIcon: Icons.campaign_outlined,
    fallbackColor: Color(0xff0284c7),
    bgTop: Color(0xfff0f9ff),
    bgBottom: Color(0xffe0f2fe),
    borderColor: Color(0xffbae6fd),
  ),
  KonniIconKind.packageBox: _KonniIconSpec(
    asset: 'assets/icons/package_box.png',
    fallbackIcon: Icons.inventory_2_outlined,
    fallbackColor: Color(0xff16794f),
    bgTop: Color(0xffecfdf5),
    bgBottom: Color(0xffd1fae5),
    borderColor: Color(0xffa7f3d0),
  ),
  KonniIconKind.truck: _KonniIconSpec(
    asset: 'assets/icons/truck.png',
    fallbackIcon: Icons.local_shipping_outlined,
    fallbackColor: Color(0xff2563eb),
    bgTop: Color(0xffeff6ff),
    bgBottom: Color(0xffdbeafe),
    borderColor: Color(0xffbfdbfe),
  ),
  KonniIconKind.shoppingBags: _KonniIconSpec(
    asset: 'assets/icons/shopping_bags.png',
    fallbackIcon: Icons.shopping_bag_outlined,
    fallbackColor: KonniColors.brand,
    bgTop: Color(0xfffef5f4),
    bgBottom: Color(0xfffee4e2),
    borderColor: Color(0xfffecaca),
  ),
  KonniIconKind.receipt: _KonniIconSpec(
    asset: 'assets/icons/receipt.png',
    fallbackIcon: Icons.receipt_long_outlined,
    fallbackColor: Color(0xffd97706),
    bgTop: Color(0xfffffbeb),
    bgBottom: Color(0xfffef3c7),
    borderColor: Color(0xfffde68a),
  ),
  KonniIconKind.checkBadge: _KonniIconSpec(
    asset: 'assets/icons/check_badge.png',
    fallbackIcon: Icons.check_circle_outline_rounded,
    fallbackColor: Color(0xff16794f),
    bgTop: Color(0xffecfdf5),
    bgBottom: Color(0xffd1fae5),
    borderColor: Color(0xffa7f3d0),
  ),
  KonniIconKind.supportHeadset: _KonniIconSpec(
    asset: 'assets/icons/support_headset.png',
    fallbackIcon: Icons.support_agent_outlined,
    fallbackColor: Color(0xff0284c7),
    bgTop: Color(0xfff0f9ff),
    bgBottom: Color(0xffe0f2fe),
    borderColor: Color(0xffbae6fd),
  ),
  KonniIconKind.locationPin: _KonniIconSpec(
    asset: 'assets/icons/location_pin.png',
    fallbackIcon: Icons.location_on_outlined,
    fallbackColor: KonniColors.brand,
    bgTop: Color(0xfffef5f4),
    bgBottom: Color(0xfffee4e2),
    borderColor: Color(0xfffecaca),
  ),
  KonniIconKind.heartRed: _KonniIconSpec(
    asset: 'assets/icons/heart_red.png',
    fallbackIcon: Icons.favorite_border_rounded,
    fallbackColor: KonniColors.brand,
    bgTop: Color(0xfffff1f2),
    bgBottom: Color(0xffffe4e6),
    borderColor: Color(0xfffecdd3),
  ),
  KonniIconKind.warningAlert: _KonniIconSpec(
    asset: 'assets/icons/warning_alert.png',
    fallbackIcon: Icons.warning_amber_rounded,
    fallbackColor: Color(0xffd97706),
    bgTop: Color(0xfffffbeb),
    bgBottom: Color(0xfffef3c7),
    borderColor: Color(0xfffde68a),
  ),
  KonniIconKind.qrBarcode: _KonniIconSpec(
    asset: '',
    fallbackIcon: Icons.qr_code_2_rounded,
    fallbackColor: KonniColors.brand,
    bgTop: Color(0xfffef5f4),
    bgBottom: Color(0xfffee4e2),
    borderColor: Color(0xfffecaca),
  ),
};

/// Crisp 3D icon badge inside a soft squircle gradient container.
class Konni3dBadge extends StatelessWidget {
  const Konni3dBadge({
    super.key,
    required this.kind,
    this.size = 42,
    this.radius,
  });

  final KonniIconKind kind;
  final double size;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final spec = _specs[kind]!;
    final r = radius ?? (size * 0.28).clamp(8.0, 16.0);
    final iconSize = size * 0.62;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [spec.bgTop, spec.bgBottom],
        ),
        borderRadius: BorderRadius.circular(r),
        border: Border.all(color: spec.borderColor),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0a000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: spec.asset.isEmpty
          ? Icon(
              spec.fallbackIcon,
              size: size * 0.52,
              color: spec.fallbackColor,
            )
          : Image.asset(
              spec.asset,
              width: iconSize,
              height: iconSize,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => Icon(
                spec.fallbackIcon,
                size: size * 0.5,
                color: spec.fallbackColor,
              ),
            ),
    );
  }
}

/// Inline frameless 3D icon (ideal inside compact check-in tiles & pills).
class Konni3dGlyph extends StatelessWidget {
  const Konni3dGlyph({
    super.key,
    required this.kind,
    this.size = 18,
  });

  final KonniIconKind kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    final spec = _specs[kind]!;
    if (spec.asset.isEmpty) {
      return Icon(spec.fallbackIcon, size: size, color: spec.fallbackColor);
    }
    return Image.asset(
      spec.asset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, __, ___) => Icon(
        spec.fallbackIcon,
        size: size,
        color: spec.fallbackColor,
      ),
    );
  }
}
