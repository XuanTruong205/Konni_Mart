// ignore_for_file: deprecated_member_use
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'konni_icons.dart';
import 'motion_ui.dart';
import 'purchase_ui.dart';
import 'shop.dart';
import 'vietnam_address.dart';
import 'zalo_bridge.dart';

const _hairline = Color(0xffe5e7eb);
const _fieldFill = Color(0xfff4f5f7);
const _charcoal = Color(0xff111827);
const _subText = Color(0xff6b7280);

InputDecoration _cleanInput({String? hintText}) => InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(fontSize: 14, color: Color(0xff9ca3af)),
      filled: true,
      fillColor: _fieldFill,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: KonniColors.brand, width: 1.4),
      ),
    );

Widget _labeledField({
  required String label,
  required Widget field,
}) =>
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: Color(0xff374151),
          ),
        ),
        const SizedBox(height: 6),
        field,
      ],
    );

Future<bool> showPhoneAuthSheet(BuildContext context, Shop shop) async {
  final result = await Navigator.of(context).push<bool>(
    konniVerticalSheetRoute<bool>(
      builder: (_) => _PhoneAuthSheet(shop: shop),
    ),
  );
  return result == true;
}

class _PhoneAuthSheet extends StatefulWidget {
  const _PhoneAuthSheet({required this.shop});
  final Shop shop;

  @override
  State<_PhoneAuthSheet> createState() => _PhoneAuthSheetState();
}

