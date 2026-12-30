// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'konni_icons.dart';
import 'member_screens.dart' show showPhoneAuthSheet;
import 'motion_ui.dart';
import 'purchase_ui.dart';
import 'shop.dart';

/// Clean Japanese Minimalist tier progress section (Thành viên → Bạc → Vàng → Kim Cương Konni).
class MemberTierProgressSection extends StatelessWidget {
  const MemberTierProgressSection({
    super.key,
    required this.shop,
    this.onTapCard,
  });

  final Shop shop;
  final VoidCallback? onTapCard;

  @override
  Widget build(BuildContext context) {
    final loyalty = shop.memberLoyalty;
    if (!shop.isMemberSignedIn || loyalty == null || loyalty['enabled'] != true) {
      return const SizedBox.shrink();
    }
    final tier = object(loyalty['tier']);
    final nextTier =
        loyalty['nextTier'] is Map ? object(loyalty['nextTier']) : null;
    final tierName =
        str(tier['name']).isNotEmpty ? str(tier['name']) : 'Thành viên';
    final bonusRate =
        (tier['bonusRate'] is num) ? (tier['bonusRate'] as num).toDouble() : 1.0;
    final lifetimeSpent = integer(loyalty['lifetimeSpentVnd']);
    final currentMin = integer(tier['minSpend']);
    final nextMin =
        nextTier != null ? integer(nextTier['minSpend']) : currentMin;
    final remaining =
        nextTier != null ? (nextMin - lifetimeSpent).clamp(0, nextMin) : 0;
    final span = nextMin > currentMin ? (nextMin - currentMin) : 1;
    final progress = nextTier == null
        ? 1.0
        : ((lifetimeSpent - currentMin) / span).clamp(0.05, 1.0);
    final nextName = str(nextTier?['name']);
    final nextRate = (nextTier?['bonusRate'] is num)
        ? (nextTier!['bonusRate'] as num).toDouble()
        : bonusRate;
    final bonusLabel = bonusRate == bonusRate.roundToDouble()
        ? '${bonusRate.toInt()}'
        : bonusRate.toStringAsFixed(1);
    final nextRateLabel = nextRate == nextRate.roundToDouble()
        ? '${nextRate.toInt()}'
        : nextRate.toStringAsFixed(1);
    final hintText = nextTier != null
        ? 'Còn ${vnd(remaining)} để lên hạng $nextName · tích x$nextRateLabel điểm'
        : 'Bạn đang ở hạng cao nhất tại Konni Mart!';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: KonniSpringTap(
        pressScale: 0.985,
        enabled: onTapCard != null,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(KonniRadius.card),
            boxShadow: konniCardShadow,
          ),
          child: Material(
            key: const Key('member-tier-progress-card'),
            color: KonniColors.canvas,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(KonniRadius.card),
              side: const BorderSide(color: KonniColors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTapCard,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: KonniColors.brandSoft,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: KonniColors.brandBorder),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Konni3dGlyph(
                                    kind: KonniIconKind.loyaltyMedal, size: 15),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    tierName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: KonniColors.brand,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            'Tích x$bonusLabel điểm',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: KonniColors.inkMuted,
                            ),
                          ),
                          Text(
                            '· Đã chi ${vnd(lifetimeSpent)}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: KonniColors.ink,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 11),
                      DuoXpProgressBar(
                        value: progress,
                        height: 8,
                        trackColor: KonniColors.surfaceMuted,
                      ),
                      const SizedBox(height: 9),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              hintText,
                              style: const TextStyle(
                                fontSize: 12.5,
                                height: 1.4,
                                color: KonniColors.inkSecondary,
                              ),
                            ),
                          ),
                          if (onTapCard != null) ...[
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: KonniColors.inkSubtle,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 7-Day Daily Check-in streak widget ("Điểm danh nhận xu mỗi ngày").
class DailyCheckinSection extends StatefulWidget {
  const DailyCheckinSection({super.key, required this.shop});
  final Shop shop;

  @override
  State<DailyCheckinSection> createState() => _DailyCheckinSectionState();
}

class _DailyCheckinSectionState extends State<DailyCheckinSection> {
  bool _busy = false;
  int _celebrateSeq = 0;
  String _floatingLabel = '';

  Future<void> _checkin() async {
    if (_busy) return;
    if (!widget.shop.isMemberSignedIn) {
      await showPhoneAuthSheet(context, widget.shop);
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await widget.shop.claimDailyCheckin();
      if (!mounted) return;
      final pts = integer(res['pointsAwarded']);
      final day = integer(res['streakDay']);
      final voucher = str(res['bonusVoucherCode']);
      setState(() {
        _celebrateSeq += 1;
        _floatingLabel = '+$pts điểm';
      });
      showAppToast(
        context,
        message: voucher.isNotEmpty
            ? 'Điểm danh ngày $day/7: +$pts điểm & mã $voucher!'
            : 'Điểm danh ngày $day/7 thành công: +$pts điểm!',
        icon: Icons.stars_rounded,
      );
    } on ApiError catch (err) {
      if (err.code == 'ALREADY_CHECKED_IN') {
        await widget.shop.refreshMember();
      }
      if (!mounted) return;
      showAppToast(
        context,
        message: err.message,
        icon: Icons.info_outline_rounded,
        iconColor: brand,
      );
    } catch (_) {
      if (!mounted) return;
      showAppToast(
        context,
        message: 'Chưa thể điểm danh lúc này. Vui lòng thử lại.',
        icon: Icons.error_outline_rounded,
        iconColor: brand,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.shop.memberGamification;
    final checkin = g != null ? object(g['checkin']) : const <String, dynamic>{};
    final settings = g != null ? object(g['settings']) : const <String, dynamic>{};
    if (settings['checkinEnabled'] == false) return const SizedBox.shrink();

    final signedIn = widget.shop.isMemberSignedIn;
    final checkedToday = signedIn && checkin['checkedInToday'] == true;
    final streakDay = signedIn ? integer(checkin['streakDay']) : 0;
    final rawNextDay = signedIn ? integer(checkin['nextDay']) : 1;
    final nextDay = rawNextDay >= 1 && rawNextDay <= 7 ? rawNextDay : 1;
    final rawRewards = checkin['dailyRewards'];
    final rewards = rawRewards is List && rawRewards.length == 7
        ? rawRewards.map(integer).toList()
        : const [5, 5, 10, 10, 15, 15, 50];
    final todayReward =
        rewards[(nextDay - 1).clamp(0, rewards.length - 1)];

    final largeText = MediaQuery.textScalerOf(context).scale(14) > 19;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: DuoConfettiBurst(
        trigger: _celebrateSeq,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(KonniRadius.card),
            boxShadow: konniCardShadow,
          ),
          child: Material(
            key: const Key('daily-checkin-card'),
            color: KonniColors.canvas,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(KonniRadius.card),
              side: const BorderSide(color: KonniColors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Konni3dGlyph(
                                  kind: KonniIconKind.coin, size: 19),
                              const SizedBox(width: 7),
                              const Flexible(
                                child: Text(
                                  'Điểm danh nhận điểm mỗi ngày',
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.1,
                                    color: KonniColors.ink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (signedIn && streakDay > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: KonniColors.brandSoft,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                'Chuỗi $streakDay/7 ngày',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: KonniColors.brand,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final wrapGrid =
                              largeText || constraints.maxWidth < 305;
                          final cells = [
                            for (var i = 0; i < 7; i++)
                              _dayCell(
                                day: i + 1,
                                points: rewards[i],
                                done: signedIn && (i + 1) <= streakDay,
                                isToday: signedIn &&
                                    !checkedToday &&
                                    (i + 1) == nextDay,
                                isDay7: i == 6,
                              ),
                          ];
                          if (wrapGrid) {
                            return Column(
                              children: [
                                Row(
                                  children: [
                                    for (var i = 0; i < 4; i++) ...[
                                      if (i > 0) const SizedBox(width: 6),
                                      Expanded(child: cells[i]),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    for (var i = 4; i < 7; i++) ...[
                                      if (i > 4) const SizedBox(width: 6),
                                      Expanded(child: cells[i]),
                                    ],
                                    const SizedBox(width: 6),
                                    const Spacer(),
                                  ],
                                ),
                              ],
                            );
                          }
                          return Row(
                            children: [
                              for (var i = 0; i < 7; i++) ...[
                                if (i > 0) const SizedBox(width: 6),
                                Expanded(child: cells[i]),
                              ],
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 13),
                      DuoPressButton(
                        buttonKey: const Key('daily-checkin-btn'),
                        height: 46,
                        borderRadius: KonniRadius.control,
                        depth: checkedToday ? 0 : 3,
                        backgroundColor: checkedToday
                            ? KonniColors.surfaceMuted
                            : KonniColors.brand,
                        foregroundColor:
                            checkedToday ? KonniColors.inkMuted : Colors.white,
                        disabledBackgroundColor: KonniColors.surfaceMuted,
                        disabledForegroundColor: KonniColors.inkMuted,
                        onPressed: _busy || checkedToday ? null : _checkin,
                        child: Text(
                          _busy
                              ? 'Đang điểm danh...'
                              : !signedIn
                                  ? 'Đăng nhập để điểm danh nhận +$todayReward điểm'
                                  : checkedToday
                                      ? 'Đã điểm danh hôm nay ✓ (Quay lại ngày mai)'
                                      : 'Điểm danh ngày $nextDay — Nhận +$todayReward điểm',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Positioned(
                    right: 12,
                    bottom: 52,
                    child: DuoFloatingReward(
                      trigger: _celebrateSeq,
                      label: _floatingLabel,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dayCell({
    required int day,
    required int points,
    required bool done,
    required bool isToday,
    required bool isDay7,
  }) {
    final bg = done
        ? KonniColors.brandSoft
        : isToday
            ? KonniColors.canvas
            : KonniColors.surfaceStage;
    final BoxBorder? border = (done || isToday)
        ? Border.all(
            color: KonniColors.brand,
            width: isToday ? 1.4 : 1.0,
          )
        : null;
    return Semantics(
      label: done
          ? 'Ngày $day, đã nhận $points điểm'
          : isToday
              ? 'Ngày $day, hôm nay nhận $points điểm'
              : 'Ngày $day, $points điểm',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(KonniRadius.chip),
          border: border,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'N$day',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: done || isToday ? KonniColors.brand : KonniColors.inkMuted,
              ),
            ),
            const SizedBox(height: 4),
            done
                ? const Icon(
                    Icons.check_circle_rounded,
                    size: 17,
                    color: KonniColors.brand,
                  )
                : Konni3dGlyph(
                    kind: isDay7 ? KonniIconKind.gift : KonniIconKind.coin,
                    size: 17,
                  ),
            const SizedBox(height: 3),
            Text(
              '+$points',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: done || isDay7 ? KonniColors.brand : KonniColors.ink,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens the Muji Passport-style In-store Member Barcode Card for cashier scanning at 35 Đường 22/8.
Future<void> showMemberBarcodeSheet(BuildContext context, Shop shop) async {
  if (!shop.isMemberSignedIn) {
    await showPhoneAuthSheet(context, shop);
    return;
  }
  final card = object(shop.memberGamification?['memberCard']);
  final customer = shop.memberCustomer ?? const <String, dynamic>{};
  final loyalty = shop.memberLoyalty ?? const <String, dynamic>{};
  final memberCode = str(card['memberCode']).isNotEmpty
      ? str(card['memberCode'])
      : str(customer['memberCode']).isNotEmpty
          ? str(customer['memberCode'])
          : 'KM${str(customer['id']).replaceAll('-', '').toUpperCase().padRight(8, '0').substring(0, 8)}';
  final displayName = str(customer['fullName']).isNotEmpty
      ? str(customer['fullName'])
      : 'Thành viên Konni Mart';
  final tierName = str(object(loyalty['tier'])['name']).isNotEmpty
      ? str(object(loyalty['tier'])['name'])
      : 'Thành viên';
  final points = integer(loyalty['pointsBalance']);

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: KonniColors.canvas,
    shape: const RoundedRectangleBorder(
      borderRadius:
          BorderRadius.vertical(top: Radius.circular(KonniRadius.sheet)),
    ),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Thẻ thành viên Konni Mart',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: KonniColors.ink,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Đóng',
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close, color: KonniColors.ink),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: KonniColors.canvas,
                borderRadius: BorderRadius.circular(KonniRadius.card),
                border: Border.all(color: KonniColors.border),
                boxShadow: konniCardShadow,
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      ClipOval(
                        child: Image.asset(
                          'assets/konni-mart-logo.jpg',
                          width: 36,
                          height: 36,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            width: 36,
                            height: 36,
                            color: KonniColors.brandSoft,
                            child: const Icon(
                              Icons.storefront_rounded,
                              size: 20,
                              color: KonniColors.brand,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              displayName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: KonniColors.ink,
                              ),
                            ),
                            Text(
                              '$tierName · $points điểm',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: KonniColors.brand,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 14),
                    decoration: BoxDecoration(
                      color: KonniColors.canvas,
                      borderRadius: BorderRadius.circular(KonniRadius.control),
                      border: Border.all(color: KonniColors.border),
                    ),
                    child: Column(
                      children: [
                        SizedBox(
                          height: 76,
                          width: double.infinity,
                          child: CustomPaint(
                            painter: _MemberBarcodePainter(memberCode),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SelectableText(
                          memberCode,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 17,
                            letterSpacing: 2.2,
                            fontWeight: FontWeight.w800,
                            color: KonniColors.ink,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Đưa mã vạch này cho thu ngân tại cửa hàng Konni Mart để tích điểm & đổi điểm đồng bộ Online – Offline.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: KonniColors.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: memberCode));
                      showAppToast(
                        ctx,
                        message: 'Đã sao chép mã thẻ $memberCode',
                        icon: Icons.copy_rounded,
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Sao chép mã thẻ'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: KonniColors.ink,
                      side: const BorderSide(color: KonniColors.borderStrong),
                      minimumSize: const Size(0, 44),
                      visualDensity: VisualDensity.standard,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      shape: const StadiumBorder(),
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

class _MemberBarcodePainter extends CustomPainter {
  const _MemberBarcodePainter(this.code);
  final String code;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xff111827);
    // Deterministic crisp visual barcode pattern derived from memberCode
    final bars = <int>[2, 1, 2, 1, 1, 2]; // start guard
    for (final unit in code.codeUnits) {
      bars.add((unit % 3) + 1);
      bars.add(((unit >> 2) % 2) + 1);
      bars.add(((unit >> 4) % 3) + 1);
      bars.add(((unit >> 5) % 2) + 1);
    }
    bars.addAll([2, 1, 1, 2, 1, 2]); // end guard

    final totalUnits = bars.fold<int>(0, (a, b) => a + b);
    final unitWidth = size.width / (totalUnits == 0 ? 1 : totalUnits);
    var x = 0.0;
    for (var i = 0; i < bars.length; i++) {
      final w = bars[i] * unitWidth;
      if (i.isEven) {
        canvas.drawRect(Rect.fromLTWH(x, 0, w, size.height), paint);
      }
      x += w;
    }
  }

  @override
  bool shouldRepaint(covariant _MemberBarcodePainter oldDelegate) =>
      oldDelegate.code != code;
}

/// Full Referral page ("Giới thiệu bạn bè nhận quà") — V2 design.
class ReferralPage extends StatefulWidget {
  const ReferralPage({super.key, required this.shop});
  final Shop shop;

  @override
  State<ReferralPage> createState() => _ReferralPageState();
}

class _ReferralPageState extends State<ReferralPage> {
  final _codeCtrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _applyCode() async {
    final code = _codeCtrl.text.trim().toUpperCase();
    if (code.length < 4) {
      setState(() => _error = 'Nhập mã giới thiệu hợp lệ (tối thiểu 4 ký tự).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await widget.shop.applyReferralCode(code);
      if (!mounted) return;
      final pts = integer(res['pointsAwarded']);
      final from = str(res['referrerName']);
      _codeCtrl.clear();
      showAppToast(
        context,
        message: 'Nhận +$pts điểm quà giới thiệu từ $from!',
        icon: Icons.card_giftcard_rounded,
      );
    } on ApiError catch (err) {
      if (mounted) setState(() => _error = err.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Chưa áp dụng được mã giới thiệu.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _copyCode(String myCode) {
    if (myCode.isEmpty) return;
    Clipboard.setData(ClipboardData(text: myCode));
    showAppToast(
      context,
      message: 'Đã sao chép mã $myCode',
      icon: Icons.copy_rounded,
    );
  }

  void _shareZalo(String myCode, int refereePts) {
    if (myCode.isEmpty) return;
    final shareText =
        'Mời bạn mua hàng nội địa Nhật & Mẹ Bé tại Konni Mart! Nhập mã giới thiệu $myCode khi đăng nhập để cả hai cùng nhận quà ${vnd(refereePts * 1000)} nhé!';
    Clipboard.setData(ClipboardData(text: shareText));
    showAppToast(
      context,
      message: 'Đã sao chép lời mời Zalo kèm mã $myCode!',
      icon: Icons.share_outlined,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KonniColors.surfaceStage,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: KonniColors.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: KonniColors.border),
        ),
        title: const Text(
          'Giới thiệu bạn bè',
          style: TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
            color: KonniColors.ink,
          ),
        ),
      ),
      body: ListenableBuilder(
        listenable: widget.shop,
        builder: (context, _) {
          final signedIn = widget.shop.isMemberSignedIn;
          final ref = object(widget.shop.memberGamification?['referral']);
          final myCode = str(ref['code']).isNotEmpty
              ? str(ref['code'])
              : str(widget.shop.memberCustomer?['referralCode']);
          final referrerPts = integer(ref['referrerPoints']) > 0
              ? integer(ref['referrerPoints'])
              : 30;
          final refereePts = integer(ref['refereePoints']) > 0
              ? integer(ref['refereePoints'])
              : 30;
          final totalReferred = integer(ref['totalReferred']);
          final totalEarned = integer(ref['totalEarnedPoints']);
          final alreadyClaimed = ref['alreadyClaimed'] == true;
          final recent = rows(ref['recentReferrals']);
          final compactBtns = MediaQuery.textScalerOf(context).scale(14) > 19 ||
              MediaQuery.sizeOf(context).width < 340;

          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              // Bright sakura gift hero
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xfffff2f4), Colors.white],
                  ),
                  border: Border(
                    bottom: BorderSide(color: KonniColors.border),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
                child: KonniStaggerIn(
                  index: 0,
                  stepMs: 60,
                  baseMs: 320,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: KonniColors.brandSoft,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                  color: KonniColors.brandBorder),
                            ),
                            child: const Icon(
                              Icons.card_giftcard_rounded,
                              size: 24,
                              color: KonniColors.brand,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Mời bạn cùng mua hàng Nhật chính hãng',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    color: KonniColors.ink,
                                    height: 1.25,
                                    letterSpacing: -0.25,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Bạn nhận +$referrerPts điểm (${vnd(referrerPts * 1000)}) và bạn mới nhận ngay +$refereePts điểm (${vnd(refereePts * 1000)}).',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    height: 1.45,
                                    color: KonniColors.inkSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      // 3-step visual flow (equal columns, zero truncation)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 13),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: KonniColors.border),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _ReferralStepCol(
                                step: '1',
                                label: 'Chia sẻ mã',
                                isFirst: true,
                                isLast: false,
                              ),
                            ),
                            Expanded(
                              child: _ReferralStepCol(
                                step: '2',
                                label: 'Bạn nhập mã',
                                isFirst: false,
                                isLast: false,
                              ),
                            ),
                            Expanded(
                              child: _ReferralStepCol(
                                step: '3',
                                label: 'Cả hai nhận điểm',
                                isFirst: false,
                                isLast: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Ticket-style referral code card
                    if (!signedIn)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: KonniColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Đăng nhập để nhận mã giới thiệu riêng',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: KonniColors.ink,
                              ),
                            ),
                            const SizedBox(height: 5),
                            const Text(
                              'Dùng số điện thoại thành viên để mở khóa mã mời bạn bè và cộng điểm tự động.',
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.45,
                                color: KonniColors.inkMuted,
                              ),
                            ),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: () =>
                                  showPhoneAuthSheet(context, widget.shop),
                              style: FilledButton.styleFrom(
                                backgroundColor: KonniColors.brand,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                minimumSize: const Size(0, 48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text(
                                'Đăng nhập / Tạo mã giới thiệu',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      KonniStaggerIn(
                        key: const ValueKey('referral-code-card'),
                        index: 1,
                        stepMs: 60,
                        baseMs: 320,
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: KonniColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'Mã giới thiệu của bạn',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: KonniColors.inkMuted,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 12),
                                decoration: BoxDecoration(
                                  color: KonniColors.surfaceSubtle,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                      color: KonniColors.borderStrong),
                                ),
                                child: Text(
                                  myCode.isNotEmpty ? myCode : 'Đang cập nhật',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: myCode.isNotEmpty ? 22 : 15,
                                    letterSpacing: myCode.isNotEmpty ? 2.0 : 0,
                                    fontWeight: FontWeight.w700,
                                    color: myCode.isNotEmpty
                                        ? KonniColors.ink
                                        : KonniColors.inkMuted,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              if (compactBtns) ...[
                                FilledButton.icon(
                                  onPressed: myCode.isEmpty
                                      ? null
                                      : () => _shareZalo(myCode, refereePts),
                                  icon: const Icon(Icons.share_outlined,
                                      size: 17),
                                  label: const Text('Chia sẻ Zalo'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: KonniColors.brand,
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    minimumSize: const Size(0, 46),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                OutlinedButton.icon(
                                  onPressed: myCode.isEmpty
                                      ? null
                                      : () => _copyCode(myCode),
                                  icon: const Icon(Icons.copy_rounded, size: 16),
                                  label: const Text('Sao chép mã'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: KonniColors.ink,
                                    side: const BorderSide(
                                        color: KonniColors.borderStrong),
                                    minimumSize: const Size(0, 44),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ] else
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: myCode.isEmpty
                                            ? null
                                            : () => _copyCode(myCode),
                                        icon: const Icon(Icons.copy_rounded,
                                            size: 16),
                                        label: const Text('Sao chép mã'),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: KonniColors.ink,
                                          side: const BorderSide(
                                              color: KonniColors.borderStrong),
                                          minimumSize: const Size(0, 46),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: FilledButton.icon(
                                        onPressed: myCode.isEmpty
                                            ? null
                                            : () => _shareZalo(
                                                myCode, refereePts),
                                        icon: const Icon(Icons.share_outlined,
                                            size: 17),
                                        label: const Text('Chia sẻ Zalo'),
                                        style: FilledButton.styleFrom(
                                          backgroundColor: KonniColors.brand,
                                          foregroundColor: Colors.white,
                                          elevation: 0,
                                          minimumSize: const Size(0, 46),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),

                    const SizedBox(height: 12),

                    // 2 balanced stat cards
                    Row(
                      children: [
                        Expanded(
                          child: _statBox(
                            Icons.people_outline_rounded,
                            'Bạn đã mời',
                            '$totalReferred người',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _statBox(
                            Icons.stars_rounded,
                            'Điểm đã nhận',
                            '+$totalEarned điểm',
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Enter referral code card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: KonniColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Nhập mã giới thiệu từ bạn bè',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: KonniColors.ink,
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (alreadyClaimed)
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: KonniColors.successSoft,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: KonniColors.success
                                      .withValues(alpha: 0.25),
                                ),
                              ),
                              child: const Row(
                                children: [
                                  Icon(
                                    Icons.check_circle_rounded,
                                    size: 18,
                                    color: KonniColors.success,
                                  ),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Bạn đã nhận thưởng giới thiệu thành công.',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: KonniColors.success,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else ...[
                            if (compactBtns) ...[
                              _buildCodeInput(),
                              const SizedBox(height: 8),
                              FilledButton(
                                onPressed: _busy ? null : _applyCode,
                                style: FilledButton.styleFrom(
                                  backgroundColor: KonniColors.brand,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  minimumSize: const Size(0, 46),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: Text(_busy ? 'Đang gửi…' : 'Nhận quà'),
                              ),
                            ] else
                              Row(
                                children: [
                                  Expanded(child: _buildCodeInput()),
                                  const SizedBox(width: 8),
                                  FilledButton(
                                    onPressed: _busy ? null : _applyCode,
                                    style: FilledButton.styleFrom(
                                      backgroundColor: KonniColors.brand,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      minimumSize: const Size(96, 48),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    child: Text(_busy ? '…' : 'Nhận quà'),
                                  ),
                                ],
                              ),
                            if (_error != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                _error!,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: KonniColors.danger,
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Always-visible history section with composed empty state
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: KonniColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Flexible(
                                child: Text(
                                  'Lịch sử mời bạn thành công',
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: KonniColors.ink,
                                  ),
                                ),
                              ),
                              if (recent.isNotEmpty)
                                Text(
                                  '${recent.length} lượt',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: KonniColors.inkMuted,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (recent.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Column(
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: KonniColors.surfaceMuted,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(
                                      Icons.group_add_outlined,
                                      size: 22,
                                      color: KonniColors.inkMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Chưa có lượt mời thành công',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: KonniColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Gửi mã giới thiệu qua Zalo cho bạn bè để cả hai cùng nhận điểm thưởng.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      height: 1.45,
                                      color: KonniColors.inkMuted,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            for (var i = 0; i < recent.length; i++) ...[
                              if (i > 0)
                                const Divider(
                                    height: 16, color: KonniColors.border),
                              _referralHistoryRow(recent[i]),
                            ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCodeInput() => TextField(
        controller: _codeCtrl,
        textCapitalization: TextCapitalization.characters,
        onChanged: (_) => setState(() => _error = null),
        decoration: InputDecoration(
          hintText: 'VD: KONNI8A2F1',
          hintStyle:
              const TextStyle(fontSize: 13.5, color: KonniColors.inkSubtle),
          filled: true,
          fillColor: KonniColors.surfaceStage,
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          suffixIcon: _codeCtrl.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Xóa mã',
                  constraints:
                      const BoxConstraints(minWidth: 44, minHeight: 44),
                  onPressed: () => setState(() {
                    _codeCtrl.clear();
                    _error = null;
                  }),
                  icon: const Icon(Icons.close_rounded,
                      size: 18, color: KonniColors.inkMuted),
                ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: KonniColors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: KonniColors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: KonniColors.ink, width: 1.3),
          ),
        ),
      );

  Widget _referralHistoryRow(Json row) {
    final name = str(row['refereeName']).trim().isNotEmpty
        ? str(row['refereeName']).trim()
        : 'Bạn mới Konni Mart';
    final initial = name.substring(0, 1).toUpperCase();
    final pts = integer(row['pointsAwarded']);
    final created = DateTime.tryParse(str(row['createdAt'] ?? row['joinedAt']));
    final dateText = created == null
        ? ''
        : () {
            final vn = created.toUtc().add(const Duration(hours: 7));
            return '${vn.day.toString().padLeft(2, '0')}/${vn.month.toString().padLeft(2, '0')}/${vn.year}';
          }();

    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: KonniColors.surfaceMuted,
            shape: BoxShape.circle,
            border: Border.all(color: KonniColors.border),
          ),
          alignment: Alignment.center,
          child: Text(
            initial,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: KonniColors.ink,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: KonniColors.ink,
                ),
              ),
              if (dateText.isNotEmpty)
                Text(
                  dateText,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: KonniColors.inkMuted,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: KonniColors.successSoft,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '+$pts điểm',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: KonniColors.success,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }

  Widget _statBox(IconData icon, String label, String value) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: KonniColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: KonniColors.surfaceMuted,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: KonniColors.inkSecondary),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: KonniColors.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: KonniColors.ink,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

class _ReferralStepCol extends StatelessWidget {
  const _ReferralStepCol({
    required this.step,
    required this.label,
    required this.isFirst,
    required this.isLast,
  });

  final String step;
  final String label;
  final bool isFirst;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Container(
                height: 1.5,
                color: isFirst ? Colors.transparent : KonniColors.borderStrong,
              ),
            ),
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: KonniColors.surfaceMuted,
                border: Border.all(color: KonniColors.borderStrong),
              ),
              alignment: Alignment.center,
              child: Text(
                step,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: KonniColors.ink,
                ),
              ),
            ),
            Expanded(
              child: Container(
                height: 1.5,
                color: isLast ? Colors.transparent : KonniColors.borderStrong,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            label,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.5,
              height: 1.25,
              fontWeight: FontWeight.w600,
              color: KonniColors.inkSecondary,
            ),
          ),
        ),
      ],
    );
  }
}
