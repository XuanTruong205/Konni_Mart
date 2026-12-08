// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'purchase_ui.dart';
import 'shop.dart';

Future<bool> showPhoneAuthSheet(BuildContext context, Shop shop) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => _PhoneAuthSheet(shop: shop),
  );
  return result == true;
}

class _PhoneAuthSheet extends StatefulWidget {
  const _PhoneAuthSheet({required this.shop});
  final Shop shop;

  @override
  State<_PhoneAuthSheet> createState() => _PhoneAuthSheetState();
}

class _PhoneAuthSheetState extends State<_PhoneAuthSheet> {
  final _phoneCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  bool _stepOtp = false;
  bool _claimGuestOrders = true;
  bool _busy = false;
  String? _error;
  String? _demoOtp;
  String _phoneMasked = '';

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _nameCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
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
        _phoneMasked = str(res['phoneMasked']).isEmpty ? phone : str(res['phoneMasked']);
      });
    } on ApiError catch (err) {
      if (mounted) setState(() => _error = err.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Chưa gửi được mã OTP. Vui lòng thử lại.');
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
      final bonus = res['welcomeBonusAwarded'] is int ? res['welcomeBonusAwarded'] as int : 0;
      final claimed = res['claimedOrders'] is int ? res['claimedOrders'] as int : 0;
      Navigator.pop(context, true);
      final parts = <String>[
        'Đăng nhập thành viên thành công!',
        if (bonus > 0) '+$bonus điểm chào mừng',
        if (claimed > 0) 'đã liên kết $claimed đơn hàng',
      ];
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(parts.join(' · '))),
      );
    } on ApiError catch (err) {
      if (mounted) setState(() => _error = err.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Chưa xác minh được mã OTP.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(
                    color: Color(0xfffdecef),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.card_membership_rounded,
                      color: brand, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _stepOtp ? 'Xác thực mã OTP' : 'Đăng nhập Konni Member',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: inkDark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _stepOtp
                            ? 'Nhập mã 6 số gửi đến $_phoneMasked'
                            : 'Tích điểm đổi quà (+50 điểm chào mừng) & lưu sổ địa chỉ',
                        style: const TextStyle(fontSize: 12.5, color: inkMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (!_stepOtp) ...[
              TextField(
                key: const Key('member-auth-phone'),
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Số điện thoại (10 số)',
                  hintText: 'Ví dụ: 0906500104',
                  prefixIcon: Icon(Icons.phone_iphone_rounded, color: brand),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('member-auth-name'),
                controller: _nameCtrl,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Tên hiển thị (tùy chọn)',
                  hintText: 'Ví dụ: Mẹ Bắp',
                  prefixIcon: Icon(Icons.person_outline_rounded, color: brand),
                ),
              ),
            ] else ...[
              if (_demoOtp != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xfffff2f5),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: sakuraBorder),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded, size: 18, color: brand),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Mã OTP thử nghiệm: $_demoOtp',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: brand,
                          ),
                        ),
                      ),
                      TextButton(
                        key: const Key('member-fill-demo-otp'),
                        onPressed: () => setState(() => _otpCtrl.text = _demoOtp!),
                        style: TextButton.styleFrom(
                          foregroundColor: brand,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Điền nhanh',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                ),
              TextField(
                key: const Key('member-auth-otp'),
                controller: _otpCtrl,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(
                  labelText: 'Mã OTP (6 chữ số)',
                  counterText: '',
                  prefixIcon: Icon(Icons.lock_outline_rounded, color: brand),
                ),
              ),
              const SizedBox(height: 6),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: brand,
                value: _claimGuestOrders,
                onChanged: _busy
                    ? null
                    : (v) => setState(() => _claimGuestOrders = v ?? true),
                title: const Text(
                  'Liên kết các đơn hàng đã đặt trên thiết bị này',
                  style: TextStyle(fontSize: 13, color: inkDark),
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
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              key: Key(_stepOtp ? 'member-verify-otp-btn' : 'member-send-otp-btn'),
              onPressed: _busy ? null : (_stepOtp ? _verifyOtp : _requestOtp),
              style: FilledButton.styleFrom(
                backgroundColor: brand,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : Text(
                      _stepOtp ? 'Xác nhận đăng nhập' : 'Gửi mã OTP',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700),
                    ),
            ),
            if (_stepOtp) ...[
              const SizedBox(height: 8),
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
                    child: const Text('Đổi số điện thoại'),
                  ),
                  TextButton(
                    onPressed: _busy ? null : _requestOtp,
                    child: const Text('Gửi lại mã OTP'),
                  ),
                ],
              ),
            ],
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
    showDragHandle: true,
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
        const SnackBar(content: Text('Đã cập nhật thông tin thành viên.')),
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
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Hồ sơ thành viên',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: inkDark,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Họ và tên hiển thị',
                prefixIcon: Icon(Icons.person_outline_rounded, color: brand),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Thỏa thuận mặc định khi hết hàng',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: inkDark,
              ),
            ),
            const SizedBox(height: 6),
            for (final opt in const [
              ('remove_item', 'Bỏ món hết, giao các món còn lại'),
              ('ask_me', 'Gọi / nhắn Zalo xác nhận trước khi đổi'),
              ('substitute_preapproved', 'Đổi sang quy cách tương đương đã duyệt'),
            ])
              RadioListTile<String>(
                contentPadding: EdgeInsets.zero,
                activeColor: brand,
                value: opt.$1,
                groupValue: _oosAction,
                onChanged: _busy
                    ? null
                    : (v) => setState(() => _oosAction = v ?? 'remove_item'),
                title: Text(opt.$2, style: const TextStyle(fontSize: 13.5)),
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!,
                  style: const TextStyle(
                      fontSize: 13, color: brand, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: brand,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              child: Text(_busy ? 'Đang lưu…' : 'Lưu thay đổi',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}

class AddressBookPage extends StatefulWidget {
  const AddressBookPage({super.key, required this.shop});
  final Shop shop;

  @override
  State<AddressBookPage> createState() => _AddressBookPageState();
}

class _AddressBookPageState extends State<AddressBookPage> {
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!widget.shop.isMemberSignedIn) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.shop.refreshMemberAddresses();
    } on ApiError catch (err) {
      if (mounted) setState(() => _error = err.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Chưa tải được sổ địa chỉ.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openEditor({Json? existing}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) =>
          _AddressEditorSheet(shop: widget.shop, existing: existing),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(existing == null
              ? 'Đã thêm địa chỉ giao hàng mới.'
              : 'Đã cập nhật địa chỉ giao hàng.'),
        ),
      );
    }
  }

  Future<void> _setDefault(Json addr) async {
    try {
      await widget.shop
          .saveMemberAddress({'isDefault': true}, id: str(addr['id']));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã đặt làm địa chỉ mặc định.')),
        );
      }
    } on ApiError catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(err.message)));
      }
    }
  }

  Future<void> _delete(Json addr) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa địa chỉ này?'),
        content: Text(
          '${str(addr['recipientName'])} · ${str(addr['streetLine'])}, ${str(addr['wardName'])}',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(backgroundColor: brand),
              child: const Text('Xóa')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.shop.deleteMemberAddress(str(addr['id']));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã xóa địa chỉ giao hàng.')),
        );
      }
    } on ApiError catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(err.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.shop,
      builder: (context, _) {
        final signedIn = widget.shop.isMemberSignedIn;
        final addresses = widget.shop.memberAddresses;
        return Scaffold(
          backgroundColor: const Color(0xfffaf7f8),
          appBar: AppBar(
            title: const Text('Sổ địa chỉ giao hàng',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
          ),
          body: !signedIn
              ? _guestAddressView(context)
              : RefreshIndicator(
                  color: brand,
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
                    children: [
                      if (_loading)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: LinearProgressIndicator(
                              minHeight: 2, color: brand, backgroundColor: blush),
                        ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(_error!,
                              style: const TextStyle(color: brand)),
                        ),
                      if (!_loading && addresses.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: const Color(0xfff1e8ea)),
                          ),
                          child: const Column(
                            children: [
                              Icon(Icons.add_location_alt_outlined,
                                  size: 40, color: brand),
                              SizedBox(height: 10),
                              Text(
                                'Chưa có địa chỉ nào được lưu',
                                style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    color: inkDark),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Thêm địa chỉ nhận hàng để thanh toán nhanh chóng hơn.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 13, color: inkMuted),
                              ),
                            ],
                          ),
                        )
                      else
                        for (final addr in addresses) ...[
                          _addressCard(addr),
                          const SizedBox(height: 10),
                        ],
                    ],
                  ),
                ),
          bottomNavigationBar: signedIn
              ? SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                    child: FilledButton.icon(
                      key: const Key('member-add-address-btn'),
                      onPressed: () => _openEditor(),
                      style: FilledButton.styleFrom(
                        backgroundColor: brand,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 48),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Thêm địa chỉ mới',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                )
              : null,
        );
      },
    );
  }

  Widget _guestAddressView(BuildContext context) {
    final zones = (widget.shop.catalog?.deliveryZones ?? const <Json>[])
        .where((z) => z['active'] != false)
        .toList();
    final currentZone = widget.shop.deliveryPreference;
    final currentId = str(currentZone?['id']);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xfff2dce1)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0a2b151a),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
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
                      color: Color(0xfffdecef),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.location_on_outlined,
                        size: 24, color: brand),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Đăng nhập để lưu sổ địa chỉ',
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: inkDark),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Lưu sẵn Nhà riêng, Công ty & tự điền khi thanh toán trên mọi thiết bị.',
                          style: TextStyle(fontSize: 12.5, color: inkMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    final ok = await showPhoneAuthSheet(context, widget.shop);
                    if (ok) await _load();
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: brand,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Đăng nhập bằng SĐT',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
        if (zones.isNotEmpty) ...[
          const SizedBox(height: 18),
          const Text(
            'Khu vực giao hàng Konni Mart Cam Ranh',
            style: TextStyle(
                fontSize: 15, fontWeight: FontWeight.w800, color: inkDark),
          ),
          const SizedBox(height: 4),
          const Text(
            'Chạm vào phường / xã để đặt làm khu vực giao hàng tạm thời.',
            style: TextStyle(fontSize: 12.5, color: inkMuted),
          ),
          const SizedBox(height: 10),
          Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xfff1e8ea)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < zones.length; i++) ...[
                  if (i > 0)
                    const Divider(
                        height: 1,
                        indent: 16,
                        endIndent: 16,
                        color: Color(0xfff3ecef)),
                  _zoneTile(context, zones[i], str(zones[i]['id']) == currentId),
                ],
              ],
            ),
          ),
        ],
      ],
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
    final eta = str(zone['eta_text']);
    final parts = <String>[
      if (fee != null) fee == 0 ? 'Miễn phí giao' : 'Phí giao ${vnd(fee)}',
      if (freeAt != null && freeAt > 0) 'Freeship từ ${vnd(freeAt)}',
      if (eta.isNotEmpty) eta,
    ];
    return ListTile(
      onTap: () async {
        await widget.shop.selectDeliveryArea(zone);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content:
                    Text('Đã chọn khu vực giao hàng: ${str(zone['name'])}')),
          );
        }
      },
      leading: Icon(
        selected ? Icons.check_circle_rounded : Icons.location_on_outlined,
        color: selected ? brand : inkMuted,
        size: 21,
      ),
      title: Text(
        str(zone['name']),
        style: TextStyle(
          fontSize: 14,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          color: selected ? brand : inkDark,
        ),
      ),
      subtitle: parts.isNotEmpty
          ? Text(parts.join(' · '),
              style: const TextStyle(fontSize: 12, color: inkMuted))
          : null,
      trailing: selected
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xfffdecef),
                borderRadius: BorderRadius.circular(99),
              ),
              child: const Text('Đang chọn',
                  style: TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w700, color: brand)),
            )
          : null,
    );
  }

  Widget _addressCard(Json addr) {
    final isDefault = addr['isDefault'] == true;
    final fullAddress = [
      str(addr['streetLine']),
      str(addr['wardName']),
      str(addr['districtName']),
      str(addr['provinceName']),
    ].where((s) => s.isNotEmpty).join(', ');
    final note = str(addr['deliveryNote']);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDefault ? brand.withValues(alpha: .45) : const Color(0xfff1e8ea),
          width: isDefault ? 1.2 : 0.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xfffdecef),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  str(addr['label']).isEmpty ? 'Nhà riêng' : str(addr['label']),
                  style: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w700, color: brand),
                ),
              ),
              if (isDefault)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: brand,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: const Text(
                    'Mặc định',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${str(addr['recipientName'])}  ·  ${str(addr['recipientPhone'])}',
            style: const TextStyle(
                fontSize: 14.5, fontWeight: FontWeight.w700, color: inkDark),
          ),
          const SizedBox(height: 4),
          Text(
            fullAddress,
            style: const TextStyle(fontSize: 13, height: 1.35, color: inkMuted),
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Ghi chú: $note',
              style: const TextStyle(
                  fontSize: 12, fontStyle: FontStyle.italic, color: inkMuted),
            ),
          ],
          const SizedBox(height: 10),
          const Divider(height: 1, color: Color(0xfff3ecef)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              if (!isDefault)
                TextButton.icon(
                  onPressed: () => _setDefault(addr),
                  style: TextButton.styleFrom(
                    foregroundColor: brand,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.check_circle_outline, size: 16),
                  label: const Text('Đặt mặc định',
                      style: TextStyle(fontSize: 12.5)),
                ),
              TextButton.icon(
                onPressed: () => _openEditor(existing: addr),
                style: TextButton.styleFrom(
                  foregroundColor: inkDark,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Sửa', style: TextStyle(fontSize: 12.5)),
              ),
              TextButton.icon(
                onPressed: () => _delete(addr),
                style: TextButton.styleFrom(
                  foregroundColor: inkMuted,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: const Text('Xóa', style: TextStyle(fontSize: 12.5)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AddressEditorSheet extends StatefulWidget {
  const _AddressEditorSheet({required this.shop, this.existing});
  final Shop shop;
  final Json? existing;

  @override
  State<_AddressEditorSheet> createState() => _AddressEditorSheetState();
}

class _AddressEditorSheetState extends State<_AddressEditorSheet> {
  late String _label;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _streetCtrl;
  late final TextEditingController _wardCtrl;
  late final TextEditingController _districtCtrl;
  late final TextEditingController _noteCtrl;
  String? _selectedZoneId;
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
    _wardCtrl = TextEditingController(
      text: str(e?['wardName']).isNotEmpty
          ? str(e?['wardName'])
          : str(widget.shop.deliveryPreference?['name']),
    );
    _districtCtrl = TextEditingController(
      text: str(e?['districtName']).isEmpty
          ? 'TP. Cam Ranh'
          : str(e?['districtName']),
    );
    _noteCtrl = TextEditingController(text: str(e?['deliveryNote']));
    _selectedZoneId = str(e?['deliveryZoneId']).isEmpty
        ? null
        : str(e?['deliveryZoneId']);
    _isDefault = e?['isDefault'] == true || widget.shop.memberAddresses.isEmpty;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _streetCtrl.dispose();
    _wardCtrl.dispose();
    _districtCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.shop.saveMemberAddress(
        {
          'label': _label,
          'recipientName': _nameCtrl.text.trim(),
          'recipientPhone': _phoneCtrl.text.trim(),
          'streetLine': _streetCtrl.text.trim(),
          'wardName': _wardCtrl.text.trim(),
          'districtName': _districtCtrl.text.trim(),
          'provinceName': 'Khánh Hòa',
          if (_selectedZoneId != null) 'deliveryZoneId': _selectedZoneId,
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

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final zones = (widget.shop.catalog?.deliveryZones ?? [])
        .where((z) => z['active'] != false)
        .toList();
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.existing == null
                  ? 'Thêm địa chỉ giao hàng'
                  : 'Sửa địa chỉ giao hàng',
              style: const TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w800, color: inkDark),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final lbl in const ['Nhà riêng', 'Công ty', 'Nhà nội/ngoại'])
                  ChoiceChip(
                    label: Text(lbl),
                    selected: _label == lbl,
                    selectedColor: const Color(0xfffdecef),
                    labelStyle: TextStyle(
                      color: _label == lbl ? brand : inkDark,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (_) => setState(() => _label = lbl),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('addr-recipient-name'),
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Tên người nhận'),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('addr-recipient-phone'),
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration:
                  const InputDecoration(labelText: 'Số điện thoại người nhận'),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('addr-street-line'),
              controller: _streetCtrl,
              decoration: const InputDecoration(
                labelText: 'Số nhà, tên đường',
                hintText: 'Ví dụ: 35 Đường 22/8',
              ),
            ),
            const SizedBox(height: 10),
            if (zones.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                value: zones.any((z) => str(z['id']) == _selectedZoneId)
                    ? _selectedZoneId
                    : null,
                decoration: const InputDecoration(
                    labelText: 'Chọn khu vực giao hàng (tùy chọn)'),
                items: [
                  for (final z in zones)
                    DropdownMenuItem(
                      value: str(z['id']),
                      child: Text(str(z['name']), overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (val) {
                  final zone =
                      zones.where((z) => str(z['id']) == val).firstOrNull;
                  setState(() {
                    _selectedZoneId = val;
                    if (zone != null) _wardCtrl.text = str(zone['name']);
                  });
                },
              ),
              const SizedBox(height: 10),
            ],
            TextField(
              key: const Key('addr-ward-name'),
              controller: _wardCtrl,
              decoration: const InputDecoration(labelText: 'Phường / Xã'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _districtCtrl,
              decoration: const InputDecoration(labelText: 'Thành phố / Huyện'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _noteCtrl,
              decoration: const InputDecoration(
                  labelText: 'Ghi chú giao hàng (tùy chọn)'),
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeColor: brand,
              value: _isDefault,
              onChanged: _busy ? null : (v) => setState(() => _isDefault = v),
              title: const Text('Đặt làm địa chỉ mặc định',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
            ),
            if (_error != null) ...[
              const SizedBox(height: 6),
              Text(_error!,
                  style: const TextStyle(
                      fontSize: 13, color: brand, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('addr-save-btn'),
              onPressed: _busy ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: brand,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              child: Text(_busy ? 'Đang lưu…' : 'Lưu địa chỉ',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}

class LoyaltyPage extends StatelessWidget {
  const LoyaltyPage({super.key, required this.shop});
  final Shop shop;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: shop,
      builder: (context, _) {
        final signedIn = shop.isMemberSignedIn;
        final loyalty = shop.memberLoyalty ?? const <String, dynamic>{};
        final points = loyalty['pointsBalance'] is int
            ? loyalty['pointsBalance'] as int
            : 0;
        final pointVal = loyalty['pointValueVnd'] is int
            ? loyalty['pointValueVnd'] as int
            : 1000;
        final lifetimeSpent = loyalty['lifetimeSpentVnd'] is num
            ? (loyalty['lifetimeSpentVnd'] as num).toInt()
            : 0;
        final tier = object(loyalty['tier']);
        final nextTier =
            loyalty['nextTier'] is Map ? object(loyalty['nextTier']) : null;
        final ledger = rows(loyalty['ledger']);
        final tierName =
            str(tier['name']).isEmpty ? 'Thành viên' : str(tier['name']);
        final bonusRate =
            tier['bonusRate'] is num ? (tier['bonusRate'] as num).toDouble() : 1.0;

        final nextMinSpend = nextTier != null && nextTier['minSpend'] is num
            ? (nextTier['minSpend'] as num).toInt()
            : 0;
        final progress = nextMinSpend > 0
            ? (lifetimeSpent / nextMinSpend).clamp(0.0, 1.0)
            : 1.0;

        return Scaffold(
          backgroundColor: const Color(0xfffaf7f8),
          appBar: AppBar(
            title: const Text('Tích điểm & Hạng thành viên',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
          ),
          body: !signedIn
              ? _guestLoyaltyView(context)
              : RefreshIndicator(
                  color: brand,
                  onRefresh: () => shop.refreshMember(),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xffc8102e), Color(0xff8e0b22)],
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x28c8102e),
                              blurRadius: 16,
                              offset: Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: .18),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    'KONNI MEMBER · ${tierName.toUpperCase()}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ),
                                Text(
                                  'Hệ số x${bonusRate.toStringAsFixed(1)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xffffd6de),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              '$points điểm',
                              style: const TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Giá trị quy đổi tương đương ${vnd(points * pointVal)}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: Color(0xffffe2e8),
                              ),
                            ),
                            const SizedBox(height: 16),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 7,
                                backgroundColor:
                                    Colors.white.withValues(alpha: .22),
                                valueColor: const AlwaysStoppedAnimation(
                                    Color(0xffffd56b)),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              nextTier != null
                                  ? 'Chi tiêu tích lũy ${vnd(lifetimeSpent)} · Còn ${vnd((nextMinSpend - lifetimeSpent).clamp(0, nextMinSpend))} để lên ${str(nextTier['name'])}'
                                  : 'Bạn đang ở hạng cao nhất (${vnd(lifetimeSpent)})',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xffffe9ee),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Lịch sử tích & đổi điểm',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: inkDark),
                      ),
                      const SizedBox(height: 10),
                      if (ledger.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xfff1e8ea)),
                          ),
                          child: const Text(
                            'Chưa có giao dịch điểm nào. Điểm sẽ được cộng tự động khi đơn hàng hoàn tất.',
                            style: TextStyle(fontSize: 13, color: inkMuted),
                          ),
                        )
                      else
                        Material(
                          color: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: const BorderSide(color: Color(0xfff1e8ea)),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              for (var i = 0; i < ledger.length; i++) ...[
                                if (i > 0)
                                  const Divider(
                                      height: 1,
                                      indent: 16,
                                      endIndent: 16,
                                      color: Color(0xfff3ecef)),
                                _ledgerRow(ledger[i]),
                              ],
                            ],
                          ),
                        ),
                      const SizedBox(height: 18),
                      _tiersInfoCard(),
                    ],
                  ),
                ),
        );
      },
    );
  }

  Widget _guestLoyaltyView(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xffc8102e), Color(0xff8e0b22)],
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x24c8102e),
                blurRadius: 14,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .18),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: const Text(
                  'KONNI MEMBER · QUÀ THÀNH VIÊN MỚI',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Nhận ngay +50 điểm chào mừng',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '1 điểm = 1.000 ₫ · Trừ trực tiếp khi thanh toán đơn hàng nội địa Nhật & Mẹ Bé.',
                style: TextStyle(
                    fontSize: 12.5, height: 1.4, color: Color(0xffffe2e8)),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => showPhoneAuthSheet(context, shop),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: brand,
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Đăng nhập nhận +50 điểm',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _tiersInfoCard(),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xfff1e8ea)),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Cách tích & đổi điểm',
                style: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w800, color: inkDark),
              ),
              SizedBox(height: 10),
              _LoyaltyStepRow('1', 'Đăng nhập SĐT',
                  'Xác thực 1 lần để nhận ngay +50 điểm chào mừng.'),
              SizedBox(height: 8),
              _LoyaltyStepRow('2', 'Tích điểm tự động',
                  'Cộng điểm sau mỗi đơn hoàn tất theo hệ số hạng thành viên.'),
              SizedBox(height: 8),
              _LoyaltyStepRow('3', 'Đổi điểm giảm tiền',
                  'Quy đổi 1 điểm = 1.000 ₫ ngay tại màn hình thanh toán.'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _tiersInfoCard() {
    const tiers = [
      ('Thành viên', 'Từ 0 ₫', '×1.0 điểm', Color(0xfffdecef), brand),
      ('Hạng Bạc', 'Từ 2.000.000 ₫', '×1.2 điểm', Color(0xfff1f3f6), Color(0xff526071)),
      ('Hạng Vàng', 'Từ 5.000.000 ₫', '×1.5 điểm', Color(0xfffff6e0), Color(0xffa66f00)),
      ('Kim Cương', 'Từ 15.000.000 ₫', '×2.0 điểm', Color(0xffedf4ff), Color(0xff1c57b8)),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xfff1e8ea)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '4 hạng thành viên Konni Mart',
            style: TextStyle(
                fontSize: 15, fontWeight: FontWeight.w800, color: inkDark),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < tiers.length; i++) ...[
            if (i > 0) const Divider(height: 14, color: Color(0xfff4ecee)),
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: tiers[i].$4,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    tiers[i].$1,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: tiers[i].$5,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tiers[i].$2,
                    style: const TextStyle(fontSize: 12.5, color: inkMuted),
                  ),
                ),
                Text(
                  tiers[i].$3,
                  style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: inkDark),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _ledgerRow(Json entry) {
    final delta = entry['pointsDelta'] is int
        ? entry['pointsDelta'] as int
        : (entry['points_delta'] is int ? entry['points_delta'] as int : 0);
    final positive = delta >= 0;
    final reason = str(entry['reason']).isEmpty
        ? (positive ? 'Cộng điểm đơn hàng' : 'Đổi điểm thanh toán')
        : str(entry['reason']);
    return ListTile(
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: positive ? const Color(0xffe9f7f0) : const Color(0xfffdecef),
          shape: BoxShape.circle,
        ),
        child: Icon(
          positive ? Icons.add_rounded : Icons.remove_rounded,
          color: positive ? const Color(0xff249e6b) : brand,
          size: 20,
        ),
      ),
      title: Text(reason,
          style: const TextStyle(
              fontSize: 13.5, fontWeight: FontWeight.w600, color: inkDark)),
      subtitle: str(entry['orderId']).isNotEmpty
          ? Text('Đơn ${str(entry['orderId'])}',
              style: const TextStyle(fontSize: 12, color: inkMuted))
          : null,
      trailing: Text(
        '${positive ? '+' : ''}$delta điểm',
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w800,
          color: positive ? const Color(0xff249e6b) : brand,
        ),
      ),
    );
  }
}

