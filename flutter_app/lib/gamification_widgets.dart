// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'konni_icons.dart';
import 'member_screens.dart' show showPhoneAuthSheet;
import 'motion_ui.dart';
import 'purchase_ui.dart';
import 'shop.dart';

const _charcoal = Color(0xff111827);
const _subText = Color(0xff6b7280);
const _hairline = Color(0xffe5e7eb);
const _fieldFill = Color(0xfff4f5f7);
const _fieldBorder = Color(0xffe5e7eb);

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
    final nextTier = loyalty['nextTier'] is Map ? object(loyalty['nextTier']) : null;
    final tierName = str(tier['name']).isNotEmpty ? str(tier['name']) : 'Thành viên';
    final bonusRate = (tier['bonusRate'] is num) ? (tier['bonusRate'] as num).toDouble() : 1.0;
    final lifetimeSpent = integer(loyalty['lifetimeSpentVnd']);
    final currentMin = integer(tier['minSpend']);
    final nextMin = nextTier != null ? integer(nextTier['minSpend']) : currentMin;
    final remaining = nextTier != null ? (nextMin - lifetimeSpent).clamp(0, nextMin) : 0;
    final span = nextMin > currentMin ? (nextMin - currentMin) : 1;
    final progress = nextTier == null
        ? 1.0
        : ((lifetimeSpent - currentMin) / span).clamp(0.05, 1.0);
    final nextName = str(nextTier?['name']);
    final nextRate = (nextTier?['bonusRate'] is num)
        ? (nextTier!['bonusRate'] as num).toDouble()
        : bonusRate;

    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: onTapCard,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xfffef3f2),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xffe5e7eb)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Konni3dGlyph(
                            kind: KonniIconKind.loyaltyMedal, size: 15),
                        const SizedBox(width: 4),
                        Text(
                          tierName,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: brand,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    'Tích x${bonusRate == bonusRate.roundToDouble() ? bonusRate.toInt() : bonusRate.toStringAsFixed(1)} điểm',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _subText,
                    ),
                  ),
                  Text(
                    '· Đã chi ${vnd(lifetimeSpent)}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _charcoal,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DuoXpProgressBar(
                value: progress,
                height: 8,
                trackColor: const Color(0xffe5e7eb),
              ),
              const SizedBox(height: 8),
              Text(
                nextTier != null
                    ? 'Còn ${vnd(remaining)} nữa để lên hạng $nextName — tích x${nextRate == nextRate.roundToDouble() ? nextRate.toInt() : nextRate.toStringAsFixed(1)} điểm & ưu đãi thành viên'
                    : 'Bạn đang ở hạng cao nhất tại Konni Mart!',
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: _charcoal,
                ),
              ),
            ],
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

    return DuoConfettiBurst(
      trigger: _celebrateSeq,
      child: Material(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Konni3dGlyph(kind: KonniIconKind.coin, size: 18),
                      const SizedBox(width: 6),
                      const Expanded(
                        child: Text(
                          'Điểm danh nhận điểm mỗi ngày',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: _charcoal,
                          ),
                        ),
                      ),
                      if (signedIn && streakDay > 0)
                        Text(
                          'Chuỗi $streakDay/7 ngày',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: brand,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (var i = 0; i < 7; i++) ...[
                        if (i > 0) const SizedBox(width: 5),
                        Expanded(
                          child: _dayCell(
                            day: i + 1,
                            points: rewards[i],
                            done: signedIn && (i + 1) <= streakDay,
                            isToday: signedIn && !checkedToday && (i + 1) == nextDay,
                            isDay7: i == 6,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  DuoPressButton(
                    buttonKey: const Key('daily-checkin-btn'),
                    height: 42,
                    borderRadius: 10,
                    depth: checkedToday ? 0 : 4,
                    backgroundColor: checkedToday ? const Color(0xfff3f4f6) : brand,
                    foregroundColor: checkedToday ? _subText : Colors.white,
                    disabledBackgroundColor: const Color(0xfff3f4f6),
                    disabledForegroundColor: _subText,
                    onPressed: _busy || checkedToday ? null : _checkin,
                    child: Text(
                      _busy
                          ? 'Đang điểm danh...'
                          : !signedIn
                              ? 'Đăng nhập để điểm danh nhận +$todayReward điểm'
                              : checkedToday
                                  ? 'Đã điểm danh hôm nay ✓ (Quay lại ngày mai)'
                                  : 'Điểm danh ngày $nextDay — Nhận +$todayReward điểm',
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              Positioned(
                right: 12,
                bottom: 46,
                child: DuoFloatingReward(
                  trigger: _celebrateSeq,
                  label: _floatingLabel,
                ),
              ),
            ],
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
        ? const Color(0xfffef3f2)
        : isToday
            ? Colors.white
            : _fieldFill;
    final border = done || isToday ? brand : _hairline;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border, width: isToday ? 1.3 : 1),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'N$day',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: done || isToday ? brand : _subText,
            ),
          ),
          const SizedBox(height: 3),
          done
              ? const Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: brand,
                )
              : Konni3dGlyph(
                  kind: isDay7 ? KonniIconKind.gift : KonniIconKind.coin,
                  size: 17,
                ),
          const SizedBox(height: 2),
          Text(
            '+$points',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: done || isDay7 ? brand : _charcoal,
            ),
          ),
        ],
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
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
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
                      color: _charcoal,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Đóng',
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _hairline),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0a000000),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      ClipOval(
                        child: Image.asset(
                          'assets/konni-mart-logo.jpg',
                          width: 34,
                          height: 34,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _charcoal,
                              ),
                            ),
                            Text(
                              '$tierName · $points điểm',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: brand,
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
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xffe5e7eb)),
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
                          style: const TextStyle(
                            fontSize: 17,
                            letterSpacing: 2.4,
                            fontWeight: FontWeight.w800,
                            color: _charcoal,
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
                      color: _subText,
                    ),
                  ),
                  const SizedBox(height: 12),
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
                      foregroundColor: _charcoal,
                      side: const BorderSide(color: _fieldBorder),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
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