class _PhoneAuthSheetState extends State<_PhoneAuthSheet>
    with SingleTickerProviderStateMixin {
  final _phoneCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  late final AnimationController _welcomeCtrl;
  late final Animation<double> _sheetDismissFade;
  late final Animation<Offset> _sheetDismissSlide;
  late final Animation<double> _welcomeFade;
  late final Animation<double> _welcomeLogoScale;
  late final Animation<Offset> _welcomeLogoSlide;
  late final Animation<Offset> _welcomeTextSlide;
  late final Animation<double> _welcomeExitFade;
  bool _stepOtp = false;
  bool _claimGuestOrders = true;
  bool _busy = false;
  bool _didPop = false;
  String? _error;
  String? _demoOtp;
  String _phoneMasked = '';
  String? _welcomeName;
  String _welcomeSub = '';

  @override
  void initState() {
    super.initState();
    _welcomeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1120),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          _popSuccess();
        }
      });
    // White login sheet drops & fades out as Wine hero expands to full screen (00:03–00:04).
    _sheetDismissFade = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _welcomeCtrl,
        curve: const Interval(0.0, 0.28, curve: Curves.easeOutCubic),
      ),
    );
    _sheetDismissSlide = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(0, 0.22),
    ).animate(
      CurvedAnimation(
        parent: _welcomeCtrl,
        curve: const Interval(0.0, 0.34, curve: KonniMotion.curve),
      ),
    );
    // Welcome copy & logo glide in with KonniMotion.spring (zero Opacity saveLayer).
    _welcomeFade = CurvedAnimation(
      parent: _welcomeCtrl,
      curve: const Interval(0.10, 0.38, curve: Curves.easeOut),
    );
    _welcomeLogoScale = Tween<double>(begin: 0.78, end: 1.0).animate(
      CurvedAnimation(
        parent: _welcomeCtrl,
        curve: const Interval(0.12, 0.46, curve: KonniMotion.spring),
      ),
    );
    _welcomeLogoSlide = Tween<Offset>(
      begin: const Offset(-0.32, 0),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _welcomeCtrl,
        curve: const Interval(0.12, 0.46, curve: KonniMotion.spring),
      ),
    );
    _welcomeTextSlide = Tween<Offset>(
      begin: const Offset(0, 0.16),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _welcomeCtrl,
        curve: const Interval(0.18, 0.50, curve: KonniMotion.curve),
      ),
    );
    _welcomeExitFade = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _welcomeCtrl,
        curve: const Interval(0.80, 1.0, curve: Curves.easeInCubic),
      ),
    );
  }

  void _popSuccess() {
    if (_didPop || !mounted) return;
    _didPop = true;
    Navigator.of(context).pop(true);
  }

  @override
  void dispose() {
    _welcomeCtrl.dispose();
    _phoneCtrl.dispose();
    _nameCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  void _completeWithWelcome({
    required String fallbackName,
    required int bonus,
    required int claimed,
  }) {
    final customerName = str(
      widget.shop.memberCustomer?['fullName'] ??
          widget.shop.memberCustomer?['name'],
    ).trim();
    final resolved =
        customerName.isNotEmpty ? customerName : fallbackName.trim();
    final displayName = resolved.isNotEmpty ? resolved : 'Bạn';
    final subParts = <String>[
      if (bonus > 0) '+$bonus điểm chào mừng',
      if (claimed > 0) 'Đã đồng bộ $claimed đơn hàng',
    ];
    if (MediaQuery.disableAnimationsOf(context)) {
      _popSuccess();
      return;
    }
    setState(() {
      _busy = false;
      _welcomeName = displayName;
      _welcomeSub = subParts.join(' · ');
    });
    _welcomeCtrl.forward(from: 0);
  }

  Future<void> _requestOtp() async {
    final phone = _phoneCtrl.text.trim();
    if (phone.isEmpty) {
      setState(() => _error = 'Vui lòng nhập số điện thoại.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await widget.shop.api.requestPhoneOtp(phone);
      if (!mounted) return;
      setState(() {
        _stepOtp = true;
        _demoOtp = str(res['demoOtp']).isEmpty ? null : str(res['demoOtp']);
        _phoneMasked =
            str(res['phoneMasked']).isEmpty ? phone : str(res['phoneMasked']);
      });
    } on ApiError catch (err) {
      if (mounted) setState(() => _error = err.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Chưa gửi được mã OTP. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyOtp() async {
    final otp = _otpCtrl.text.trim();
    if (otp.length != 6) {
      setState(() => _error = 'Vui lòng nhập đủ 6 chữ số OTP.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await widget.shop.api.verifyPhoneOtp(
        phone: _phoneCtrl.text.trim(),
        otp: otp,
        fullName: _nameCtrl.text.trim(),
        claimGuestOrders: _claimGuestOrders,
      );
      await widget.shop.applyMemberAuth(res);
      if (!mounted) return;
      final bonus = res['welcomeBonusAwarded'] is int
          ? res['welcomeBonusAwarded'] as int
          : 0;
      final claimed =
          res['claimedOrders'] is int ? res['claimedOrders'] as int : 0;
      _completeWithWelcome(
        fallbackName: _nameCtrl.text.trim(),
        bonus: bonus,
        claimed: claimed,
      );
    } on ApiError catch (err) {
      if (mounted) setState(() => _error = err.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Chưa xác minh được mã OTP.');
    } finally {
      if (mounted && _welcomeName == null) setState(() => _busy = false);
    }
  }

  Future<void> _signInWithZalo() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final identity = await requestZaloIdentity();
      if (!mounted) return;
      if (!identity.ok) {
        setState(() {
          _error = isZaloMiniAppRuntime()
              ? 'Bạn chưa cấp quyền thông tin Zalo. Bạn vẫn có thể đăng nhập bằng SĐT bên dưới.'
              : 'Tính năng đăng nhập Zalo hoạt động khi mở trong ứng dụng Zalo. Vui lòng dùng SĐT bên dưới.';
        });
        return;
      }
      final res = await widget.shop.signInWithZalo(
        zaloUserId: identity.id,
        displayName: identity.name.isNotEmpty ? identity.name : 'Khách Zalo',
        avatar: identity.avatar,
        zaloAccessToken: identity.accessToken,
        phoneAccessToken: identity.phoneToken,
        claimGuestOrders: _claimGuestOrders,
      );
      if (!mounted) return;
      final bonus = res['welcomeBonusAwarded'] is int
          ? res['welcomeBonusAwarded'] as int
          : 0;
      final claimed =
          res['claimedOrders'] is int ? res['claimedOrders'] as int : 0;
      _completeWithWelcome(
        fallbackName: identity.name,
        bonus: bonus,
        claimed: claimed,
      );
    } on ApiError catch (err) {
      if (mounted) setState(() => _error = err.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Chưa đăng nhập được bằng Zalo lúc này.');
      }
    } finally {
      if (mounted && _welcomeName == null) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final showingWelcome = _welcomeName != null;
    final zaloCfg =
        widget.shop.catalog?.zaloMiniApp ?? const <String, dynamic>{};
    final showZaloQuickBtn =
        isZaloMiniAppRuntime() || str(zaloCfg['appId']).isNotEmpty;

    return Scaffold(
      backgroundColor: KonniColors.brandHero,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              KonniColors.brandHero,
              KonniColors.brandHeroDark,
            ],
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Layer 1: Split Wine header + white bottom sheet (morphs down smoothly on login success)
            IgnorePointer(
              ignoring: showingWelcome,
              child: RepaintBoundary(
                child: FadeTransition(
                  opacity: showingWelcome
                      ? _sheetDismissFade
                      : const AlwaysStoppedAnimation<double>(1.0),
                  child: SlideTransition(
                    position: showingWelcome
                        ? _sheetDismissSlide
                        : const AlwaysStoppedAnimation<Offset>(Offset.zero),
                    child: SafeArea(
                      bottom: false,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 560),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final compactHero = constraints.maxHeight < 620 ||
                                  MediaQuery.viewInsetsOf(context).bottom > 80;
                              return CustomScrollView(
                                slivers: [
                      SliverToBoxAdapter(
                        child: Stack(
                          children: [
                            Positioned(
                              right: -28,
                              top: -12,
                              child: IgnorePointer(
                                child: Container(
                                  width: 150,
                                  height: 150,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withValues(alpha: 0.08),
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                22,
                                compactHero ? 8 : 14,
                                12,
                                compactHero ? 18 : 28,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(3),
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Colors.white
                                              .withValues(alpha: 0.16),
                                          border: Border.all(
                                            color: Colors.white
                                                .withValues(alpha: 0.35),
                                          ),
                                        ),
                                        child: ClipOval(
                                          child: Image.asset(
                                            'assets/konni-mart-logo.jpg',
                                            width: 40,
                                            height: 40,
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      const Expanded(
                                        child: Text(
                                          'Konni Mart.',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: -0.3,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Đóng',
                                        onPressed: () =>
                                            Navigator.pop(context),
                                        icon: Container(
                                          width: 34,
                                          height: 34,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: Colors.white
                                                .withValues(alpha: 0.14),
                                          ),
                                          child: const Icon(
                                            Icons.close_rounded,
                                            size: 19,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  SizedBox(height: compactHero ? 14 : 26),
                                  AnimatedSwitcher(
                                    duration: reduceMotion
                                        ? Duration.zero
                                        : KonniMotion.fast,
                                    child: Text(
                                      _stepOtp
                                          ? 'Xác thực mã OTP.'
                                          : 'Hàng Nhật chính hãng,\ngiao tận cửa.',
                                      key: ValueKey(_stepOtp),
                                      style: TextStyle(
                                        fontSize: compactHero ? 23 : 27,
                                        height: 1.16,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.5,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    _stepOtp
                                        ? 'Mã gồm 6 chữ số đã gửi tới $_phoneMasked'
                                        : 'Đồng bộ đơn hàng, sổ địa chỉ và tích điểm thành viên.',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      height: 1.4,
                                      color:
                                          Colors.white.withValues(alpha: 0.84),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: KonniStaggerIn(
                          index: 1,
                          stepMs: 90,
                          baseMs: 360,
                          offsetY: 42,
                          scaleFrom: 0.99,
                          child: ClipRRect(
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(KonniRadius.sheetLarge),
                            ),
                            child: Material(
                              color: Colors.white,
                              child: SafeArea(
                                top: false,
                                child: Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(22, 24, 22, 24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      KonniStaggerIn(
                                        index: 2,
                                        offsetY: 12,
                                        child: Text(
                                          _stepOtp
                                              ? 'Nhập mã xác thực'
                                              : 'Đăng nhập bằng số điện thoại',
                                          style: const TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: -0.25,
                                            color: _charcoal,
                                          ),
                                        ),
                                      ),
                                    const SizedBox(height: 16),
                                    if (!_stepOtp && showZaloQuickBtn) ...[
                                      OutlinedButton.icon(
                                        key: const Key(
                                            'member-zalo-quick-login-btn'),
                                        onPressed:
                                            _busy ? null : _signInWithZalo,
                                        icon: const Icon(Icons.bolt_rounded,
                                            size: 19, color: Color(0xff0068ff)),
                                        label: const Text(
                                          'Đăng nhập nhanh bằng Zalo',
                                          style: TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xff0068ff),
                                          ),
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          backgroundColor:
                                              const Color(0xfff0f6ff),
                                          side: const BorderSide(
                                              color: Color(0xffbfdbfe)),
                                          minimumSize:
                                              const Size(double.infinity, 48),
                                          shape: const StadiumBorder(),
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      Row(
                                        children: const [
                                          Expanded(
                                              child: Divider(color: _hairline)),
                                          Padding(
                                            padding: EdgeInsets.symmetric(
                                                horizontal: 10),
                                            child: Text(
                                              'hoặc dùng số điện thoại',
                                              style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: _subText),
                                            ),
                                          ),
                                          Expanded(
                                              child: Divider(color: _hairline)),
                                        ],
                                      ),
                                      const SizedBox(height: 14),
                                    ],
                                    if (!_stepOtp) ...[
                                      _labeledField(
                                        label: 'Số điện thoại',
                                        field: TextField(
                                          key: const Key('member-auth-phone'),
                                          controller: _phoneCtrl,
                                          keyboardType: TextInputType.phone,
                                          textInputAction: TextInputAction.next,
                                          decoration: _cleanInput(
                                              hintText: '0906 500 104'),
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      _labeledField(
                                        label: 'Họ tên (không bắt buộc)',
                                        field: TextField(
                                          key: const Key('member-auth-name'),
                                          controller: _nameCtrl,
                                          textInputAction: TextInputAction.done,
                                          decoration: _cleanInput(
                                              hintText: 'Ví dụ: Lan Anh'),
                                        ),
                                      ),
                                    ] else ...[
                                      if (_demoOtp != null)
                                        Container(
                                          margin:
                                              const EdgeInsets.only(bottom: 14),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 12, vertical: 9),
                                          decoration: BoxDecoration(
                                            color: _fieldFill,
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                          child: Wrap(
                                            spacing: 8,
                                            runSpacing: 4,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            alignment:
                                                WrapAlignment.spaceBetween,
                                            children: [
                                              Text(
                                                'Mã thử nghiệm: $_demoOtp',
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                  color: _charcoal,
                                                ),
                                              ),
                                              TextButton(
                                                key: const Key(
                                                    'member-fill-demo-otp'),
                                                onPressed: () => setState(() =>
                                                    _otpCtrl.text = _demoOtp!),
                                                style: TextButton.styleFrom(
                                                  foregroundColor: brand,
                                                  padding: const EdgeInsets
                                                      .symmetric(horizontal: 8),
                                                  minimumSize:
                                                      const Size(44, 40),
                                                  tapTargetSize:
                                                      MaterialTapTargetSize
                                                          .shrinkWrap,
                                                ),
                                                child: const Text(
                                                  'Điền nhanh',
                                                  style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.w700),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      _labeledField(
                                        label: 'Mã OTP (6 chữ số)',
                                        field: TextField(
                                          key: const Key('member-auth-otp'),
                                          controller: _otpCtrl,
                                          keyboardType: TextInputType.number,
                                          maxLength: 6,
                                          style: const TextStyle(
                                            fontSize: 18,
                                            letterSpacing: 4,
                                            fontWeight: FontWeight.w700,
                                          ),
                                          decoration:
                                              _cleanInput(hintText: '••••••')
                                                  .copyWith(counterText: ''),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      CheckboxListTile(
                                        contentPadding: EdgeInsets.zero,
                                        dense: true,
                                        controlAffinity:
                                            ListTileControlAffinity.leading,
                                        activeColor: brand,
                                        value: _claimGuestOrders,
                                        onChanged: _busy
                                            ? null
                                            : (v) => setState(() =>
                                                _claimGuestOrders = v ?? true),
                                        title: const Text(
                                          'Liên kết đơn hàng đã đặt trên máy này',
                                          style: TextStyle(
                                              fontSize: 13, color: _charcoal),
                                        ),
                                      ),
                                    ],
                                    if (_error != null) ...[
                                      const SizedBox(height: 10),
                                      Text(
                                        _error!,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: brand,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 20),
                                    FilledButton(
                                      key: Key(_stepOtp
                                          ? 'member-verify-otp-btn'
                                          : 'member-send-otp-btn'),
                                      onPressed: _busy
                                          ? null
                                          : (_stepOtp
                                              ? _verifyOtp
                                              : _requestOtp),
                                      style: FilledButton.styleFrom(
                                        elevation: 0,
                                        backgroundColor: KonniColors.brand,
                                        foregroundColor: Colors.white,
                                        minimumSize:
                                            const Size(double.infinity, 50),
                                        shape: const StadiumBorder(),
                                      ),
                                      child: _busy
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            )
                                          : Text(
                                              _stepOtp
                                                  ? 'Xác nhận'
                                                  : 'Tiếp tục',
                                              style: const TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                    ),
                                    if (_stepOtp) ...[
                                      const SizedBox(height: 10),
                                      Wrap(
                                        alignment: WrapAlignment.spaceBetween,
                                        spacing: 8,
                                        runSpacing: 4,
                                        children: [
                                          TextButton(
                                            onPressed: _busy
                                                ? null
                                                : () => setState(() {
                                                      _stepOtp = false;
                                                      _otpCtrl.clear();
                                                      _error = null;
                                                    }),
                                            style: TextButton.styleFrom(
                                                foregroundColor: _subText),
                                            child: const Text(
                                                'Đổi số điện thoại'),
                                          ),
                                          TextButton(
                                            onPressed:
                                                _busy ? null : _requestOtp,
                                            style: TextButton.styleFrom(
                                                foregroundColor: brand),
                                            child: const Text('Gửi lại mã'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ),
  ),
),

            // Layer 2: Expanding Wine full-screen Welcome overlay (GPU-composited FadeTransition, zero Opacity saveLayer)
            if (showingWelcome)
              Positioned.fill(
                child: KonniSakuraBurst(
                  autoPlay: true,
                  subtle: true,
                  duration: const Duration(milliseconds: 1080),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _popSuccess,
                    child: SafeArea(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 28,
                            vertical: 24,
                          ),
                          child: RepaintBoundary(
                            child: FadeTransition(
                              opacity: _welcomeExitFade,
                              child: FadeTransition(
                                opacity: _welcomeFade,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SlideTransition(
                                      position: _welcomeLogoSlide,
                                      child: ScaleTransition(
                                        scale: _welcomeLogoScale,
                                        child: AnimatedBuilder(
                                          animation: _welcomeCtrl,
                                          builder: (_, logo) {
                                            final t = _welcomeCtrl.value;
                                            final bob = t > 0.46 && t < 0.80
                                                ? -6.0 *
                                                    math.sin(
                                                      ((t - 0.46) / 0.34) *
                                                          math.pi,
                                                    )
                                                : 0.0;
                                            final exitDx = t > 0.80
                                                ? 64.0 *
                                                    Curves.easeInCubic
                                                        .transform(
                                                      ((t - 0.80) / 0.20)
                                                          .clamp(0.0, 1.0),
                                                    )
                                                : 0.0;
                                            return Transform.translate(
                                              offset: Offset(exitDx, bob),
                                              child: logo,
                                            );
                                          },
                                          child: Container(
                                            width: 82,
                                            height: 82,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: Colors.white
                                                  .withValues(alpha: 0.16),
                                              border: Border.all(
                                                color: Colors.white
                                                    .withValues(alpha: 0.38),
                                              ),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: Colors.black
                                                      .withValues(alpha: 0.18),
                                                  blurRadius: 24,
                                                  offset: const Offset(0, 10),
                                                ),
                                              ],
                                            ),
                                            padding: const EdgeInsets.all(6),
                                            child: ClipOval(
                                              child: Image.asset(
                                                'assets/konni-mart-logo.jpg',
                                                fit: BoxFit.cover,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 22),
                                    SlideTransition(
                                      position: _welcomeTextSlide,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'Chào mừng trở lại,\n$_welcomeName',
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              fontSize: 28,
                                              height: 1.2,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: -0.5,
                                              color: Colors.white,
                                            ),
                                          ),
                                          if (_welcomeSub.isNotEmpty) ...[
                                            const SizedBox(height: 12),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 14,
                                                vertical: 6,
                                              ),
                                              decoration: BoxDecoration(
                                                color: Colors.white
                                                    .withValues(alpha: 0.16),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                _welcomeSub,
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ),
                  ),
                ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> showMemberProfileSheet(BuildContext context, Shop shop) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => _MemberProfileSheet(shop: shop),
  );
}

class _MemberProfileSheet extends StatefulWidget {
  const _MemberProfileSheet({required this.shop});
  final Shop shop;

  @override
  State<_MemberProfileSheet> createState() => _MemberProfileSheetState();
}

class _MemberProfileSheetState extends State<_MemberProfileSheet> {
  late final TextEditingController _nameCtrl;
  late String _oosAction;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(
      text: str(widget.shop.memberCustomer?['fullName']),
    );
    _oosAction = str(widget.shop.memberCustomer?['defaultOosAction']);
    if (!['remove_item', 'substitute_preapproved', 'ask_me']
        .contains(_oosAction)) {
      _oosAction = 'remove_item';
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Vui lòng nhập tên hiển thị.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.shop.updateMemberProfile(
        fullName: name,
        defaultOosAction: _oosAction,
      );
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã lưu thông tin tài khoản.')),
      );
    } on ApiError catch (err) {
      if (mounted) setState(() => _error = err.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Chưa cập nhật được hồ sơ.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final customer = widget.shop.memberCustomer ?? const <String, dynamic>{};
    final phone = str(customer['phone']).trim();
    final tierLabel = str(customer['tierLabel'] ?? customer['tierName']).trim().isNotEmpty
        ? str(customer['tierLabel'] ?? customer['tierName']).trim()
        : 'Thành viên';
    final points = customer['pointsBalance'];
    final pointsText = points is num ? '${points.toInt()} điểm' : null;
    final displayName = _nameCtrl.text.trim().isNotEmpty
        ? _nameCtrl.text.trim()
        : str(customer['fullName']).trim();
    final initial = displayName.isNotEmpty
        ? displayName.substring(0, 1).toUpperCase()
        : 'K';

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xffe5e7eb),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Expanded(
                  child: Text(
                    'Thông tin cá nhân',
                    style: TextStyle(
                      fontSize: 17.5,
                      fontWeight: FontWeight.w700,
                      color: inkDark,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Đóng',
                  constraints:
                      const BoxConstraints(minWidth: 44, minHeight: 44),
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: inkMuted),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: KonniColors.surfaceStage,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: KonniColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: KonniColors.ink,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      initial,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              phone.isNotEmpty ? phone : 'Tài khoản thành viên',
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: inkDark,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: KonniColors.successSoft,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: KonniColors.success
                                      .withValues(alpha: 0.22),
                                ),
                              ),
                              child: const Text(
                                'Đã xác thực',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: KonniColors.success,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          pointsText != null
                              ? '$tierLabel · $pointsText'
                              : tierLabel,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: inkMuted,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _labeledField(
              label: 'Họ và tên',
              field: TextField(
                controller: _nameCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Nhập tên của bạn',
                  hintStyle: const TextStyle(
                      fontSize: 14, color: KonniColors.inkSubtle),
                  prefixIcon: const Icon(
                    Icons.person_outline_rounded,
                    size: 20,
                    color: KonniColors.inkMuted,
                  ),
                  filled: true,
                  fillColor: KonniColors.surfaceStage,
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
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
                    borderSide:
                        const BorderSide(color: KonniColors.ink, width: 1.3),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Xử lý mặc định khi sản phẩm hết hàng',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: inkDark,
              ),
            ),
            const SizedBox(height: 8),
            for (final opt in const [
              (
                'remove_item',
                'Bỏ món hết, giao các món còn lại',
                'Tự động trừ tiền món hết, không làm chậm đơn.'
              ),
              (
                'ask_me',
                'Gọi hoặc nhắn Zalo xác nhận trước',
                'Nhân viên liên hệ trước khi soạn hàng.'
              ),
              (
                'substitute_preapproved',
                'Đổi sang quy cách tương đương',
                'Ưu tiên cùng thương hiệu và giá tương đương.'
              ),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _busy
                        ? null
                        : () => setState(() => _oosAction = opt.$1),
                    borderRadius: BorderRadius.circular(14),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 12),
                      decoration: BoxDecoration(
                        color: _oosAction == opt.$1
                            ? KonniColors.brandSoft
                            : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _oosAction == opt.$1
                              ? KonniColors.brand
                              : KonniColors.border,
                          width: _oosAction == opt.$1 ? 1.4 : 1,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              _oosAction == opt.$1
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_unchecked,
                              size: 20,
                              color: _oosAction == opt.$1
                                  ? KonniColors.brand
                                  : KonniColors.inkSubtle,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  opt.$2,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: _oosAction == opt.$1
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color: inkDark,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  opt.$3,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    height: 1.35,
                                    color: inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: KonniColors.surfaceStage,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: KonniColors.border),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.verified_user_outlined,
                      size: 16,
                      color: KonniColors.inkSecondary,
                    ),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Riêng Sữa công thức, Size bỉm & TPCN Nhật cửa hàng luôn xác nhận trước, không tự ý đổi.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: inkMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!,
                  style: const TextStyle(
                      fontSize: 13, color: KonniColors.danger)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: KonniColors.brand,
                foregroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                _busy ? 'Đang lưu…' : 'Lưu thay đổi',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _normalizeAddressPhone(String raw) {
  final digits = raw.replaceAll(RegExp(r'[\s().-]'), '');
  if (RegExp(r'^\+84[35789]\d{8}$').hasMatch(digits)) {
    return '0${digits.substring(3)}';
  }
  if (RegExp(r'^0084[35789]\d{8}$').hasMatch(digits)) {
    return '0${digits.substring(4)}';
  }
  if (RegExp(r'^84[35789]\d{8}$').hasMatch(digits)) {
    return '0${digits.substring(2)}';
  }
  return digits;
}

bool _isSessionExpiredAddressError(ApiError err) {
  final code = err.code.toUpperCase();
  return err.status == 401 ||
      code == 'SESSION_EXPIRED' ||
      code == 'SESSION_REQUIRED' ||
      code == 'ORDER_SESSION_UNAVAILABLE';
}

String _formatAddressPhone(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  final normalized = _normalizeAddressPhone(trimmed);
  if (RegExp(r'^0\d{9}$').hasMatch(normalized)) {
    return '${normalized.substring(0, 4)} '
        '${normalized.substring(4, 7)} '
        '${normalized.substring(7)}';
  }
  return trimmed;
}

bool _isOfflineAddressError(ApiError err) {
  final code = err.code.toUpperCase();
  final msg = err.message.toLowerCase();
  return err.status == 0 ||
      code.contains('NETWORK') ||
      code.contains('TIMEOUT') ||
      code.contains('OFFLINE') ||
      msg.contains('kết nối') ||
      msg.contains('mạng');
}

IconData _addressLabelIcon(String label) {
  final lower = label.toLowerCase();
  if (lower.contains('công ty') ||
      lower.contains('văn phòng') ||
      lower.contains('cơ quan') ||
      lower.contains('office') ||
      lower.contains('work')) {
    return Icons.business_outlined;
  }
  if (lower.contains('nhà') || lower.contains('home')) {
    return Icons.home_outlined;
  }
  return Icons.location_on_outlined;
}

String _formatFullAddress(Json addr) => [
      str(addr['streetLine']).trim(),
      str(addr['wardName']).trim(),
      str(addr['districtName']).trim(),
      str(addr['provinceName']).trim(),
    ].where((s) => s.isNotEmpty).join(', ');

class AddressBookPage extends StatefulWidget {
  const AddressBookPage({super.key, required this.shop});
  final Shop shop;

  @override
  State<AddressBookPage> createState() => _AddressBookPageState();
}

class _AddressBookPageState extends State<AddressBookPage> {
  bool _loading = false;
  String? _error;
  bool _errorIsOffline = false;
  String? _busyAddressId;
  String? _busyAction;
  int _loadSeq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _handleSessionExpired() {
    _loadSeq++;
    widget.shop.clearExpiredMemberSession();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = null;
      _errorIsOffline = false;
      _busyAddressId = null;
      _busyAction = null;
    });
    showAppToast(
      context,
      message: 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
      icon: Icons.lock_clock_outlined,
      iconColor: KonniColors.danger,
    );
  }

  Future<void> _load() async {
    if (!widget.shop.isMemberSignedIn) return;
    final seq = ++_loadSeq;
    setState(() {
      _loading = true;
      _error = null;
      _errorIsOffline = false;
    });
    try {
      await widget.shop.refreshMemberAddresses();
    } on ApiError catch (err) {
      if (!mounted || seq != _loadSeq) return;
      if (_isSessionExpiredAddressError(err)) {
        _handleSessionExpired();
        return;
      }
      setState(() {
        _error = err.message;
        _errorIsOffline = _isOfflineAddressError(err);
      });
    } catch (_) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _error = 'Chưa tải được sổ địa chỉ. Vui lòng kiểm tra mạng và thử lại.';
        _errorIsOffline = true;
      });
    } finally {
      if (mounted && seq == _loadSeq) setState(() => _loading = false);
    }
  }

  Future<void> _openEditor({Json? existing}) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AddressEditorPage(shop: widget.shop, existing: existing),
      ),
    );
    if (saved == true && mounted) {
      HapticFeedback.lightImpact();
      showAppToast(
        context,
        message: existing == null
            ? 'Đã thêm địa chỉ giao hàng'
            : 'Đã cập nhật địa chỉ giao hàng',
        icon: Icons.check_circle_rounded,
        iconColor: KonniColors.success,
      );
    }
  }

  Future<void> _setDefault(Json addr) async {
    final id = str(addr['id']).trim();
    if (id.isEmpty || _busyAddressId != null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _busyAddressId = id;
      _busyAction = 'default';
    });
    try {
      await widget.shop.saveMemberAddress({'isDefault': true}, id: id);
      if (mounted) {
        showAppToast(
          context,
          message: 'Đã đặt làm địa chỉ mặc định',
          icon: Icons.check_circle_rounded,
          iconColor: KonniColors.success,
        );
      }
    } on ApiError catch (err) {
      if (!mounted) return;
      if (_isSessionExpiredAddressError(err)) {
        _handleSessionExpired();
        return;
      }
      showAppToast(
        context,
        message: err.message,
        icon: Icons.error_outline_rounded,
        iconColor: KonniColors.danger,
      );
    } catch (_) {
      if (mounted) {
        showAppToast(
          context,
          message: 'Chưa đặt được địa chỉ mặc định. Vui lòng thử lại.',
          icon: Icons.error_outline_rounded,
          iconColor: KonniColors.danger,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busyAddressId = null;
          _busyAction = null;
        });
      }
    }
  }

  Future<void> _delete(Json addr) async {
    final id = str(addr['id']).trim();
    if (id.isEmpty || _busyAddressId != null) return;
    final recipient = str(addr['recipientName']).trim();
    final phone = _formatAddressPhone(str(addr['recipientPhone']));
    final fullAddress = _formatFullAddress(addr);
    final summaryParts = [
      if (recipient.isNotEmpty) recipient,
      if (phone.isNotEmpty) phone,
    ].join(' · ');

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        actionsOverflowButtonSpacing: 8,
        backgroundColor: KonniColors.canvas,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KonniRadius.card + 4),
        ),
        title: const Text(
          'Xóa địa chỉ này?',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: KonniColors.ink,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (summaryParts.isNotEmpty) ...[
              Text(
                summaryParts,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: KonniColors.ink,
                  height: 1.4,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 4),
            ],
            if (fullAddress.isNotEmpty)
              Text(
                fullAddress,
                style: const TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: KonniColors.inkSecondary,
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            style: TextButton.styleFrom(
              foregroundColor: KonniColors.inkSecondary,
              minimumSize: const Size(72, 44),
              visualDensity: VisualDensity.standard,
              shape: const StadiumBorder(),
            ),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const Key('address-confirm-delete-btn'),
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: KonniColors.brand,
              foregroundColor: Colors.white,
              minimumSize: const Size(88, 44),
              visualDensity: VisualDensity.standard,
              shape: const StadiumBorder(),
            ),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (ok != true ||
        !mounted ||
        !widget.shop.isMemberSignedIn ||
        _busyAddressId != null) {
      return;
    }

    setState(() {
      _busyAddressId = id;
      _busyAction = 'delete';
    });
    try {
      await widget.shop.deleteMemberAddress(id);
      if (mounted) {
        HapticFeedback.lightImpact();
        showAppToast(
          context,
          message: 'Đã xóa địa chỉ giao hàng',
          icon: Icons.delete_outline_rounded,
          iconColor: KonniColors.inkSubtle,
        );
      }
    } on ApiError catch (err) {
      if (!mounted) return;
      if (_isSessionExpiredAddressError(err)) {
        _handleSessionExpired();
        return;
      }
      showAppToast(
        context,
        message: err.message,
        icon: Icons.error_outline_rounded,
        iconColor: KonniColors.danger,
      );
    } catch (_) {
      if (mounted) {
        showAppToast(
          context,
          message: 'Chưa xóa được địa chỉ. Vui lòng thử lại.',
          icon: Icons.error_outline_rounded,
          iconColor: KonniColors.danger,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busyAddressId = null;
          _busyAction = null;
        });
      }
    }
  }

  List<Json> _sortedAddresses(List<Json> raw) {
    final defaults = <Json>[];
    final others = <Json>[];
    for (final addr in raw) {
      if (addr['isDefault'] == true) {
        defaults.add(addr);
      } else {
        others.add(addr);
      }
    }
    return [...defaults, ...others];
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.shop,
      builder: (context, _) {
        final signedIn = widget.shop.isMemberSignedIn;
        final addresses = _sortedAddresses(widget.shop.memberAddresses);
        final canPop = ModalRoute.of(context)?.canPop == true;
        final hasDefault = addresses.any((a) => a['isDefault'] == true);

        return Scaffold(
          backgroundColor: KonniColors.canvas,
          appBar: AppBar(
            backgroundColor: KonniColors.canvas,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            titleSpacing: canPop ? 4 : 16,
            title: const Text(
              'Sổ địa chỉ',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: KonniColors.ink,
                letterSpacing: -0.25,
              ),
            ),
          ),
          body: !signedIn
              ? _guestAddressView(context)
              : RefreshIndicator(
                  color: KonniColors.brand,
                  onRefresh: _load,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: _loading && addresses.isEmpty
                          ? const _AddressBookSkeleton()
                          : ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                              children: [
                                if (_loading && addresses.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: Center(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: KonniColors.surfaceMuted,
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            SizedBox(
                                              width: 13,
                                              height: 13,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 1.8,
                                                color: KonniColors.brand,
                                              ),
                                            ),
                                            SizedBox(width: 8),
                                            Flexible(
                                              child: Text(
                                                'Đang cập nhật…',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w500,
                                                  color:
                                                      KonniColors.inkSecondary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                if (_error != null && addresses.isEmpty)
                                  _buildLoadError()
                                else if (_error != null && addresses.isNotEmpty)
                                  _buildInlineErrorBanner(),
                                if (!_loading &&
                                    _error == null &&
                                    addresses.isEmpty)
                                  _buildEmptyState()
                                else if (addresses.isNotEmpty) ...[
                                  KonniStaggerIn(
                                    index: 0,
                                    child: Padding(
                                      padding: const EdgeInsets.only(
                                        left: 2,
                                        right: 2,
                                        bottom: 12,
                                      ),
                                      child: Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        alignment: WrapAlignment.spaceBetween,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            '${addresses.length} địa chỉ đã lưu',
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: KonniColors.ink,
                                              fontFeatures: [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                          Text(
                                            hasDefault
                                                ? 'Địa chỉ mặc định tự điền khi đặt'
                                                : 'Chưa chọn địa chỉ mặc định',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              color: KonniColors.inkMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  for (var i = 0; i < addresses.length; i++)
                                    KonniStaggerIn(
                                      key: ValueKey(
                                        'addr-stagger-${str(addresses[i]['id']).isEmpty ? i : str(addresses[i]['id'])}',
                                      ),
                                      index: i + 1,
                                      child: _addressRow(addresses[i]),
                                    ),
                                ],
                              ],
                            ),
                    ),
                  ),
                ),
          bottomNavigationBar: signedIn ? _buildBottomCta() : null,
        );
      },
    );
  }

  Widget _buildBottomCta() {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: KonniColors.canvas,
        boxShadow: [
          BoxShadow(
            color: Color(0x0c111827),
            blurRadius: 14,
            offset: Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: KonniSpringTap(
                child: FilledButton.icon(
                  key: const Key('member-add-address-btn'),
                  onPressed: () => _openEditor(),
                  icon: const Icon(Icons.add_rounded, size: 20),
                  style: FilledButton.styleFrom(
                    elevation: 0,
                    backgroundColor: KonniColors.brand,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 50),
                    visualDensity: VisualDensity.standard,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  label: const Text('Thêm địa chỉ mới'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInlineErrorBanner() {
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const Key('address-error-banner'),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        decoration: BoxDecoration(
          color: KonniColors.dangerSoft,
          borderRadius: BorderRadius.circular(14),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(14);
            final stackAction = constraints.maxWidth < 300 || textScale > 18;
            final retryButton = TextButton(
              key: const Key('address-retry-btn'),
              onPressed: _loading ? null : _load,
              style: TextButton.styleFrom(
                foregroundColor: KonniColors.brand,
                minimumSize: const Size(48, 44),
                visualDensity: VisualDensity.standard,
                shape: const StadiumBorder(),
              ),
              child: const Text(
                'Thử lại',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            );
            final messageRow = Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    _errorIsOffline
                        ? Icons.wifi_off_rounded
                        : Icons.error_outline_rounded,
                    size: 18,
                    color: KonniColors.danger,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      fontSize: 13,
                      color: KonniColors.ink,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            );

            if (stackAction) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  messageRow,
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: retryButton,
                  ),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: messageRow),
                const SizedBox(width: 4),
                retryButton,
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildLoadError() {
    return Semantics(
      liveRegion: true,
      child: KonniStaggerIn(
        index: 0,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 48, 16, 36),
          child: Column(
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: const BoxDecoration(
                  color: KonniColors.surfaceMuted,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _errorIsOffline
                      ? Icons.wifi_off_rounded
                      : Icons.cloud_off_rounded,
                  size: 30,
                  color: KonniColors.inkMuted,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                _errorIsOffline
                    ? 'Không có kết nối mạng'
                    : 'Chưa tải được sổ địa chỉ',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: KonniColors.ink,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: KonniColors.inkMuted,
                    height: 1.45,
                  ),
                ),
              ),
              const SizedBox(height: 22),
              KonniSpringTap(
                child: FilledButton(
                  key: const Key('address-retry-btn'),
                  onPressed: _loading ? null : _load,
                  style: FilledButton.styleFrom(
                    elevation: 0,
                    backgroundColor: KonniColors.brand,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(164, 48),
                    visualDensity: VisualDensity.standard,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('Thử lại'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return KonniStaggerIn(
      index: 0,
      child: Padding(
        key: const Key('address-empty-state'),
        padding: const EdgeInsets.fromLTRB(16, 56, 16, 36),
        child: Column(
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: KonniColors.brandSoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.location_on_outlined,
                size: 32,
                color: KonniColors.brand,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Chưa có địa chỉ đã lưu',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: KonniColors.ink,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 290),
              child: const Text(
                'Thêm địa chỉ nhà riêng hoặc công ty để tự điền nhanh khi đặt hàng.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  color: KonniColors.inkMuted,
                  height: 1.45,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _guestAddressView(BuildContext context) {
    final zones = (widget.shop.catalog?.deliveryZones ?? const <Json>[])
        .where((z) => z['active'] != false)
        .toList();
    final currentId = str(widget.shop.deliveryPreference?['id']);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            KonniStaggerIn(
              index: 0,
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: KonniColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: const BoxDecoration(
                        color: KonniColors.brandSoft,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.location_on_outlined,
                        size: 26,
                        color: KonniColors.brand,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Lưu nhiều địa chỉ giao hàng',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: KonniColors.ink,
                        letterSpacing: -0.2,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Đăng nhập số điện thoại để lưu địa chỉ nhà riêng, công ty và tự điền khi thanh toán.',
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.45,
                        color: KonniColors.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: 18),
                    KonniSpringTap(
                      child: FilledButton(
                        key: const Key('address-guest-login-btn'),
                        onPressed: () async {
                          final ok =
                              await showPhoneAuthSheet(context, widget.shop);
                          if (ok && mounted) await _load();
                        },
                        style: FilledButton.styleFrom(
                          elevation: 0,
                          backgroundColor: KonniColors.brand,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(double.infinity, 48),
                          visualDensity: VisualDensity.standard,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                          shape: const StadiumBorder(),
                          textStyle: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: const Text('Đăng nhập bằng SĐT'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (zones.isNotEmpty) ...[
              const SizedBox(height: 24),
              KonniStaggerIn(
                index: 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(left: 4, bottom: 10),
                      child: Text(
                        'Khu vực giao hàng nội khu',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: KonniColors.ink,
                        ),
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: KonniColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Column(
                          children: [
                            for (var i = 0; i < zones.length; i++) ...[
                              if (i > 0)
                                Divider(
                                  height: 1,
                                  indent: 16,
                                  endIndent: 16,
                                  color: KonniColors.border
                                      .withValues(alpha: 0.7),
                                ),
                              _zoneTile(
                                context,
                                zones[i],
                                str(zones[i]['id']) == currentId,
                              ),
                            ],
                          ],
                        ),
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
  }

  Widget _zoneTile(BuildContext context, Json zone, bool selected) {
    final fee = zone['fee_vnd'] is num
        ? (zone['fee_vnd'] as num).toInt()
        : (zone['base_fee_vnd'] is num
            ? (zone['base_fee_vnd'] as num).toInt()
            : null);
    final freeAt = zone['free_shipping_threshold_vnd'] is num
        ? (zone['free_shipping_threshold_vnd'] as num).toInt()
        : (zone['free_ship_threshold_vnd'] is num
            ? (zone['free_ship_threshold_vnd'] as num).toInt()
            : null);
    final eta = str(zone['eta_text']).trim();
    final parts = <String>[
      if (fee != null) fee == 0 ? 'Miễn phí giao' : 'Phí ${vnd(fee)}',
      if (freeAt != null && freeAt > 0) 'Freeship từ ${vnd(freeAt)}',
      if (eta.isNotEmpty) eta,
    ];
    final zoneName = str(zone['name']);
    return Semantics(
      button: true,
      selected: selected,
      label: parts.isEmpty ? zoneName : '$zoneName, ${parts.join(', ')}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('address-zone-${str(zone['id'])}'),
          onTap: () async {
            HapticFeedback.selectionClick();
            try {
              await widget.shop.selectDeliveryArea(zone);
              if (context.mounted) {
                showAppToast(
                  context,
                  message: 'Đã chọn khu vực: $zoneName',
                  icon: Icons.check_circle_rounded,
                  iconColor: KonniColors.success,
                );
              }
            } on ApiError catch (err) {
              if (context.mounted) {
                showAppToast(
                  context,
                  message: err.message,
                  icon: Icons.error_outline_rounded,
                  iconColor: KonniColors.danger,
                );
              }
            } catch (_) {
              if (context.mounted) {
                showAppToast(
                  context,
                  message: 'Chưa lưu được khu vực. Vui lòng thử lại.',
                  icon: Icons.error_outline_rounded,
                  iconColor: KonniColors.danger,
                );
              }
            }
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          zoneName,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected
                                ? KonniColors.brand
                                : KonniColors.ink,
                            height: 1.35,
                          ),
                        ),
                        if (parts.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            parts.join(' · '),
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: KonniColors.inkMuted,
                              height: 1.35,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: selected
                        ? KonniColors.brand
                        : KonniColors.borderStrong,
                    size: 21,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _addressRow(Json addr) {
    final id = str(addr['id']).trim();
    final isDefault = addr['isDefault'] == true;
    final isCardBusy = id.isNotEmpty && _busyAddressId == id;
    final isAnyBusy = _busyAddressId != null;
    final label =
        str(addr['label']).trim().isEmpty ? 'Nhà riêng' : str(addr['label']).trim();
    final recipient = str(addr['recipientName']).trim();
    final formattedPhone = _formatAddressPhone(str(addr['recipientPhone']));
    final fullAddress = _formatFullAddress(addr);
    final note = str(addr['deliveryNote']).trim();

    final semanticsParts = <String>[
      if (isDefault) 'Địa chỉ mặc định',
      label,
      if (recipient.isNotEmpty) recipient,
      if (formattedPhone.isNotEmpty) formattedPhone,
      if (fullAddress.isNotEmpty) fullAddress,
    ];

    final canMutate = !isAnyBusy && id.isNotEmpty;

    final defaultButton = !isDefault
        ? TextButton.icon(
            key: id.isNotEmpty ? Key('address-set-default-$id') : null,
            onPressed: canMutate ? () => _setDefault(addr) : null,
            style: TextButton.styleFrom(
              foregroundColor: KonniColors.brand,
              backgroundColor: KonniColors.brandSoft,
              disabledForegroundColor: KonniColors.inkSubtle,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              minimumSize: const Size(48, 44),
              visualDensity: VisualDensity.standard,
              shape: const StadiumBorder(),
            ),
            icon: isCardBusy && _busyAction == 'default'
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: KonniColors.brand,
                    ),
                  )
                : const Icon(Icons.check_circle_outline_rounded, size: 16),
            label: const Text(
              'Đặt mặc định',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          )
        : null;

    final editButton = Semantics(
      label: recipient.isNotEmpty ? 'Sửa địa chỉ của $recipient' : 'Sửa địa chỉ',
      button: true,
      enabled: canMutate,
      excludeSemantics: true,
      child: TextButton.icon(
        key: id.isNotEmpty ? Key('address-edit-$id') : null,
        onPressed: canMutate ? () => _openEditor(existing: addr) : null,
        style: TextButton.styleFrom(
          foregroundColor: KonniColors.ink,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          minimumSize: const Size(48, 44),
          visualDensity: VisualDensity.standard,
          shape: const StadiumBorder(),
        ),
        icon: const Icon(Icons.edit_outlined, size: 16),
        label: const Text(
          'Sửa',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
    );

    final deleteButton = Semantics(
      label: recipient.isNotEmpty ? 'Xóa địa chỉ của $recipient' : 'Xóa địa chỉ',
      button: true,
      enabled: canMutate,
      excludeSemantics: true,
      child: TextButton.icon(
        key: id.isNotEmpty ? Key('address-delete-$id') : null,
        onPressed: canMutate ? () => _delete(addr) : null,
        style: TextButton.styleFrom(
          foregroundColor: KonniColors.inkMuted,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          minimumSize: const Size(48, 44),
          visualDensity: VisualDensity.standard,
          shape: const StadiumBorder(),
        ),
        icon: isCardBusy && _busyAction == 'delete'
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 1.8,
                  color: KonniColors.inkMuted,
                ),
              )
            : const Icon(Icons.delete_outline_rounded, size: 16),
        label: const Text(
          'Xóa',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        ),
      ),
    );

    return Container(
      key: id.isNotEmpty ? Key('address-card-$id') : null,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
      decoration: BoxDecoration(
        color: isDefault ? KonniColors.canvas : KonniColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(18),
        border: isDefault
            ? Border.all(
                color: KonniColors.brand.withValues(alpha: 0.34),
                width: 1.2,
              )
            : null,
        boxShadow: isDefault
            ? const [
                BoxShadow(
                  color: Color(0x0b111827),
                  blurRadius: 16,
                  offset: Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            container: true,
            label: semanticsParts.join(', '),
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: isDefault
                              ? KonniColors.brandSoft
                              : const Color(0xffeceef2),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _addressLabelIcon(label),
                          size: 19,
                          color: isDefault
                              ? KonniColors.brand
                              : KonniColors.inkSecondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (recipient.isNotEmpty)
                                  Text(
                                    recipient,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: KonniColors.ink,
                                      height: 1.3,
                                    ),
                                  ),
                                if (isDefault)
                                  Container(
                                    key: id.isNotEmpty
                                        ? Key('address-default-badge-$id')
                                        : null,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: KonniColors.brand,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.check_rounded,
                                          size: 12,
                                          color: Colors.white,
                                        ),
                                        SizedBox(width: 3),
                                        Flexible(
                                          child: Text(
                                            'Mặc định',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                              height: 1.15,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (formattedPhone.isNotEmpty)
                                  Text(
                                    formattedPhone,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w500,
                                      color: KonniColors.inkSecondary,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                      height: 1.35,
                                    ),
                                  ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDefault
                                        ? KonniColors.surfaceMuted
                                        : const Color(0xffeceef2),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    label,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: KonniColors.inkSecondary,
                                      height: 1.25,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (fullAddress.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      fullAddress,
                      style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.45,
                        color: KonniColors.inkSecondary,
                      ),
                    ),
                  ],
                  if (note.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: Icon(
                            Icons.sticky_note_2_outlined,
                            size: 14,
                            color: KonniColors.inkMuted,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            note,
                            style: const TextStyle(
                              fontSize: 12.5,
                              height: 1.4,
                              color: KonniColors.inkMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Divider(
            height: 1,
            color: KonniColors.border.withValues(alpha: 0.65),
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: defaultButton != null
                  ? WrapAlignment.spaceBetween
                  : WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (defaultButton != null) defaultButton,
                Wrap(
                  spacing: 2,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    editButton,
                    deleteButton,
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AddressBookSkeleton extends StatelessWidget {
  const _AddressBookSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget bar(double width, double height, {double radius = 6}) =>
        KonniSkeletonBox(
          width: width,
          height: height,
          borderRadius: BorderRadius.circular(radius),
        );

    return Semantics(
      label: 'Đang tải sổ địa chỉ',
      child: ExcludeSemantics(
        child: KonniShimmer(
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            children: [
              Align(alignment: Alignment.centerLeft, child: bar(132, 14)),
              const SizedBox(height: 14),
              for (var i = 0; i < 3; i++) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: KonniColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const KonniSkeletonBox(
                            width: 38,
                            height: 38,
                            shape: BoxShape.circle,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                bar(136, 15),
                                const SizedBox(height: 7),
                                bar(98, 12),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      bar(double.infinity, 13),
                      const SizedBox(height: 7),
                      bar(196, 13),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          bar(104, 34, radius: 999),
                          Wrap(
                            spacing: 8,
                            children: [
                              bar(54, 34, radius: 999),
                              bar(54, 34, radius: 999),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class AddressEditorPage extends StatefulWidget {
  const AddressEditorPage({super.key, required this.shop, this.existing});
  final Shop shop;
  final Json? existing;

  @override
  State<AddressEditorPage> createState() => _AddressEditorPageState();
}

class _AddressEditorPageState extends State<AddressEditorPage> {
  static const _quickNotes = [
    'Gọi trước khi giao',
    'Giao giờ hành chính',
    'Để ở bảo vệ / lễ tân',
  ];

  late String _label;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _streetCtrl;
  late final TextEditingController _noteCtrl;
  Json? _administrative;
  String? _legacyAddressText;
  bool _isDefault = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _label = str(e?['label']).isEmpty ? 'Nhà riêng' : str(e?['label']);
    _nameCtrl = TextEditingController(
      text: str(e?['recipientName']).isNotEmpty
          ? str(e?['recipientName'])
          : str(widget.shop.memberCustomer?['fullName']),
    );
    _phoneCtrl = TextEditingController(
      text: str(e?['recipientPhone']).isNotEmpty
          ? str(e?['recipientPhone'])
          : str(widget.shop.memberCustomer?['phone']),
    );
    _streetCtrl = TextEditingController(text: str(e?['streetLine']));
    _noteCtrl = TextEditingController(text: str(e?['deliveryNote']));
    _isDefault = e?['isDefault'] == true || widget.shop.memberAddresses.isEmpty;

    if (e != null) {
      _resolveLegacyAddress(e);
    }
  }

  Future<void> _resolveLegacyAddress(Json existing) async {
    final oldProv = str(existing['provinceName']).trim();
    final oldWard = str(existing['wardName']).trim();
    final oldDistrict = str(existing['districtName']).trim();
    final legacyDisplay = [oldWard, oldDistrict, oldProv]
        .where((s) => s.isNotEmpty)
        .join(', ');
    final cachedDir = VietnamAddressDirectory.cached;
    if (cachedDir != null) {
      final matched = cachedDir.findByNames(oldProv, oldWard);
      if (matched != null && matched['wardCode'] != null) {
        _administrative = matched;
        _legacyAddressText = null;
      } else {
        _administrative = matched;
        _legacyAddressText = legacyDisplay.isNotEmpty ? legacyDisplay : null;
      }
      return;
    }
    try {
      final dir = await VietnamAddressDirectory.load();
      if (!mounted) return;
      final matched = dir.findByNames(oldProv, oldWard);
      setState(() {
        if (matched != null && matched['wardCode'] != null) {
          _administrative = matched;
          _legacyAddressText = null;
        } else {
          _administrative = matched;
          _legacyAddressText = legacyDisplay.isNotEmpty ? legacyDisplay : null;
        }
      });
    } catch (_) {
      if (mounted && legacyDisplay.isNotEmpty) {
        setState(() => _legacyAddressText = legacyDisplay);
      }
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _streetCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  static String _normalizeVnPhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'[\s().-]'), '');
    if (RegExp(r'^\+84[35789]\d{8}$').hasMatch(digits)) {
      return '0${digits.substring(3)}';
    }
    if (RegExp(r'^84[35789]\d{8}$').hasMatch(digits)) {
      return '0${digits.substring(2)}';
    }
    return digits;
  }

  InputDecoration _fieldDecor({
    required String hintText,
    required IconData icon,
    TextEditingController? clearCtrl,
  }) =>
      InputDecoration(
        hintText: hintText,
        hintStyle:
            const TextStyle(fontSize: 13.5, color: KonniColors.inkSubtle),
        prefixIcon: Icon(icon, size: 19, color: KonniColors.inkMuted),
        suffixIcon: clearCtrl == null || clearCtrl.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Xóa',
                constraints:
                    const BoxConstraints(minWidth: 44, minHeight: 44),
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          clearCtrl.clear();
                          _error = null;
                        }),
                icon: const Icon(Icons.close_rounded,
                    size: 18, color: _subText),
              ),
        filled: true,
        fillColor: KonniColors.surfaceStage,
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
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
      );

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final phone = _normalizeVnPhone(_phoneCtrl.text);
    final provinceName = str(_administrative?['provinceName']).trim();
    final wardName = str(_administrative?['wardName']).trim();
    final street = _streetCtrl.text.trim();

    if (name.isEmpty) {
      setState(() => _error = 'Vui lòng nhập họ và tên người nhận.');
      return;
    }
    if (!RegExp(r'^0[35789]\d{8}$').hasMatch(phone)) {
      setState(() =>
          _error = 'Số điện thoại nhận hàng cần đủ 10 chữ số hợp lệ.');
      return;
    }
    if (provinceName.isEmpty || wardName.isEmpty) {
      setState(() =>
          _error = 'Vui lòng chọn đầy đủ Tỉnh / Thành phố và Phường / Xã.');
      return;
    }
    if (street.isEmpty) {
      setState(() => _error = 'Vui lòng nhập số nhà, tên đường.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final zones = widget.shop.catalog?.deliveryZones ?? const <Json>[];
      final matchedZone = resolveDeliveryZoneForAddress(
        zones,
        provinceName: provinceName,
        wardName: wardName,
        storeAddress: widget.shop.catalog?.storeAddress ?? '',
      );
      await widget.shop.saveMemberAddress(
        {
          'label': _label,
          'recipientName': name,
          'recipientPhone': phone,
          'streetLine': street,
          'wardName': wardName,
          'districtName': '',
          'provinceName': provinceName,
          if (matchedZone != null && str(matchedZone['id']).isNotEmpty)
            'deliveryZoneId': str(matchedZone['id']),
          'deliveryNote': _noteCtrl.text.trim(),
          'isDefault': _isDefault,
        },
        id: widget.existing == null ? null : str(widget.existing!['id']),
      );
      if (mounted) Navigator.pop(context, true);
    } on ApiError catch (err) {
      if (mounted) setState(() => _error = err.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Chưa lưu được địa chỉ.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmDelete() async {
    final existing = widget.existing;
    if (existing == null || _busy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa địa chỉ này?'),
        content: Text(
          '${str(existing['recipientName'])} · ${str(existing['streetLine'])}',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: brand),
              child: const Text('Xóa')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.shop.deleteMemberAddress(str(existing['id']));
      if (mounted) Navigator.pop(context, false);
    } on ApiError catch (err) {
      if (mounted) setState(() => _error = err.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview =
        composeAdministrativeAddress(_streetCtrl.text, _administrative);
    return Scaffold(
      backgroundColor: KonniColors.surfaceStage,
      appBar: AppBar(
        title: Text(
          widget.existing == null ? 'Thêm địa chỉ mới' : 'Sửa địa chỉ',
          style: const TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
            color: KonniColors.ink,
          ),
        ),
        backgroundColor: Colors.white,
        foregroundColor: KonniColors.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: KonniColors.border),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          _sectionCard(
            title: 'Thông tin người nhận',
            children: [
              _labeledField(
                label: 'Họ và tên người nhận',
                field: TextField(
                  key: const Key('addr-recipient-name'),
                  controller: _nameCtrl,
                  onChanged: (_) => setState(() => _error = null),
                  decoration: _fieldDecor(
                    hintText: 'Nhập họ và tên người nhận',
                    icon: Icons.person_outline_rounded,
                    clearCtrl: _nameCtrl,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _labeledField(
                label: 'Số điện thoại nhận hàng',
                field: TextField(
                  key: const Key('addr-recipient-phone'),
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  onChanged: (_) => setState(() => _error = null),
                  decoration: _fieldDecor(
                    hintText: '0906 500 104',
                    icon: Icons.phone_outlined,
                    clearCtrl: _phoneCtrl,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _sectionCard(
            title: 'Địa chỉ giao hàng',
            children: [
              if (_legacyAddressText != null) ...[
                Container(
                  key: const Key('addr-legacy-reference'),
                  padding: const EdgeInsets.all(11),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: KonniColors.surfaceStage,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: KonniColors.borderStrong),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(Icons.info_outline_rounded,
                            size: 16, color: KonniColors.inkSecondary),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Địa chỉ cũ đã lưu: $_legacyAddressText. Vui lòng chọn lại Tỉnh / Thành phố và Phường / Xã bên dưới để chuẩn hóa.',
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: _subText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              VietnamAddressFields(
                value: _administrative,
                enabled: !_busy,
                onChanged: (val) => setState(() {
                  _administrative = val;
                  if (val != null && val['wardCode'] != null) {
                    _legacyAddressText = null;
                  }
                  _error = null;
                }),
              ),
              const SizedBox(height: 12),
              _labeledField(
                label: 'Số nhà, tên đường',
                field: TextField(
                  key: const Key('addr-street-line'),
                  controller: _streetCtrl,
                  onChanged: (_) => setState(() => _error = null),
                  decoration: _fieldDecor(
                    hintText: 'Số nhà, ngõ/hẻm, tên đường, tòa nhà...',
                    icon: Icons.home_outlined,
                    clearCtrl: _streetCtrl,
                  ),
                ),
              ),
              if (preview.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                  decoration: BoxDecoration(
                    color: KonniColors.surfaceStage,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: KonniColors.border),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(Icons.location_on_outlined,
                            size: 15, color: KonniColors.inkSecondary),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          preview,
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.35,
                            fontWeight: FontWeight.w600,
                            color: _charcoal,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          _sectionCard(
            title: 'Loại địa chỉ & ghi chú',
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final lbl in const ['Nhà riêng', 'Công ty', 'Khác'])
                    ChoiceChip(
                      label: Text(lbl),
                      selected: _label == lbl,
                      showCheckmark: false,
                      backgroundColor: KonniColors.surfaceStage,
                      selectedColor: KonniColors.brandSoft,
                      side: BorderSide(
                        color: _label == lbl
                            ? KonniColors.brand
                            : KonniColors.border,
                      ),
                      shape: const StadiumBorder(),
                      labelStyle: TextStyle(
                        fontSize: 12.5,
                        color: _label == lbl ? KonniColors.brand : _charcoal,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected:
                          _busy ? null : (_) => setState(() => _label = lbl),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              _labeledField(
                label: 'Ghi chú giao hàng (không bắt buộc)',
                field: TextField(
                  controller: _noteCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: _fieldDecor(
                    hintText: 'VD: Gọi trước khi giao…',
                    icon: Icons.edit_note_rounded,
                    clearCtrl: _noteCtrl,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final q in _quickNotes)
                    ActionChip(
                      backgroundColor: KonniColors.surfaceMuted,
                      side: const BorderSide(color: KonniColors.border),
                      label: Text(
                        q,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: KonniColors.inkSecondary,
                        ),
                      ),
                      onPressed: _busy
                          ? null
                          : () => setState(() => _noteCtrl.text = q),
                    ),
                ],
              ),
              const Divider(height: 20, color: KonniColors.border),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeColor: KonniColors.brand,
                value: _isDefault,
                onChanged: _busy ? null : (v) => setState(() => _isDefault = v),
                title: const Text(
                  'Đặt làm địa chỉ mặc định',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: _charcoal,
                  ),
                ),
              ),
            ],
          ),
          if (widget.existing != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : _confirmDelete,
              style: OutlinedButton.styleFrom(
                foregroundColor: KonniColors.danger,
                backgroundColor: Colors.white,
                side: const BorderSide(color: KonniColors.dangerBorder),
                minimumSize: const Size(double.infinity, 46),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Xóa địa chỉ này',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: KonniColors.border)),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null) ...[
                  Container(
                    key: const Key('addr-error-banner'),
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: KonniColors.dangerSoft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: KonniColors.dangerBorder),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 1),
                          child: Icon(Icons.error_outline_rounded,
                              size: 17, color: KonniColors.danger),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: KonniColors.danger,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                FilledButton(
                  key: const Key('addr-save-btn'),
                  onPressed: _busy ? null : _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: KonniColors.brand,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    minimumSize: const Size(double.infinity, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    _busy ? 'Đang lưu…' : 'Lưu địa chỉ',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionCard({required String title, required List<Widget> children}) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: KonniColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: _charcoal,
              ),
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}

class LoyaltyPage extends StatefulWidget {
  const LoyaltyPage({super.key, required this.shop});
  final Shop shop;

  @override
  State<LoyaltyPage> createState() => _LoyaltyPageState();
}

class _LoyaltyPageState extends State<LoyaltyPage> {
  String? _redeemingId;
  int _redeemBurstSeq = 0;

  Shop get shop => widget.shop;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: shop,
      builder: (context, _) {
        final signedIn = shop.isMemberSignedIn;
        final loyalty = shop.memberLoyalty ?? const <String, dynamic>{};
        final policy = shop.memberLoyaltyPolicy;
        final rewardCatalog = shop.memberRewardCatalog;
        final redeemedVouchers = shop.memberRedeemedVouchers;
        final points = loyalty['pointsBalance'] is int
            ? loyalty['pointsBalance'] as int
            : 0;
        final pointVal = shop.memberPointValueVnd;
        final lifetimeSpent = loyalty['lifetimeSpentVnd'] is num
            ? (loyalty['lifetimeSpentVnd'] as num).toInt()
            : 0;
        final tier = object(loyalty['tier']);
        final nextTier =
            loyalty['nextTier'] is Map ? object(loyalty['nextTier']) : null;
        final ledger = rows(loyalty['ledger']);
        final tierName =
            str(tier['name']).isEmpty ? 'Thành viên' : str(tier['name']);
        final bonusRate = tier['bonusRate'] is num
            ? (tier['bonusRate'] as num).toDouble()
            : 1.0;

        final nextMinSpend = nextTier != null && nextTier['minSpend'] is num
            ? (nextTier['minSpend'] as num).toInt()
            : 0;
        final progress = nextMinSpend > 0
            ? (lifetimeSpent / nextMinSpend).clamp(0.0, 1.0)
            : 1.0;

        return Scaffold(
          backgroundColor: KonniColors.canvas,
          appBar: AppBar(
            title: const Text(
              'Điểm thành viên',
              style: TextStyle(
                fontSize: 17.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
                color: KonniColors.ink,
              ),
            ),
            backgroundColor: KonniColors.canvas,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            foregroundColor: KonniColors.ink,
          ),
          body: !signedIn
              ? Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: _guestLoyaltyView(context, pointVal, policy),
                  ),
                )
              : DuoConfettiBurst(
                  trigger: _redeemBurstSeq,
                  child: RefreshIndicator(
                    color: KonniColors.brand,
                    onRefresh: () => shop.refreshMember(),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 600),
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                          children: [
                            Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    KonniColors.brandHero,
                                    KonniColors.brand,
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius:
                                    BorderRadius.circular(KonniRadius.banner),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x248b0d22),
                                    blurRadius: 18,
                                    offset: Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: double.infinity,
                                    child: Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      runAlignment: WrapAlignment.center,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0x2bffffff),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons
                                                    .workspace_premium_outlined,
                                                size: 15,
                                                color: Colors.white,
                                              ),
                                              const SizedBox(width: 5),
                                              Flexible(
                                                child: Text(
                                                  tierName.toUpperCase(),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    letterSpacing: 0.6,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0x2bffffff),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            'Hệ số ×${bonusRate.toStringAsFixed(1)}',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                              fontFeatures: [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    '$points điểm',
                                    style: const TextStyle(
                                      fontSize: 32,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.5,
                                      color: Colors.white,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Tương đương ${vnd(points * pointVal)} khi đổi tại bước thanh toán',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      height: 1.4,
                                      color:
                                          Colors.white.withValues(alpha: 0.90),
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  DuoXpProgressBar(
                                    value: progress,
                                    height: 8,
                                    fillColor: Colors.white,
                                    trackColor: Colors.white24,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    nextTier != null
                                        ? 'Đã chi tiêu ${vnd(lifetimeSpent)} · Còn ${vnd((nextMinSpend - lifetimeSpent).clamp(0, nextMinSpend))} để đạt ${str(nextTier['name'])}'
                                        : 'Bạn đang ở hạng cao nhất (${vnd(lifetimeSpent)})',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      height: 1.4,
                                      fontWeight: FontWeight.w500,
                                      color: Colors.white,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            Semantics(
                              button: true,
                              child: Material(
                                color: KonniColors.surfaceMuted,
                                shape: const StadiumBorder(),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  customBorder: const StadiumBorder(),
                                  onTap: () => Navigator.of(context)
                                      .popUntil((route) => route.isFirst),
                                  child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(minHeight: 48),
                                    child: const Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 18,
                                        vertical: 12,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.shopping_bag_outlined,
                                            size: 18,
                                            color: KonniColors.brand,
                                          ),
                                          SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              'Mua sắm & dùng điểm ngay',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                                color: KonniColors.brand,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            if (rewardCatalog.isNotEmpty) ...[
                              _rewardVouchersSection(
                                context,
                                points,
                                rewardCatalog,
                              ),
                              const SizedBox(height: 16),
                            ],
                            if (redeemedVouchers.isNotEmpty) ...[
                              _myRedeemedVouchersSection(
                                context,
                                redeemedVouchers,
                              ),
                              const SizedBox(height: 16),
                            ],
                            Container(
                              decoration: BoxDecoration(
                                color: KonniColors.surfaceSubtle,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      16,
                                      16,
                                      10,
                                    ),
                                    child: SizedBox(
                                      width: double.infinity,
                                      child: Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        const Text(
                                          'Lịch sử điểm',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            color: KonniColors.ink,
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: KonniColors.surfaceMuted,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            '${ledger.length} giao dịch',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: KonniColors.inkSecondary,
                                              fontFeatures: [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    ),
                                  ),
                                  if (ledger.isEmpty)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        6,
                                        16,
                                        20,
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 40,
                                            height: 40,
                                            decoration: const BoxDecoration(
                                              color: KonniColors.surfaceMuted,
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(
                                              Icons.history_rounded,
                                              size: 20,
                                              color: KonniColors.inkMuted,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          const Expanded(
                                            child: Text(
                                              'Chưa có giao dịch điểm nào. Đặt hàng hoặc điểm danh để tích điểm ngay nhé.',
                                              style: TextStyle(
                                                fontSize: 13,
                                                height: 1.4,
                                                color: KonniColors.inkMuted,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  else
                                    for (var i = 0; i < ledger.length; i++) ...[
                                      if (i > 0)
                                        Divider(
                                          height: 1,
                                          indent: 66,
                                          endIndent: 16,
                                          color: KonniColors.border
                                              .withValues(alpha: 0.55),
                                        ),
                                      _ledgerRow(ledger[i]),
                                    ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            _tiersSection(currentTierName: tierName),
                            const SizedBox(height: 16),
                            _pointsGuideCard(pointVal, policy),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }

  Widget _guestLoyaltyView(BuildContext context, int pointVal, Json policy) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: KonniColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(KonniRadius.banner),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: KonniColors.brandSoft,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.workspace_premium_outlined,
                      size: 22,
                      color: KonniColors.brand,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'KONNI MEMBER',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: KonniColors.brand,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'Tặng +50 điểm khi đăng nhập lần đầu',
                style: TextStyle(
                  fontSize: 19,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: KonniColors.ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Quy đổi 1 điểm = ${vnd(pointVal)}, trừ trực tiếp vào đơn hàng tiếp theo.',
                style: const TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: KonniColors.inkSecondary,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () => showPhoneAuthSheet(context, shop),
                style: FilledButton.styleFrom(
                  elevation: 0,
                  backgroundColor: KonniColors.brand,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 48),
                  visualDensity: VisualDensity.standard,
                  shape: const StadiumBorder(),
                  textStyle: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('Đăng nhập bằng SĐT'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _tiersSection(),
        const SizedBox(height: 16),
        _pointsGuideCard(pointVal, policy),
      ],
    );
  }

  Widget _tiersSection({String? currentTierName}) {
    const tiers = [
      (
        'Thành viên',
        'Chi tiêu từ 0 ₫',
        'Tích điểm mọi đơn · Ưu đãi thành viên',
        '×1.0',
        KonniColors.brand,
        Color(0xfffff1f2),
      ),
      (
        'Hạng Bạc',
        'Chi tiêu từ 2.000.000 ₫',
        'Tích nhanh ×1.2 & ưu tiên quà sinh nhật',
        '×1.2',
        Color(0xff6b7280),
        Color(0xfff3f4f6),
      ),
      (
        'Hạng Vàng',
        'Chi tiêu từ 5.000.000 ₫',
        'Tích ×1.5 & voucher ưu đãi hàng tháng',
        '×1.5',
        Color(0xffb45309),
        Color(0xfffef3c7),
      ),
      (
        'Kim Cương',
        'Chi tiêu từ 15.000.000 ₫',
        'Đặc quyền ×2.0 & quà tri ân VIP Nhật Bản',
        '×2.0',
        Color(0xff1d4ed8),
        Color(0xffdbeafe),
      ),
    ];
    final normalizedCurrent = (currentTierName ?? '').trim().toLowerCase();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KonniColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Hạng thành viên & quyền lợi',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: KonniColors.ink,
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < tiers.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            Builder(builder: (_) {
              final tier = tiers[i];
              final isCurrent = normalizedCurrent.isNotEmpty &&
                  tier.$1.toLowerCase() == normalizedCurrent;
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  color: isCurrent ? KonniColors.brandSoft : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: isCurrent
                      ? Border.all(
                          color: KonniColors.brandBorder,
                          width: 1.2,
                        )
                      : null,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: isCurrent ? Colors.white : tier.$6,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.workspace_premium_outlined,
                        size: 18,
                        color: tier.$5,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                tier.$1,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: KonniColors.ink,
                                ),
                              ),
                              if (isCurrent)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: KonniColors.brand,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: const Text(
                                    'Hiện tại',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${tier.$2} · ${tier.$3}',
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.35,
                              color: KonniColors.inkMuted,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? Colors.white
                            : KonniColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        tier.$4,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: KonniColors.brand,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmAndRedeem(
      BuildContext context, Json item, int balance) async {
    final id = str(item['id']);
    final title = str(item['title']);
    final cost = item['pointsCost'] is int ? item['pointsCost'] as int : 0;
    if (id.isEmpty || cost <= 0 || _redeemingId != null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: KonniColors.canvas,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Xác nhận đổi Voucher',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Dùng $cost điểm thành viên để đổi "$title"?\nSố điểm còn lại sau khi đổi: ${balance - cost} điểm.',
          style: const TextStyle(
            fontSize: 13.5,
            height: 1.45,
            color: KonniColors.inkSecondary,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            style: TextButton.styleFrom(
              foregroundColor: KonniColors.inkSecondary,
              minimumSize: const Size(64, 44),
              visualDensity: VisualDensity.standard,
              shape: const StadiumBorder(),
            ),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              elevation: 0,
              backgroundColor: KonniColors.brand,
              foregroundColor: Colors.white,
              minimumSize: const Size(88, 44),
              visualDensity: VisualDensity.standard,
              shape: const StadiumBorder(),
              textStyle: const TextStyle(fontWeight: FontWeight.w700),
            ),
            child: const Text('Đổi ngay'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _redeemingId = id);
    try {
      final res = await shop.redeemPointsForVoucher(id);
      if (!mounted) return;
      setState(() => _redeemBurstSeq++);
      final voucher = object(res['voucher']);
      final code = str(voucher['code']);
      showAppToast(
        this.context,
        message: code.isNotEmpty
            ? 'Đổi thành công! Mã $code đã lưu vào ví ưu đãi.'
            : 'Đổi Voucher thành công!',
        icon: Icons.check_circle_rounded,
        iconColor: KonniColors.success,
      );
    } on ApiError catch (err) {
      if (!mounted) return;
      showAppToast(
        this.context,
        message: err.message,
        icon: Icons.info_outline_rounded,
        iconColor: KonniColors.brand,
      );
    } catch (_) {
      if (!mounted) return;
      showAppToast(
        this.context,
        message: 'Chưa đổi được Voucher lúc này. Vui lòng thử lại.',
        icon: Icons.info_outline_rounded,
        iconColor: KonniColors.brand,
      );
    } finally {
      if (mounted) setState(() => _redeemingId = null);
    }
  }

  Widget _rewardVouchersSection(
      BuildContext context, int balance, List<Json> catalog) {
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KonniColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (largeText) ...[
            const Row(
              children: [
                Icon(
                  Icons.card_giftcard_rounded,
                  size: 18,
                  color: KonniColors.brand,
                ),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Đổi điểm lấy Voucher',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: KonniColors.ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Hiện có $balance điểm',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: KonniColors.brand,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ] else
            Row(
              children: [
                const Icon(
                  Icons.card_giftcard_rounded,
                  size: 18,
                  color: KonniColors.brand,
                ),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'Đổi điểm lấy Voucher',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: KonniColors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Hiện có $balance điểm',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: KonniColors.brand,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          const SizedBox(height: 12),
          for (var i = 0; i < catalog.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            Builder(builder: (context) {
              final item = catalog[i];
              final id = str(item['id']);
              final cost =
                  item['pointsCost'] is int ? item['pointsCost'] as int : 0;
              final minSub =
                  item['minimum'] is int ? item['minimum'] as int : 0;
              final validDays =
                  item['validDays'] is int ? item['validDays'] as int : 30;
              final stockLimit = item['stockLimit'] is int
                  ? item['stockLimit'] as int
                  : null;
              final redeemedCount = item['redeemedCount'] is int
                  ? item['redeemedCount'] as int
                  : 0;
              final exhausted =
                  stockLimit != null && redeemedCount >= stockLimit;
              final enough = balance >= cost;
              final busy = _redeemingId == id;

              final costBadge = Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: KonniColors.brandSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$cost điểm',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: KonniColors.brand,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              );

              final redeemBtn = FilledButton(
                onPressed: (!enough || exhausted || _redeemingId != null)
                    ? null
                    : () => _confirmAndRedeem(context, item, balance),
                style: FilledButton.styleFrom(
                  elevation: 0,
                  backgroundColor: KonniColors.brand,
                  disabledBackgroundColor: KonniColors.surfaceMuted,
                  disabledForegroundColor: KonniColors.inkMuted,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  minimumSize: const Size(0, 44),
                  visualDensity: VisualDensity.standard,
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  busy
                      ? 'Đang đổi...'
                      : exhausted
                          ? 'Hết lượt'
                          : enough
                              ? 'Đổi ngay'
                              : 'Thiếu ${cost - balance}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              );

              final infoCol = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    str(item['title']),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: KonniColors.ink,
                    ),
                  ),
                  if (str(item['description']).isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      str(item['description']),
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: KonniColors.inkSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 5),
                  Text(
                    '${minSub > 0 ? 'Đơn từ ${vnd(minSub)}' : 'Áp dụng mọi đơn'} · HSD $validDays ngày',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: KonniColors.inkMuted,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              );

              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: largeText
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          infoCol,
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [costBadge, redeemBtn],
                          ),
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(child: infoCol),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              costBadge,
                              const SizedBox(height: 8),
                              redeemBtn,
                            ],
                          ),
                        ],
                      ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _myRedeemedVouchersSection(
      BuildContext context, List<Json> vouchers) {
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KonniColors.successSoft,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (largeText) ...[
            const Row(
              children: [
                Icon(
                  Icons.confirmation_number_outlined,
                  size: 18,
                  color: KonniColors.success,
                ),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Voucher đổi điểm của bạn',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: KonniColors.ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '${vouchers.length} mã',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: KonniColors.success,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ] else
            Row(
              children: [
                const Icon(
                  Icons.confirmation_number_outlined,
                  size: 18,
                  color: KonniColors.success,
                ),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'Voucher đổi điểm của bạn',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: KonniColors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${vouchers.length} mã',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: KonniColors.success,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 12),
          for (var i = 0; i < vouchers.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            Builder(builder: (context) {
              final v = vouchers[i];
              final code = str(v['code']);
              final minSub = v['minimum'] is int ? v['minimum'] as int : 0;
              final expDt = DateTime.tryParse(str(v['expiresAt']))
                  ?.toUtc()
                  .add(const Duration(hours: 7));
              final expStr = expDt == null
                  ? ''
                  : '${expDt.day.toString().padLeft(2, '0')}/${expDt.month.toString().padLeft(2, '0')}/${expDt.year}';

              final copyBtn = FilledButton.tonal(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: code));
                  showAppToast(
                    context,
                    message: 'Đã sao chép mã $code',
                    icon: Icons.copy_rounded,
                    iconColor: KonniColors.success,
                  );
                },
                style: FilledButton.styleFrom(
                  backgroundColor: KonniColors.successSoft,
                  foregroundColor: KonniColors.success,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  minimumSize: const Size(0, 44),
                  visualDensity: VisualDensity.standard,
                  shape: const StadiumBorder(),
                ),
                child: const Text(
                  'Sao chép',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              );

              final infoCol = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    str(v['title']),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: KonniColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$code · ${minSub > 0 ? 'Đơn từ ${vnd(minSub)}' : 'Mọi đơn'}${expStr.isNotEmpty ? ' · HSD $expStr' : ''}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: KonniColors.inkMuted,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              );

              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: largeText
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          infoCol,
                          const SizedBox(height: 8),
                          copyBtn,
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(child: infoCol),
                          const SizedBox(width: 8),
                          copyBtn,
                        ],
                      ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _pointsGuideCard(int pointVal, Json policy) {
    final earnOnline = policy['onlineEarnVndPerPoint'] is int
        ? policy['onlineEarnVndPerPoint'] as int
        : 10000;
    final maxPct = policy['maxRedeemPctOfSubtotal'] is int
        ? policy['maxRedeemPctOfSubtotal'] as int
        : 50;
    final minPts =
        policy['minRedeemPoints'] is int ? policy['minRedeemPoints'] as int : 1;
    final minOrder = policy['minOrderVndToRedeem'] is int
        ? policy['minOrderVndToRedeem'] as int
        : 0;
    final maxOrderVnd = policy['maxRedeemVndPerOrder'] is int
        ? policy['maxRedeemVndPerOrder'] as int
        : 0;
    final applyShip = policy['applyPointsToShipping'] == true;
    final redeemEnabled = policy['redeemEnabled'] != false;

    final bullets = [
      'Tích điểm đơn Online & tại quầy: mỗi ${vnd(earnOnline)} = 1 điểm (nhân hệ số hạng thành viên).',
      'Quy đổi 1 điểm = ${vnd(pointVal)}${redeemEnabled ? ', trừ tối đa $maxPct% tiền hàng' : ' (hiện tạm tắt đổi trực tiếp khi đặt hàng)'}${maxOrderVnd > 0 ? ' (tối đa ${vnd(maxOrderVnd)}/đơn)' : ''}${applyShip ? ' · bao gồm phí vận chuyển' : ' · không trừ phí vận chuyển'}.',
      if (minPts > 1 || minOrder > 0)
        'Điều kiện đổi trực tiếp: ${minPts > 1 ? 'từ $minPts điểm' : ''}${minPts > 1 && minOrder > 0 ? ' và ' : ''}${minOrder > 0 ? 'đơn từ ${vnd(minOrder)}' : ''}.',
      'Đổi điểm lấy Voucher cá nhân hoặc điểm danh mỗi ngày trong tab Tài khoản.',
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KonniColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: KonniColors.brand,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cách tích & đổi điểm',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: KonniColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final b in bullets)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '• ',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: KonniColors.brand,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      b,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.45,
                        color: KonniColors.inkSecondary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _formatLedgerTime(Object? raw) {
    final dt = DateTime.tryParse(str(raw))?.toUtc().add(const Duration(hours: 7));
    if (dt == null) return '';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  Widget _ledgerRow(Json entry) {
    final delta = entry['pointsDelta'] is int
        ? entry['pointsDelta'] as int
        : (entry['points_delta'] is int ? entry['points_delta'] as int : 0);
    final positive = delta >= 0;
    final reason = str(entry['reason']).isEmpty
        ? (positive ? 'Cộng điểm đơn hàng' : 'Đổi điểm thanh toán')
        : str(entry['reason']);
    final orderRef = str(entry['orderId']);
    final timeStr = _formatLedgerTime(entry['createdAt'] ?? entry['created_at']);
    final subParts = [
      if (orderRef.isNotEmpty) 'Đơn $orderRef',
      if (timeStr.isNotEmpty) timeStr,
    ];
    final deltaLabel = '${positive ? '+' : ''}$delta';
    return Semantics(
      container: true,
      label:
          '$reason, $deltaLabel điểm${subParts.isNotEmpty ? ', ${subParts.join(', ')}' : ''}',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Konni3dBadge(
                kind: positive ? KonniIconKind.coin : KonniIconKind.ticket,
                size: 40,
                radius: 12,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reason,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: KonniColors.ink,
                      ),
                    ),
                    if (subParts.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subParts.join(' · '),
                        style: const TextStyle(
                          fontSize: 12,
                          color: KonniColors.inkMuted,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                deltaLabel,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: positive ? KonniColors.success : KonniColors.brand,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _PromoFilter {
  all('Tất cả'),
  freeship('Freeship'),
  discount('Giảm tiền'),
  applied('Đang áp dụng');

  const _PromoFilter(this.label);
  final String label;
}

class _PromoMeta {
  const _PromoMeta({
    required this.raw,
    required this.code,
    required this.title,
    required this.description,
    required this.isFreeship,
    required this.isPercent,
    required this.percent,
    required this.fixedAmount,
    required this.minimum,
    required this.maximum,
    required this.benefitHeadline,
    required this.benefitSublabel,
    required this.expiresAt,
    required this.maxUses,
    required this.usedCount,
    required this.excludeDiscountedItems,
    required this.notStackableWithPoints,
    required this.hasScopeRestriction,
  });

  final Json raw;
  final String code;
  final String title;
  final String description;
  final bool isFreeship;
  final bool isPercent;
  final int percent;
  final int fixedAmount;
  final int minimum;
  final int maximum;
  final String benefitHeadline;
  final String benefitSublabel;
  final DateTime? expiresAt;
  final int? maxUses;
  final int usedCount;
  final bool excludeDiscountedItems;
  final bool notStackableWithPoints;
  final bool hasScopeRestriction;

  bool get isExpired =>
      expiresAt != null && expiresAt!.isBefore(DateTime.now());

  bool get isExhausted => maxUses != null && usedCount >= maxUses!;

  bool get isUnavailable => isExpired || isExhausted;

  int? get remainingUses {
    if (maxUses == null) return null;
    final left = maxUses! - usedCount;
    return left < 0 ? 0 : left;
  }

  static String _compactAmount(int value) {
    if (value >= 1000000) {
      final millions = value / 1000000;
      final label = millions == millions.roundToDouble()
          ? millions.round().toString()
          : millions.toStringAsFixed(1).replaceAll('.', ',');
      return '${label}TR';
    }
    if (value >= 1000) {
      final thousands = value / 1000;
      final label = thousands == thousands.roundToDouble()
          ? thousands.round().toString()
          : thousands.toStringAsFixed(1).replaceAll('.', ',');
      return '${label}K';
    }
    return '${value}đ';
  }

  static String _formatDay(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$d/$m/${date.year}';
  }

  String? expiryLabel(DateTime now) {
    final exp = expiresAt;
    if (exp == null) return null;
    final diff = exp.difference(now);
    if (diff.isNegative) {
      return 'Đã hết hạn (${_formatDay(exp)})';
    }
    if (diff.inHours < 24) {
      if (diff.inHours >= 1) {
        return 'Sắp hết hạn · Còn ${diff.inHours} giờ';
      }
      final mins = diff.inMinutes < 1 ? 1 : diff.inMinutes;
      return 'Sắp hết hạn · Còn $mins phút';
    }
    if (diff.inHours <= 72) {
      final days = (diff.inMinutes / (24 * 60)).ceil();
      return 'Còn $days ngày · HSD ${_formatDay(exp)}';
    }
    return 'HSD: ${_formatDay(exp)}';
  }

  bool get isExpiringSoon {
    final exp = expiresAt;
    if (exp == null) return false;
    final diff = exp.difference(DateTime.now());
    return !diff.isNegative && diff.inHours <= 72;
  }

  static bool _hasNonEmptyList(Object? value) =>
      value is List && value.any((e) => str(e).trim().isNotEmpty);

  factory _PromoMeta.fromJson(Json promo) {
    final code = str(promo['code']).trim().toUpperCase();
    final rawTitle = str(promo['title']).trim();
    final rawName = str(promo['name']).trim();
    final title = rawTitle.isNotEmpty
        ? rawTitle
        : (rawName.isNotEmpty ? rawName : 'Ưu đãi Konni Mart');
    final description = str(promo['description']).trim();

    final type = str(promo['type'] ?? promo['promo_type']).trim().toLowerCase();
    final titleLower = title.toLowerCase();

    final isExplicitPercent = type == 'percent' || type == 'percentage';
    final isExplicitFixed = type == 'fixed' || type == 'fixed_amount';
    final isExplicitFreeship = type == 'freeship' || type == 'free_shipping';
    final isFreeship = isExplicitFreeship ||
        (!isExplicitPercent &&
            !isExplicitFixed &&
            (titleLower.contains('freeship') ||
                titleLower.contains('miễn phí giao') ||
                titleLower.contains('miễn phí vận chuyển')));

    final percentPrimary = integer(promo['percent']);
    final percentAlt = integer(promo['percent_off']);
    final percent = percentPrimary > 0
        ? percentPrimary
        : (percentAlt > 0
            ? percentAlt
            : (isExplicitPercent
                ? integer(promo['value'] ??
                    promo['discount_value'] ??
                    promo['amount'] ??
                    promo['discount'])
                : 0));

    final fixedPrimary = integer(promo['fixedAmount']);
    final fixedAlt = integer(promo['fixed_amount_vnd']);
    final fixedAmount = fixedPrimary > 0
        ? fixedPrimary
        : (fixedAlt > 0
            ? fixedAlt
            : (isExplicitFixed
                ? integer(promo['value'] ??
                    promo['discount_value'] ??
                    promo['amount'] ??
                    promo['discount'])
                : 0));

    final minPrimary = integer(promo['minimum']);
    final minAlt = integer(promo['min_subtotal_vnd']);
    final minimum = minPrimary > 0
        ? minPrimary
        : (minAlt > 0 ? minAlt : integer(promo['minOrder']));
    final maxPrimary = integer(promo['maximum']);
    final maximum =
        maxPrimary > 0 ? maxPrimary : integer(promo['max_discount_vnd']);

    final excludeDiscountedItems = promo['excludeDiscountedItems'] == true ||
        promo['exclude_discounted_items'] == true;
    final stackableWithPoints =
        promo['stackableWithPoints'] ?? promo['stackable_with_points'];
    final notStackableWithPoints = stackableWithPoints == false;
    final hasScopeRestriction = _hasNonEmptyList(
          promo['applicableCategoryIds'] ?? promo['applicable_category_ids'],
        ) ||
        _hasNonEmptyList(
          promo['applicableProductIds'] ?? promo['applicable_product_ids'],
        );

    final rawExpiry = str(promo['expiresAt'] ?? promo['expires_at']).trim();
    final expiresAt =
        rawExpiry.isNotEmpty ? DateTime.tryParse(rawExpiry)?.toLocal() : null;

    final rawMaxUses = promo['maxTotalUses'] ?? promo['max_total_uses'];
    final maxUses = rawMaxUses == null
        ? null
        : (rawMaxUses is num
            ? rawMaxUses.toInt()
            : int.tryParse(str(rawMaxUses)));
    final usedCount = integer(promo['usedCount'] ?? promo['used_count']);

    String headline;
    String sublabel;
    if (isFreeship) {
      headline = 'FREESHIP';
      sublabel = maximum > 0 ? 'Tối đa ${_compactAmount(maximum)}' : 'Miễn phí ship';
    } else if (isExplicitPercent && percent > 0) {
      headline = '-$percent%';
      sublabel = 'GIẢM GIÁ';
    } else if (fixedAmount > 0) {
      headline = '-${_compactAmount(fixedAmount)}';
      sublabel = 'GIẢM TIỀN';
    } else {
      // Fallback for legacy payloads omitting structured type/amount fields
      final pctMatch = RegExp(r'(\d{1,3})\s*%').firstMatch(title);
      final vndFullMatch =
          RegExp(r'(\d{1,3}(?:[.,]\d{3})+)\s*(?:đ|₫|vnd)', caseSensitive: false)
              .firstMatch(title);
      final shortMatch =
          RegExp(r'(\d+(?:[.,]\d+)?)\s*(k|tr)\b', caseSensitive: false)
              .firstMatch(title);
      if (pctMatch != null) {
        headline = '-${pctMatch.group(1)}%';
        sublabel = 'GIẢM GIÁ';
      } else if (vndFullMatch != null) {
        final digits = vndFullMatch.group(1)!.replaceAll(RegExp(r'[.,]'), '');
        final parsed = int.tryParse(digits) ?? 0;
        headline = parsed > 0 ? '-${_compactAmount(parsed)}' : 'ƯU ĐÃI';
        sublabel = parsed > 0 ? 'GIẢM TIỀN' : 'KONNI';
      } else if (shortMatch != null) {
        final numText = shortMatch.group(1)!.replaceAll('.', ',');
        final unit = shortMatch.group(2)!.toUpperCase();
        headline = '-$numText$unit';
        sublabel = 'GIẢM TIỀN';
      } else {
        headline = 'ƯU ĐÃI';
        sublabel = 'KONNI';
      }
    }

    return _PromoMeta(
      raw: promo,
      code: code,
      title: title,
      description: description,
      isFreeship: isFreeship,
      isPercent: isExplicitPercent && percent > 0,
      percent: percent,
      fixedAmount: fixedAmount,
      minimum: minimum,
      maximum: maximum,
      benefitHeadline: headline,
      benefitSublabel: sublabel,
      expiresAt: expiresAt,
      maxUses: maxUses,
      usedCount: usedCount,
      excludeDiscountedItems: excludeDiscountedItems,
      notStackableWithPoints: notStackableWithPoints,
      hasScopeRestriction: hasScopeRestriction,
    );
  }
}

class PromotionsPage extends StatefulWidget {
  const PromotionsPage({super.key, required this.shop});
  final Shop shop;

  @override
  State<PromotionsPage> createState() => _PromotionsPageState();
}

class _PromotionsPageState extends State<PromotionsPage> {
  _PromoFilter _filter = _PromoFilter.all;

  Shop get shop => widget.shop;

  bool _isApplied(String code) =>
      code.isNotEmpty &&
      shop.coupon.trim().toUpperCase() == code.toUpperCase();

  Future<void> _copyCode(String code) async {
    HapticFeedback.lightImpact();
    var copied = true;
    try {
      await Clipboard.setData(ClipboardData(text: code));
    } catch (_) {
      copied = false;
    }
    if (!mounted) return;
    showAppToast(
      context,
      message: copied
          ? 'Đã sao chép mã $code'
          : 'Không thể sao chép tự động mã $code',
      icon: copied ? Icons.content_copy_rounded : Icons.error_outline_rounded,
      iconColor: copied ? KonniColors.success : KonniColors.danger,
    );
  }

  Future<void> _applyCode(_PromoMeta meta) async {
    if (shop.checkoutLocked || meta.isUnavailable || meta.code.isEmpty) return;
    final code = meta.code;
    final prev = shop.coupon.trim().toUpperCase();
    if (prev == code.toUpperCase()) return;
    HapticFeedback.mediumImpact();
    final saved = await shop.setCoupon(code);
    if (!mounted) return;
    showAppToast(
      context,
      message: saved
          ? 'Đã áp dụng mã $code'
          : 'Đã chọn $code nhưng chưa lưu được trên máy',
      icon: saved
          ? Icons.confirmation_number_outlined
          : Icons.error_outline_rounded,
      iconColor: saved ? KonniColors.success : KonniColors.danger,
      actionLabel: saved ? 'Hoàn tác' : null,
      onAction: saved
          ? () {
              if (shop.checkoutLocked) return;
              shop.setCoupon(prev);
            }
          : null,
    );
  }

  Future<void> _removeCode(String code) async {
    if (shop.checkoutLocked) return;
    final prev = shop.coupon.trim().toUpperCase();
    if (prev.isEmpty) return;
    HapticFeedback.lightImpact();
    final saved = await shop.setCoupon('');
    if (!mounted) return;
    showAppToast(
      context,
      message: saved
          ? 'Đã bỏ áp dụng mã $code'
          : 'Chưa lưu được thay đổi bỏ mã $code',
      icon: saved
          ? Icons.remove_circle_outline_rounded
          : Icons.error_outline_rounded,
      iconColor: saved ? KonniColors.inkSubtle : KonniColors.danger,
      actionLabel: saved ? 'Hoàn tác' : null,
      onAction: saved
          ? () {
              if (shop.checkoutLocked) return;
              shop.setCoupon(prev);
            }
          : null,
    );
  }

  Widget _buildFilterPill({
    required _PromoFilter value,
    required int count,
  }) {
    final selected = _filter == value;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      selected: selected,
      label: '${value.label}, $count mã',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('promotions-filter-${value.name}'),
          borderRadius: BorderRadius.circular(999),
          onTap: () {
            if (_filter == value) return;
            HapticFeedback.selectionClick();
            setState(() => _filter = value);
          },
          child: AnimatedContainer(
            duration: reduceMotion ? Duration.zero : KonniMotion.fast,
            curve: KonniMotion.curve,
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? KonniColors.brand : KonniColors.surfaceMuted,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value.label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : KonniColors.ink,
                    height: 1.2,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? Colors.white.withValues(alpha: 0.9)
                        : KonniColors.inkMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryHeader(int totalCount, String activeCoupon) {
    final summary = Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '$totalCount',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: KonniColors.ink,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const TextSpan(
                text: ' mã ưu đãi hiện có',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: KonniColors.inkMuted,
                ),
              ),
            ],
          ),
        ),
        if (activeCoupon.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: KonniColors.successSoft,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              'Đang dùng: $activeCoupon',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: KonniColors.success,
                height: 1.2,
              ),
            ),
          ),
      ],
    );

    if (activeCoupon.isEmpty) {
      return summary;
    }

    Widget buildClearBtn({required bool stacked}) => TextButton.icon(
          key: const Key('promotions-clear-coupon'),
          onPressed:
              shop.checkoutLocked ? null : () => _removeCode(activeCoupon),
          style: TextButton.styleFrom(
            foregroundColor: KonniColors.inkMuted,
            minimumSize: const Size(48, 44),
            visualDensity: VisualDensity.standard,
            alignment: stacked ? Alignment.centerLeft : Alignment.center,
            padding: stacked
                ? const EdgeInsets.only(right: 12, top: 6, bottom: 6)
                : const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            shape: const StadiumBorder(),
            textStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          icon: Icon(
            Icons.close_rounded,
            size: MediaQuery.textScalerOf(context).scale(16).clamp(16.0, 24.0),
          ),
          label: const Text('Bỏ mã'),
        );

    return LayoutBuilder(
      builder: (context, constraints) {
        final stackHeader =
            MediaQuery.textScalerOf(context).scale(14) > 20 ||
                constraints.maxWidth < 300;
        if (stackHeader) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              summary,
              const SizedBox(height: 2),
              buildClearBtn(stacked: true),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: summary),
            const SizedBox(width: 8),
            buildClearBtn(stacked: false),
          ],
        );
      },
    );
  }

  Widget _buildErrorBanner() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Container(
          key: const Key('promotions-error-banner'),
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          decoration: BoxDecoration(
            color: KonniColors.brandSoft,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: KonniColors.brandBorder),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 18,
                color: KonniColors.brand,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Chưa cập nhật được ưu đãi mới. Đang hiển thị dữ liệu lần trước.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: KonniColors.ink,
                    height: 1.35,
                  ),
                ),
              ),
              TextButton(
                key: const Key('promotions-banner-retry'),
                onPressed: shop.loading ? null : shop.refresh,
                style: TextButton.styleFrom(
                  foregroundColor: KonniColors.brand,
                  minimumSize: const Size(48, 44),
                  visualDensity: VisualDensity.standard,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      );

  Widget _buildLockedNotice() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Container(
          key: const Key('promotions-locked-banner'),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: KonniColors.surfaceStage,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: KonniColors.border),
          ),
          child: const Row(
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 17,
                color: KonniColors.inkMuted,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Đơn hàng đang được xử lý. Tạm khóa thay đổi mã ưu đãi.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: KonniColors.inkSecondary,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _buildLoadError() => KonniStaggerIn(
        index: 0,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 36),
          child: Column(
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: const BoxDecoration(
                  color: KonniColors.surfaceStage,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.wifi_off_rounded,
                  size: 32,
                  color: KonniColors.inkMuted,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Chưa tải được danh sách ưu đãi',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.25,
                  color: KonniColors.ink,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: const Text(
                  'Vui lòng kiểm tra kết nối mạng và thử tải lại các mã giảm giá mới nhất.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: KonniColors.inkMuted,
                    height: 1.45,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              KonniSpringTap(
                child: FilledButton(
                  key: const Key('promotions-retry-load'),
                  onPressed: shop.loading ? null : shop.refresh,
                  style: FilledButton.styleFrom(
                    backgroundColor: KonniColors.brand,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(168, 48),
                    visualDensity: VisualDensity.standard,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('Thử lại'),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _buildEmptyHero({required String activeCoupon}) => KonniStaggerIn(
        index: 0,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 36),
          child: Column(
            children: [
              SizedBox(
                width: 96,
                height: 96,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 92,
                      height: 92,
                      decoration: const BoxDecoration(
                        color: KonniColors.brandSoft,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        color: KonniColors.canvas,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: KonniColors.brandBorder,
                          width: 1.5,
                        ),
                      ),
                      child: const Icon(
                        Icons.confirmation_number_outlined,
                        size: 28,
                        color: KonniColors.brand,
                      ),
                    ),
                    Positioned(
                      right: 10,
                      top: 12,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: KonniColors.canvas,
                          shape: BoxShape.circle,
                          border: Border.all(color: KonniColors.brandBorder),
                        ),
                        child: const Icon(
                          Icons.auto_awesome_rounded,
                          size: 13,
                          color: KonniColors.brand,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Hiện chưa có mã giảm giá nào',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.25,
                  color: KonniColors.ink,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: const Text(
                  'Các mã ưu đãi mới của Konni Mart sẽ hiển thị tại đây. Kéo xuống để kiểm tra lại bất cứ lúc nào.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: KonniColors.inkMuted,
                    height: 1.45,
                  ),
                ),
              ),
              if (activeCoupon.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: KonniColors.successSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Đang áp dụng mã riêng: $activeCoupon',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: KonniColors.success,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 22),
              KonniSpringTap(
                child: FilledButton(
                  key: const Key('promotions-continue-shopping'),
                  onPressed: () => Navigator.maybePop(context),
                  style: FilledButton.styleFrom(
                    backgroundColor: KonniColors.brand,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(196, 48),
                    visualDensity: VisualDensity.standard,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 26,
                      vertical: 12,
                    ),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('Tiếp tục mua sắm'),
                ),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                key: const Key('promotions-refresh-empty'),
                onPressed: shop.loading ? null : shop.refresh,
                style: TextButton.styleFrom(
                  foregroundColor: KonniColors.inkMuted,
                  minimumSize: const Size(48, 44),
                  visualDensity: VisualDensity.standard,
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text(
                  'Tải lại ưu đãi',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _buildEmptyFilter(int totalCount, String activeCoupon) {
    final (IconData icon, String heading, String body) = switch (_filter) {
      _PromoFilter.freeship => (
          Icons.local_shipping_outlined,
          'Chưa có mã miễn phí giao hàng',
          'Khi Konni Mart phát hành mã freeship mới, bạn sẽ thấy ngay tại đây.',
        ),
      _PromoFilter.discount => (
          Icons.local_offer_outlined,
          'Chưa có mã giảm tiền',
          'Hiện chưa có mã giảm theo phần trăm hoặc số tiền cố định nào.',
        ),
      _PromoFilter.applied => activeCoupon.isNotEmpty
          ? (
              Icons.confirmation_number_outlined,
              'Mã $activeCoupon đang dùng riêng',
              'Mã này không nằm trong danh sách ưu đãi công khai hiện tại.',
            )
          : (
              Icons.confirmation_number_outlined,
              'Chưa áp dụng mã nào',
              'Chọn một mã ưu đãi phù hợp để tự động áp dụng khi thanh toán.',
            ),
      _PromoFilter.all => (
          Icons.confirmation_number_outlined,
          'Không tìm thấy mã ưu đãi',
          'Thử xem lại toàn bộ danh sách ưu đãi hiện có.',
        ),
    };

    return KonniStaggerIn(
      key: ValueKey('promo-empty-filter-${_filter.name}'),
      index: 0,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 36, 24, 28),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: KonniColors.surfaceStage,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 28, color: KonniColors.inkMuted),
            ),
            const SizedBox(height: 14),
            Text(
              heading,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: KonniColors.ink,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: Text(
                body,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: KonniColors.inkMuted,
                  height: 1.45,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                if (_filter == _PromoFilter.applied && activeCoupon.isNotEmpty)
                  OutlinedButton(
                    key: const Key('promotions-empty-filter-remove'),
                    onPressed: shop.checkoutLocked
                        ? null
                        : () => _removeCode(activeCoupon),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: KonniColors.brand,
                      side: const BorderSide(color: KonniColors.brandBorder),
                      minimumSize: const Size(124, 46),
                      visualDensity: VisualDensity.standard,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text('Bỏ áp dụng'),
                  ),
                OutlinedButton(
                  key: const Key('promotions-reset-filter'),
                  onPressed: () => setState(() => _filter = _PromoFilter.all),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: KonniColors.ink,
                    side: const BorderSide(color: KonniColors.borderStrong),
                    minimumSize: const Size(152, 46),
                    visualDensity: VisualDensity.standard,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Text('Xem tất cả ($totalCount)'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KonniColors.canvas,
      appBar: AppBar(
        backgroundColor: KonniColors.canvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: ModalRoute.of(context)?.canPop == true ? 4 : 16,
        title: const Text(
          'Ưu đãi & Mã giảm giá',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.25,
            color: KonniColors.ink,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: shop,
          builder: (context, _) {
            if (shop.loading && shop.catalog == null) {
              return const _PromotionsSkeleton();
            }

            final promos = [
              for (final raw in shop.catalog?.promotions ?? const <Json>[])
                _PromoMeta.fromJson(raw),
            ];
            final activeCoupon = shop.coupon.trim().toUpperCase();
            final freeshipPromos = promos.where((p) => p.isFreeship).toList();
            final discountPromos = promos.where((p) => !p.isFreeship).toList();
            final appliedPromos =
                promos.where((p) => _isApplied(p.code)).toList();
            final filtered = switch (_filter) {
              _PromoFilter.all => promos,
              _PromoFilter.freeship => freeshipPromos,
              _PromoFilter.discount => discountPromos,
              _PromoFilter.applied => appliedPromos,
            };

            final cartSubtotal = shop.subtotal;

            return RefreshIndicator(
              color: KonniColors.brand,
              onRefresh: shop.refresh,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      if (shop.catalog == null && shop.error != null)
                        SliverToBoxAdapter(child: _buildLoadError())
                      else ...[
                        if (shop.error != null)
                          SliverToBoxAdapter(child: _buildErrorBanner()),
                        if (shop.checkoutLocked)
                          SliverToBoxAdapter(child: _buildLockedNotice()),
                        if (promos.isEmpty)
                          SliverToBoxAdapter(
                            child: _buildEmptyHero(activeCoupon: activeCoupon),
                          )
                        else ...[
                          SliverToBoxAdapter(
                            child: KonniStaggerIn(
                              index: 0,
                              child: Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 6, 12, 10),
                                child: _buildSummaryHeader(
                                  promos.length,
                                  activeCoupon,
                                ),
                              ),
                            ),
                          ),
                          SliverToBoxAdapter(
                            child: KonniStaggerIn(
                              index: 1,
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                padding:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 16),
                                child: Row(
                                  children: [
                                    _buildFilterPill(
                                      value: _PromoFilter.all,
                                      count: promos.length,
                                    ),
                                    const SizedBox(width: 8),
                                    _buildFilterPill(
                                      value: _PromoFilter.freeship,
                                      count: freeshipPromos.length,
                                    ),
                                    const SizedBox(width: 8),
                                    _buildFilterPill(
                                      value: _PromoFilter.discount,
                                      count: discountPromos.length,
                                    ),
                                    const SizedBox(width: 8),
                                    _buildFilterPill(
                                      value: _PromoFilter.applied,
                                      count: appliedPromos.length,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (filtered.isEmpty)
                            SliverToBoxAdapter(
                              child: _buildEmptyFilter(
                                promos.length,
                                activeCoupon,
                              ),
                            )
                          else
                            SliverPadding(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 0, 16, 32),
                              sliver: SliverList.separated(
                                itemCount: filtered.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 12),
                                itemBuilder: (context, index) {
                                  final meta = filtered[index];
                                  final applied = _isApplied(meta.code);
                                  final eligibility = cartSubtotal > 0
                                      ? shop.evaluateVoucherEligibility(
                                          meta.raw,
                                          orderSubtotal: cartSubtotal,
                                          quantities: shop.cart,
                                        )
                                      : null;
                                  final estimatedSaving = (cartSubtotal > 0 &&
                                          !meta.isFreeship &&
                                          eligibility?.eligible == true)
                                      ? shop.estimateVoucherDiscount(
                                          meta.raw,
                                          cartSubtotal,
                                          quantities: shop.cart,
                                        )
                                      : 0;
                                  return KonniStaggerIn(
                                    key: ValueKey(
                                      'promo-item-${meta.code.isEmpty ? index : meta.code}',
                                    ),
                                    index: index + 2,
                                    child: _VoucherTicketCardV2(
                                      meta: meta,
                                      applied: applied,
                                      checkoutLocked: shop.checkoutLocked,
                                      eligibility: eligibility,
                                      estimatedSaving: estimatedSaving,
                                      onCopy: (meta.code.isNotEmpty &&
                                              !meta.isUnavailable)
                                          ? () => _copyCode(meta.code)
                                          : null,
                                      onApply: (meta.code.isNotEmpty &&
                                              !meta.isUnavailable)
                                          ? () => _applyCode(meta)
                                          : null,
                                      onRemove: meta.code.isNotEmpty
                                          ? () => _removeCode(meta.code)
                                          : null,
                                    ),
                                  );
                                },
                              ),
                            ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _VoucherTicketCardV2 extends StatefulWidget {
  const _VoucherTicketCardV2({
    required this.meta,
    required this.applied,
    required this.checkoutLocked,
    required this.eligibility,
    required this.estimatedSaving,
    required this.onCopy,
    required this.onApply,
    required this.onRemove,
  });

  final _PromoMeta meta;
  final bool applied;
  final bool checkoutLocked;
  final VoucherEligibility? eligibility;
  final int estimatedSaving;
  final VoidCallback? onCopy;
  final VoidCallback? onApply;
  final VoidCallback? onRemove;

  @override
  State<_VoucherTicketCardV2> createState() => _VoucherTicketCardV2State();
}

class _VoucherTicketCardV2State extends State<_VoucherTicketCardV2>
    with SingleTickerProviderStateMixin {
  late final AnimationController _stampCtrl;
  late final Animation<double> _cardScale;
  late final Animation<double> _sheenProgress;
  late final Animation<double> _badgeFade;

  @override
  void initState() {
    super.initState();
    _stampCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
    );
    _cardScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 0.986)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 22,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.986, end: 1.0)
            .chain(CurveTween(curve: KonniMotion.spring)),
        weight: 36,
      ),
      TweenSequenceItem(
        tween: ConstantTween<double>(1.0),
        weight: 42,
      ),
    ]).animate(_stampCtrl);
    _sheenProgress = CurvedAnimation(
      parent: _stampCtrl,
      curve: const Interval(0.06, 0.78, curve: Curves.easeOutCubic),
    );
    _badgeFade = CurvedAnimation(
      parent: _stampCtrl,
      curve: const Interval(0.10, 0.32, curve: Curves.easeOut),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) &&
        (_stampCtrl.isAnimating || _stampCtrl.value != 0)) {
      _stampCtrl.stop();
      _stampCtrl.value = 0;
    }
  }

  @override
  void didUpdateWidget(covariant _VoucherTicketCardV2 oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.applied && !oldWidget.applied && !widget.meta.isUnavailable) {
      if (!MediaQuery.disableAnimationsOf(context)) {
        _stampCtrl.forward(from: 0);
      }
    } else if ((!widget.applied || widget.meta.isUnavailable) &&
        (_stampCtrl.isAnimating || _stampCtrl.value != 0)) {
      _stampCtrl.stop();
      _stampCtrl.value = 0;
    }
  }

  @override
  void dispose() {
    _stampCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final meta = widget.meta;
    final applied = widget.applied;
    final checkoutLocked = widget.checkoutLocked;
    final eligibility = widget.eligibility;
    final estimatedSaving = widget.estimatedSaving;
    final onCopy = widget.onCopy;
    final onApply = widget.onApply;
    final onRemove = widget.onRemove;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final unavailable = meta.isUnavailable;
    final accentColor = unavailable
        ? KonniColors.inkSubtle
        : (meta.isFreeship ? KonniColors.success : KonniColors.brand);
    final accentDark = unavailable
        ? KonniColors.inkMuted
        : (meta.isFreeship
            ? const Color(0xff116431)
            : KonniColors.brandPressed);
    final borderColor = unavailable
        ? KonniColors.border
        : (applied
            ? (meta.isFreeship ? KonniColors.success : KonniColors.brand)
            : KonniColors.border);
    final bgColor =
        unavailable ? KonniColors.surfaceSubtle : KonniColors.canvas;

    final showMaxCap = meta.isPercent && meta.maximum > 0;
    final conditionText = meta.minimum > 0
        ? (showMaxCap
            ? 'Đơn từ ${vnd(meta.minimum)} · Tối đa ${vnd(meta.maximum)}'
            : 'Đơn tối thiểu ${vnd(meta.minimum)}')
        : (showMaxCap
            ? 'Áp dụng mọi đơn · Tối đa ${vnd(meta.maximum)}'
            : 'Áp dụng cho mọi đơn hàng');

    final ruleNotes = [
      if (meta.excludeDiscountedItems) 'Không gồm hàng đang giảm giá',
      if (meta.notStackableWithPoints) 'Không cộng dồn khi đổi điểm',
      if (meta.hasScopeRestriction) 'Áp dụng cho sản phẩm/danh mục chọn lọc',
    ];

    final expiryText = meta.expiryLabel(DateTime.now());
    final remaining = meta.remainingUses;
    final usageText = meta.isExhausted
        ? 'Đã hết lượt sử dụng'
        : (remaining != null && remaining <= 10 ? 'Còn $remaining lượt' : null);

    return LayoutBuilder(
      builder: (context, constraints) {
        final scaled14 = MediaQuery.textScalerOf(context).scale(14);
        final narrow = constraints.maxWidth < 330 || scaled14 > 20;
        final stubWidth = narrow ? 72.0 : 86.0;
        const notchRadius = 7.0;
        const cardRadius = 16.0;

        return Semantics(
          container: true,
          label:
              '${meta.title}, ${meta.benefitHeadline}${meta.code.isNotEmpty ? ', mã ${meta.code}' : ''}${applied ? ', đang áp dụng' : ''}',
          child: RepaintBoundary(
            child: ScaleTransition(
              scale: reduceMotion
                  ? const AlwaysStoppedAnimation<double>(1.0)
                  : _cardScale,
              child: CustomPaint(
                key: Key('promo-card-${meta.code.isEmpty ? meta.title : meta.code}'),
                painter: _NotchedTicketPainter(
                  stubWidth: stubWidth,
                  notchRadius: notchRadius,
                  borderRadius: cardRadius,
                  fillColor: bgColor,
                  borderColor: borderColor,
                  borderWidth: applied && !unavailable ? 1.4 : 1.0,
                  dividerColor: KonniColors.border,
                  showShadow: !unavailable,
                  paintForeground: false,
                ),
                foregroundPainter: _NotchedTicketPainter(
                  stubWidth: stubWidth,
                  notchRadius: notchRadius,
                  borderRadius: cardRadius,
                  fillColor: bgColor,
                  borderColor: applied && unavailable
                      ? KonniColors.dangerBorder
                      : borderColor,
                  borderWidth: applied ? 1.4 : 1.0,
                  dividerColor: Colors.white.withValues(alpha: unavailable ? 0.5 : 0.4),
                  showShadow: false,
                  paintForeground: true,
                ),
                child: ClipPath(
                  clipper: _NotchedTicketClipper(
                    stubWidth: stubWidth,
                    notchRadius: notchRadius,
                    borderRadius: cardRadius,
                  ),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Left benefit stub with diagonal Stamp Sweep sheen on activation
                        Container(
                          width: stubWidth,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [accentColor, accentDark],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: narrow ? 6 : 8,
                                  vertical: 14,
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (meta.isFreeship) ...[
                                      Icon(
                                        Icons.local_shipping_outlined,
                                        color: Colors.white,
                                        size: narrow ? 20 : 22,
                                      ),
                                      const SizedBox(height: 5),
                                    ] else if (meta.benefitHeadline == 'ƯU ĐÃI') ...[
                                      Icon(
                                        Icons.confirmation_number_outlined,
                                        color: Colors.white,
                                        size: narrow ? 20 : 22,
                                      ),
                                      const SizedBox(height: 5),
                                    ],
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        meta.benefitHeadline,
                                        maxLines: 1,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: meta.isFreeship
                                              ? (narrow ? 12 : 13.5)
                                              : (narrow ? 16 : 20),
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: meta.isFreeship ? 0.3 : -0.4,
                                          color: Colors.white,
                                          height: 1.15,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        meta.benefitSublabel,
                                        maxLines: 1,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: narrow ? 9.5 : 10,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 0.25,
                                          color: Colors.white.withValues(alpha: 0.9),
                                          height: 1.2,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: AnimatedBuilder(
                                    animation: _sheenProgress,
                                    builder: (_, __) {
                                      final p = _sheenProgress.value;
                                      if (reduceMotion || p <= 0 || p >= 1) {
                                        return const SizedBox.shrink();
                                      }
                                      return CustomPaint(
                                        painter: _VoucherStubSheenPainter(progress: p),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    // Right details & action zone
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          narrow ? 10 : 12,
                          12,
                          narrow ? 10 : 12,
                          10,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      meta.title,
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: unavailable
                                            ? KonniColors.inkMuted
                                            : KonniColors.ink,
                                        height: 1.3,
                                      ),
                                    ),
                                    if (applied)
                                      AnimatedBuilder(
                                        animation: _stampCtrl,
                                        builder: (_, badge) {
                                          final t = _stampCtrl.value;
                                          if (reduceMotion ||
                                              unavailable ||
                                              t <= 0 ||
                                              t >= 1) {
                                            return badge!;
                                          }
                                          final raw =
                                              ((t - 0.12) / 0.56).clamp(0.0, 1.0);
                                          final eased =
                                              KonniMotion.spring.transform(raw);
                                          final stampScale =
                                              1.26 - 0.26 * eased;
                                          final stampTilt =
                                              -0.075 * (1.0 - eased);
                                          return FadeTransition(
                                            opacity: _badgeFade,
                                            child: Transform.rotate(
                                              angle: stampTilt,
                                              child: Transform.scale(
                                                scale: stampScale,
                                                child: badge,
                                              ),
                                            ),
                                          );
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: unavailable
                                                ? KonniColors.dangerSoft
                                                : KonniColors.successSoft,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                unavailable
                                                    ? Icons.error_outline_rounded
                                                    : Icons.check_rounded,
                                                size: 12,
                                                color: unavailable
                                                    ? KonniColors.danger
                                                    : KonniColors.success,
                                              ),
                                              const SizedBox(width: 2.5),
                                              Flexible(
                                                child: Text(
                                                  unavailable
                                                      ? 'Cần bỏ mã'
                                                      : 'Đang dùng',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: unavailable
                                                        ? KonniColors.danger
                                                        : KonniColors.success,
                                                    height: 1.2,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  conditionText,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: unavailable
                                        ? KonniColors.inkSubtle
                                        : KonniColors.inkMuted,
                                    height: 1.35,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                if (meta.description.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    meta.description,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: KonniColors.inkMuted,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                                if (ruleNotes.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    ruleNotes.join(' · '),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: unavailable
                                          ? KonniColors.inkSubtle
                                          : KonniColors.inkMuted,
                                      height: 1.3,
                                    ),
                                  ),
                                ],
                                if (expiryText != null ||
                                    usageText != null) ...[
                                  const SizedBox(height: 5),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      if (expiryText != null)
                                        Text(
                                          expiryText,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight:
                                                (meta.isExpired ||
                                                        meta.isExpiringSoon)
                                                    ? FontWeight.w600
                                                    : FontWeight.w500,
                                            color: meta.isExpired
                                                ? KonniColors.danger
                                                : (meta.isExpiringSoon
                                                    ? const Color(0xffb45309)
                                                    : KonniColors.inkSubtle),
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      if (usageText != null)
                                        Text(
                                          usageText,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: meta.isExhausted
                                                ? KonniColors.danger
                                                : const Color(0xffb45309),
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                                if (!unavailable && eligibility != null) ...[
                                  const SizedBox(height: 5),
                                  if (eligibility.eligible && meta.isFreeship)
                                    Text(
                                      meta.maximum > 0
                                          ? 'Đủ điều kiện miễn phí giao hàng (tối đa ${vnd(meta.maximum)})'
                                          : 'Đủ điều kiện miễn phí giao hàng cho giỏ hiện tại',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: KonniColors.success,
                                        height: 1.3,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    )
                                  else if (eligibility.eligible &&
                                      estimatedSaving > 0)
                                    Text(
                                      'Tiết kiệm ước tính ${vnd(estimatedSaving)} cho giỏ hiện tại',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: KonniColors.success,
                                        height: 1.3,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    )
                                  else if (!eligibility.eligible &&
                                      eligibility.reason.isNotEmpty)
                                    Text(
                                      eligibility.reason,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w500,
                                        color: Color(0xffb45309),
                                        height: 1.3,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                ],
                              ],
                            ),
                            if (meta.code.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              const Divider(
                                height: 1,
                                color: KonniColors.surfaceMuted,
                              ),
                              const SizedBox(height: 6),
                              SizedBox(
                                width: double.infinity,
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Semantics(
                                      button: !unavailable,
                                      enabled: !unavailable,
                                      label: unavailable
                                          ? 'Mã ${meta.code}'
                                          : 'Sao chép mã ${meta.code}',
                                      child: Material(
                                        color: Colors.transparent,
                                        child: InkWell(
                                          key: Key('promo-copy-${meta.code}'),
                                          onTap: unavailable ? null : onCopy,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          child: Container(
                                            constraints: const BoxConstraints(
                                              minHeight: 44,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 9,
                                              vertical: 8,
                                            ),
                                            decoration: BoxDecoration(
                                              color: KonniColors.surfaceStage,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: Border.all(
                                                color: KonniColors.border,
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    meta.code,
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      letterSpacing: 0.35,
                                                      color: unavailable
                                                          ? KonniColors.inkMuted
                                                          : KonniColors.ink,
                                                    ),
                                                  ),
                                                ),
                                                if (!unavailable) ...[
                                                  const SizedBox(width: 5),
                                                  const Icon(
                                                    Icons.content_copy_rounded,
                                                    size: 13.5,
                                                    color: KonniColors.inkMuted,
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (unavailable && !applied)
                                      FilledButton(
                                        onPressed: null,
                                        style: FilledButton.styleFrom(
                                          disabledBackgroundColor:
                                              KonniColors.surfaceMuted,
                                          disabledForegroundColor:
                                              KonniColors.inkMuted,
                                          minimumSize: const Size(88, 44),
                                          visualDensity: VisualDensity.standard,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 10,
                                          ),
                                          shape: const StadiumBorder(),
                                          textStyle: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        child: Text(
                                          meta.isExpired
                                              ? 'Hết hạn'
                                              : 'Hết lượt',
                                        ),
                                      )
                                    else if (applied)
                                      KonniSpringTap(
                                        enabled: !checkoutLocked,
                                        child: OutlinedButton(
                                          key: Key('promo-apply-${meta.code}'),
                                          onPressed:
                                              checkoutLocked ? null : onRemove,
                                          style: OutlinedButton.styleFrom(
                                            backgroundColor: unavailable
                                                ? KonniColors.dangerSoft
                                                : (meta.isFreeship
                                                    ? KonniColors.successSoft
                                                    : KonniColors.brandSoft),
                                            foregroundColor: unavailable
                                                ? KonniColors.danger
                                                : (meta.isFreeship
                                                    ? KonniColors.success
                                                    : KonniColors.brand),
                                            side: BorderSide(
                                              color: unavailable
                                                  ? KonniColors.dangerBorder
                                                  : (meta.isFreeship
                                                      ? const Color(0xffbbf7d0)
                                                      : KonniColors
                                                          .brandBorder),
                                            ),
                                            minimumSize: const Size(96, 44),
                                            visualDensity:
                                                VisualDensity.standard,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 10,
                                            ),
                                            shape: const StadiumBorder(),
                                            textStyle: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          child: const Text('Bỏ áp dụng'),
                                        ),
                                      )
                                    else
                                      KonniSpringTap(
                                        enabled: !checkoutLocked,
                                        child: FilledButton(
                                          key: Key('promo-apply-${meta.code}'),
                                          onPressed:
                                              checkoutLocked ? null : onApply,
                                          style: FilledButton.styleFrom(
                                            elevation: 0,
                                            backgroundColor: accentColor,
                                            foregroundColor: Colors.white,
                                            disabledBackgroundColor:
                                                KonniColors.surfaceMuted,
                                            disabledForegroundColor:
                                                KonniColors.inkMuted,
                                            minimumSize: const Size(92, 44),
                                            visualDensity:
                                                VisualDensity.standard,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 16,
                                              vertical: 10,
                                            ),
                                            shape: const StadiumBorder(),
                                            textStyle: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          child: const Text('Áp dụng'),
                                        ),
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
              ),
            ),
          ),
          ),
          ),
        );
      },
    );
  }
}

class _VoucherStubSheenPainter extends CustomPainter {
  const _VoucherStubSheenPainter({required this.progress});
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || progress <= 0 || progress >= 1) return;
    final travel = size.width * 2.2;
    final cx = -size.width * 0.6 + travel * progress;
    final bandW = size.width * 0.56;
    final rect = Rect.fromLTWH(cx - bandW / 2, -size.height * 0.25, bandW, size.height * 1.5);
    final alpha = 0.42 * math.sin(progress * math.pi);
    if (alpha <= 0.01) return;

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-0.34);
    canvas.translate(-size.width / 2, -size.height / 2);
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Colors.white.withValues(alpha: 0.0),
          Colors.white.withValues(alpha: alpha),
          Colors.white.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.5, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _VoucherStubSheenPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

Path _buildNotchedTicketPath(
  Size size, {
  required double stubWidth,
  required double notchRadius,
  required double borderRadius,
}) {
  if (size.width <= 0 || size.height <= 0) return Path();
  final r = borderRadius.clamp(0.0, size.height / 2);
  final minX = r + notchRadius + 4;
  final maxX = size.width - r - notchRadius - 4;
  if (maxX <= minX) {
    return Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(r)),
      );
  }
  final nr = notchRadius;
  final x = stubWidth.clamp(minX, maxX);

  return Path()
    ..moveTo(r, 0)
    ..lineTo(x - nr, 0)
    ..arcToPoint(
      Offset(x + nr, 0),
      radius: Radius.circular(nr),
      clockwise: false,
    )
    ..lineTo(size.width - r, 0)
    ..arcToPoint(
      Offset(size.width, r),
      radius: Radius.circular(r),
    )
    ..lineTo(size.width, size.height - r)
    ..arcToPoint(
      Offset(size.width - r, size.height),
      radius: Radius.circular(r),
    )
    ..lineTo(x + nr, size.height)
    ..arcToPoint(
      Offset(x - nr, size.height),
      radius: Radius.circular(nr),
      clockwise: false,
    )
    ..lineTo(r, size.height)
    ..arcToPoint(
      Offset(0, size.height - r),
      radius: Radius.circular(r),
    )
    ..lineTo(0, r)
    ..arcToPoint(
      Offset(r, 0),
      radius: Radius.circular(r),
    )
    ..close();
}

class _NotchedTicketClipper extends CustomClipper<Path> {
  const _NotchedTicketClipper({
    required this.stubWidth,
    required this.notchRadius,
    required this.borderRadius,
  });

  final double stubWidth;
  final double notchRadius;
  final double borderRadius;

  @override
  Path getClip(Size size) => _buildNotchedTicketPath(
        size,
        stubWidth: stubWidth,
        notchRadius: notchRadius,
        borderRadius: borderRadius,
      );

  @override
  bool shouldReclip(covariant _NotchedTicketClipper oldClipper) =>
      oldClipper.stubWidth != stubWidth ||
      oldClipper.notchRadius != notchRadius ||
      oldClipper.borderRadius != borderRadius;
}

class _NotchedTicketPainter extends CustomPainter {
  const _NotchedTicketPainter({
    required this.stubWidth,
    required this.notchRadius,
    required this.borderRadius,
    required this.fillColor,
    required this.borderColor,
    required this.borderWidth,
    required this.dividerColor,
    required this.showShadow,
    required this.paintForeground,
  });

  final double stubWidth;
  final double notchRadius;
  final double borderRadius;
  final Color fillColor;
  final Color borderColor;
  final double borderWidth;
  final Color dividerColor;
  final bool showShadow;
  final bool paintForeground;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final path = _buildNotchedTicketPath(
      size,
      stubWidth: stubWidth,
      notchRadius: notchRadius,
      borderRadius: borderRadius,
    );

    if (!paintForeground) {
      if (showShadow) {
        canvas.drawShadow(
          path.shift(const Offset(0, 2)),
          const Color(0x14111827),
          6,
          true,
        );
      }
      canvas.drawPath(path, Paint()..color = fillColor);
      return;
    }

    // Crisp dashed perforation seam painted on top of the stub/body boundary
    final r = borderRadius.clamp(0.0, size.height / 2);
    final minX = r + notchRadius + 4;
    final maxX = size.width - r - notchRadius - 4;
    if (maxX > minX) {
      final x = stubWidth.clamp(minX, maxX);
      final dashPaint = Paint()
        ..color = dividerColor
        ..strokeWidth = 1.1;
      var y = notchRadius + 5.0;
      final maxY = size.height - notchRadius - 5.0;
      while (y < maxY) {
        final endY = (y + 4.0) > maxY ? maxY : (y + 4.0);
        canvas.drawLine(Offset(x, y), Offset(x, endY), dashPaint);
        y += 7.0;
      }
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = borderWidth,
    );
  }

  @override
  bool shouldRepaint(covariant _NotchedTicketPainter oldDelegate) =>
      oldDelegate.stubWidth != stubWidth ||
      oldDelegate.notchRadius != notchRadius ||
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.borderColor != borderColor ||
      oldDelegate.borderWidth != borderWidth ||
      oldDelegate.dividerColor != dividerColor ||
      oldDelegate.showShadow != showShadow ||
      oldDelegate.paintForeground != paintForeground;
}

class _PromotionsSkeleton extends StatelessWidget {
  const _PromotionsSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget bar(double width, double height, {double radius = 6}) =>
        KonniSkeletonBox(
          width: width,
          height: height,
          borderRadius: BorderRadius.circular(radius),
        );

    return KonniShimmer(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              Align(alignment: Alignment.centerLeft, child: bar(140, 16)),
              const SizedBox(height: 14),
              Row(
                children: [
                  bar(78, 40, radius: 999),
                  const SizedBox(width: 8),
                  bar(92, 40, radius: 999),
                  const SizedBox(width: 8),
                  bar(92, 40, radius: 999),
                ],
              ),
              const SizedBox(height: 18),
              for (var i = 0; i < 3; i++) ...[
                Container(
                  height: 132,
                  decoration: BoxDecoration(
                    color: KonniColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: KonniColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Row(
                    children: [
                      const KonniSkeletonBox(
                        width: 92,
                        height: 132,
                        borderRadius: BorderRadius.zero,
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  bar(170, 15),
                                  const SizedBox(height: 8),
                                  bar(120, 12),
                                ],
                              ),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(child: bar(88, 36, radius: 10)),
                                  const SizedBox(width: 8),
                                  Flexible(child: bar(86, 36, radius: 999)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