class _LoyaltyStepRow extends StatelessWidget {
  const _LoyaltyStepRow(this.step, this.title, this.desc);
  final String step;
  final String title;
  final String desc;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: const BoxDecoration(
              color: Color(0xfffdecef),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                step,
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w800, color: brand),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: inkDark)),
                const SizedBox(height: 1),
                Text(desc,
                    style: const TextStyle(
                        fontSize: 12.5, height: 1.35, color: inkMuted)),
              ],
            ),
          ),
        ],
      );
}

class PromotionsPage extends StatelessWidget {
  const PromotionsPage({super.key, required this.shop});
  final Shop shop;

  @override
  Widget build(BuildContext context) {
    final promos = shop.catalog?.promotions ?? const <Json>[];
    return Scaffold(
      backgroundColor: const Color(0xfffaf7f8),
      appBar: AppBar(
        title: const Text('Ưu đãi & Mã giảm giá',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
      ),
      body: promos.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Hiện chưa có mã giảm giá nào đang mở. Hãy quay lại sau nhé!',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: inkMuted),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: promos.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final promo = promos[index];
                final code = str(promo['code']);
                final name = str(promo['name']).isEmpty
                    ? 'Ưu đãi Konni Mart'
                    : str(promo['name']);
                final desc = str(promo['description']);
                final applied =
                    code.isNotEmpty && shop.coupon.toUpperCase() == code.toUpperCase();
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: applied ? brand : const Color(0xfff1e8ea),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: const Color(0xfffdecef),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.confirmation_number_outlined,
                            color: brand, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name,
                                style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: inkDark)),
                            if (code.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text('Mã: $code',
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: brand)),
                            ],
                            if (desc.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(desc,
                                  style: const TextStyle(
                                      fontSize: 12, color: inkMuted)),
                            ],
                          ],
                        ),
                      ),
                      if (code.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        FilledButton.tonal(
                          onPressed: () async {
                            await shop.setCoupon(code);
                            await Clipboard.setData(ClipboardData(text: code));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                    content: Text(
                                        'Đã áp dụng & sao chép mã $code vào giỏ hàng.')),
                              );
                            }
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor:
                                applied ? brand : const Color(0xfffdecef),
                            foregroundColor: applied ? Colors.white : brand,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            minimumSize: Size.zero,
                          ),
                          child: Text(applied ? 'Đang dùng' : 'Dùng mã',
                              style: const TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
    );
  }
}