/// Full Referral page ("Giới thiệu bạn bè nhận quà").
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
      setState(() => _error = 'Nhập mã giới thiệu hợp lệ.');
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: _hairline),
        ),
        title: const Text(
          'Giới thiệu bạn bè',
          style: TextStyle(
              fontSize: 17, fontWeight: FontWeight.w700, color: _charcoal),
        ),
      ),
      body: ListenableBuilder(
        listenable: widget.shop,
        builder: (context, _) {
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

          return ListView(
            padding: const EdgeInsets.only(bottom: 28),
            children: [
              Material(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Mời bạn cùng mua hàng Nhật chính hãng',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: _charcoal,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Chia sẻ mã giới thiệu qua Zalo: bạn nhận +$referrerPts điểm (${vnd(referrerPts * 1000)}) và bạn mới nhận ngay +$refereePts điểm (${vnd(refereePts * 1000)})!',
                        style: const TextStyle(
                          fontSize: 13.5,
                          height: 1.45,
                          color: _subText,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xffffffff),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xffe5e7eb)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Mã giới thiệu của bạn',
                                    style: TextStyle(
                                        fontSize: 11.5, color: _subText),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    myCode.isNotEmpty ? myCode : '—',
                                    style: const TextStyle(
                                      fontSize: 20,
                                      letterSpacing: 1.4,
                                      fontWeight: FontWeight.w800,
                                      color: brand,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            FilledButton.icon(
                              onPressed: myCode.isEmpty
                                  ? null
                                  : () {
                                      final shareText =
                                          'Mời bạn mua hàng nội địa Nhật & Mẹ Bé tại Konni Mart! Nhập mã giới thiệu $myCode khi đăng nhập để cả hai cùng nhận quà ${vnd(refereePts * 1000)} nhé!';
                                      Clipboard.setData(
                                          ClipboardData(text: shareText));
                                      showAppToast(
                                        context,
                                        message:
                                            'Đã sao chép lời mời Zalo kèm mã $myCode!',
                                        icon: Icons.share_outlined,
                                      );
                                    },
                              icon: const Icon(Icons.share_outlined, size: 16),
                              label: const Text('Chia sẻ Zalo'),
                              style: FilledButton.styleFrom(
                                backgroundColor: brand,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _statBox(
                                'Bạn đã mời', '$totalReferred người'),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _statBox(
                                'Điểm đã nhận', '+$totalEarned điểm'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Material(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Nhập mã giới thiệu từ bạn bè',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: _charcoal,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (alreadyClaimed)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xffeef9f3),
                            borderRadius: BorderRadius.circular(10),
                            border:
                                Border.all(color: const Color(0xffb8e6cd)),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.check_circle_rounded,
                                  size: 18, color: Color(0xff16794f)),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Bạn đã nhận thưởng giới thiệu thành công.',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xff16794f),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      else ...[
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _codeCtrl,
                                textCapitalization:
                                    TextCapitalization.characters,
                                decoration: InputDecoration(
                                  hintText: 'Nhập mã VD: KONNI8A2F1',
                                  filled: true,
                                  fillColor: _fieldFill,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 12),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide:
                                        const BorderSide(color: _fieldBorder),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide:
                                        const BorderSide(color: _fieldBorder),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: _busy ? null : _applyCode,
                              style: FilledButton.styleFrom(
                                backgroundColor: brand,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                minimumSize: const Size(88, 44),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: Text(_busy ? '...' : 'Nhận quà'),
                            ),
                          ],
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 6),
                          Text(_error!,
                              style: const TextStyle(
                                  fontSize: 12.5, color: brand)),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              if (recent.isNotEmpty) ...[
                const SizedBox(height: 8),
                Material(
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Lịch sử mời bạn thành công',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: _charcoal,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final row in recent)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            leading: const Icon(Icons.person_add_alt_1_outlined,
                                size: 18, color: brand),
                            title: Text(str(row['refereeName']),
                                style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600)),
                            trailing: Text(
                              '+${integer(row['pointsAwarded'])} điểm',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Color(0xff16794f),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _statBox(String label, String value) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: _fieldFill,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(fontSize: 11.5, color: _subText)),
            const SizedBox(height: 2),
            Text(value,
                style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: _charcoal)),
          ],
        ),
      );
}
