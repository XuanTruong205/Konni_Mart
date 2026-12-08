// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'purchase_ui.dart';
import 'shop.dart';

const _bgBand = Color(0xfff4f2f3);
const _hairline = Color(0xffece7e9);
const _fieldFill = Color(0xfff7f5f6);
const _fieldBorder = Color(0xffe4dde0);
const _charcoal = Color(0xff231c1e);
const _subText = Color(0xff756b6e);

InputDecoration _cleanInput({String? hintText}) => InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(fontSize: 14, color: Color(0xff9e9497)),
      filled: true,
      fillColor: _fieldFill,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _fieldBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _fieldBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _charcoal, width: 1.2),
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
            color: Color(0xff4a4144),
          ),
        ),
        const SizedBox(height: 6),
        field,
      ],
    );

Widget _sheetHeader(BuildContext context, String title, {String? subtitle}) =>
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: _charcoal,
                ),
              ),
              if (subtitle != null && subtitle.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 13, color: _subText),
                ),
              ],
            ],
          ),
        ),
        IconButton(
          onPressed: () => Navigator.maybePop(context),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 32, height: 32),
          icon: const Icon(Icons.close_rounded, size: 20, color: _subText),
        ),
      ],
    );

Future<bool> showPhoneAuthSheet(BuildContext context, Shop shop) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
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
      Navigator.pop(context, true);
      final parts = <String>[
        'Đăng nhập thành công',
        if (bonus > 0) '+$bonus điểm chào mừng',
        if (claimed > 0) 'đã liên kết $claimed đơn',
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
        padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sheetHeader(
              context,
              _stepOtp ? 'Nhập mã xác thực' : 'Đăng nhập bằng số điện thoại',
              subtitle: _stepOtp
                  ? 'Mã gồm 6 chữ số đã gửi tới $_phoneMasked'
                  : 'Đồng bộ đơn hàng, sổ địa chỉ và tích điểm thành viên.',
            ),
            const SizedBox(height: 20),
            if (!_stepOtp) ...[
              _labeledField(
                label: 'Số điện thoại',
                field: TextField(
                  key: const Key('member-auth-phone'),
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  decoration: _cleanInput(hintText: '0906 500 104'),
                ),
              ),
              const SizedBox(height: 14),
              _labeledField(
                label: 'Họ tên (không bắt buộc)',
                field: TextField(
                  key: const Key('member-auth-name'),
                  controller: _nameCtrl,
                  textInputAction: TextInputAction.done,
                  decoration: _cleanInput(hintText: 'Ví dụ: Lan Anh'),
                ),
              ),
            ] else ...[
              if (_demoOtp != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: _fieldFill,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _fieldBorder),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Mã thử nghiệm: $_demoOtp',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _charcoal,
                          ),
                        ),
                      ),
                      TextButton(
                        key: const Key('member-fill-demo-otp'),
                        onPressed: () =>
                            setState(() => _otpCtrl.text = _demoOtp!),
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
                      fontWeight: FontWeight.w700),
                  decoration:
                      _cleanInput(hintText: '••••••').copyWith(counterText: ''),
                ),
              ),
              const SizedBox(height: 6),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: brand,
                value: _claimGuestOrders,
                onChanged: _busy
                    ? null
                    : (v) => setState(() => _claimGuestOrders = v ?? true),
                title: const Text(
                  'Liên kết đơn hàng đã đặt trên máy này',
                  style: TextStyle(fontSize: 13, color: _charcoal),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(
                    fontSize: 13, color: brand, fontWeight: FontWeight.w500),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton(
              key: Key(
                  _stepOtp ? 'member-verify-otp-btn' : 'member-send-otp-btn'),
              onPressed: _busy ? null : (_stepOtp ? _verifyOtp : _requestOtp),
              style: FilledButton.styleFrom(
                elevation: 0,
                backgroundColor: brand,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : Text(
                      _stepOtp ? 'Xác nhận' : 'Tiếp tục',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600),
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
                    style: TextButton.styleFrom(foregroundColor: _subText),
                    child: const Text('Đổi số điện thoại'),
                  ),
                  TextButton(
                    onPressed: _busy ? null : _requestOtp,
                    style: TextButton.styleFrom(foregroundColor: brand),
                    child: const Text('Gửi lại mã'),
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
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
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
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sheetHeader(context, 'Thông tin cá nhân'),
            const SizedBox(height: 18),
            _labeledField(
              label: 'Họ và tên',
              field: TextField(
                controller: _nameCtrl,
                decoration: _cleanInput(hintText: 'Nhập tên của bạn'),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Xử lý mặc định khi sản phẩm hết hàng',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xff4a4144),
              ),
            ),
            const SizedBox(height: 4),
            for (final opt in const [
              ('remove_item', 'Bỏ món hết, giao các món còn lại'),
              ('ask_me', 'Gọi hoặc nhắn Zalo xác nhận trước'),
              ('substitute_preapproved', 'Đổi sang quy cách tương đương'),
            ])
              RadioListTile<String>(
                contentPadding: EdgeInsets.zero,
                dense: true,
                activeColor: brand,
                value: opt.$1,
                groupValue: _oosAction,
                onChanged: _busy
                    ? null
                    : (v) => setState(() => _oosAction = v ?? 'remove_item'),
                title: Text(opt.$2,
                    style: const TextStyle(fontSize: 13.5, color: _charcoal)),
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(fontSize: 13, color: brand)),
            ],
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _busy ? null : _save,
              style: FilledButton.styleFrom(
                elevation: 0,
                backgroundColor: brand,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: Text(_busy ? 'Đang lưu…' : 'Lưu thay đổi',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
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
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (context) =>
          _AddressEditorSheet(shop: widget.shop, existing: existing),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(existing == null
              ? 'Đã thêm địa chỉ giao hàng.'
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
          const SnackBar(content: Text('Đã xóa địa chỉ.')),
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
          backgroundColor: _bgBand,
          appBar: AppBar(
            title: const Text('Sổ địa chỉ',
                style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            bottom: const PreferredSize(
              preferredSize: Size.fromHeight(1),
              child: Divider(height: 1, color: _hairline),
            ),
          ),
          body: !signedIn
              ? _guestAddressView(context)
              : RefreshIndicator(
                  color: brand,
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 96),
                    children: [
                      if (_loading)
                        const LinearProgressIndicator(
                            minHeight: 2, color: brand, backgroundColor: blush),
                      if (_error != null)
                        Container(
                          color: Colors.white,
                          padding: const EdgeInsets.all(16),
                          child: Text(_error!,
                              style: const TextStyle(color: brand)),
                        ),
                      if (!_loading && addresses.isEmpty)
                        Container(
                          color: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 24, vertical: 40),
                          child: const Column(
                            children: [
                              Icon(Icons.location_on_outlined,
                                  size: 32, color: _subText),
                              SizedBox(height: 10),
                              Text(
                                'Chưa có địa chỉ đã lưu',
                                style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: _charcoal),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Thêm địa chỉ nhận hàng để đặt đơn nhanh hơn.',
                                textAlign: TextAlign.center,
                                style:
                                    TextStyle(fontSize: 13, color: _subText),
                              ),
                            ],
                          ),
                        )
                      else
                        Material(
                          color: Colors.white,
                          child: Column(
                            children: [
                              for (var i = 0; i < addresses.length; i++) ...[
                                if (i > 0)
                                  const Divider(height: 1, color: _hairline),
                                _addressRow(addresses[i]),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
          bottomNavigationBar: signedIn
              ? Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: _hairline)),
                  ),
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                      child: FilledButton(
                        key: const Key('member-add-address-btn'),
                        onPressed: () => _openEditor(),
                        style: FilledButton.styleFrom(
                          elevation: 0,
                          backgroundColor: brand,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(double.infinity, 46),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('Thêm địa chỉ mới',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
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
    final currentId = str(widget.shop.deliveryPreference?['id']);
    return ListView(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Lưu nhiều địa chỉ giao hàng',
                style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: _charcoal),
              ),
              const SizedBox(height: 4),
              const Text(
                'Đăng nhập số điện thoại để lưu địa chỉ nhà riêng, công ty và tự điền khi thanh toán.',
                style: TextStyle(fontSize: 13, height: 1.4, color: _subText),
              ),
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: () async {
                  final ok = await showPhoneAuthSheet(context, widget.shop);
                  if (ok) await _load();
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: brand,
                  side: const BorderSide(color: brand),
                  minimumSize: const Size(0, 42),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('Đăng nhập bằng SĐT',
                    style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
        if (zones.isNotEmpty) ...[
          const SizedBox(height: 8),
          Material(
            color: Colors.white,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
                  child: Text(
                    'Khu vực giao hàng tại Cam Ranh',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _subText),
                  ),
                ),
                for (var i = 0; i < zones.length; i++) ...[
                  if (i > 0)
                    const Divider(
                        height: 1, indent: 16, endIndent: 16, color: _hairline),
                  _zoneTile(
                      context, zones[i], str(zones[i]['id']) == currentId),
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
      if (fee != null) fee == 0 ? 'Miễn phí giao' : 'Phí ${vnd(fee)}',
      if (freeAt != null && freeAt > 0) 'Freeship từ ${vnd(freeAt)}',
      if (eta.isNotEmpty) eta,
    ];
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      onTap: () async {
        await widget.shop.selectDeliveryArea(zone);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Đã chọn khu vực: ${str(zone['name'])}')),
          );
        }
      },
      title: Text(
        str(zone['name']),
        style: TextStyle(
          fontSize: 14,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? brand : _charcoal,
        ),
      ),
      subtitle: parts.isNotEmpty
          ? Text(parts.join(' · '),
              style: const TextStyle(fontSize: 12, color: _subText))
          : null,
      trailing: selected
          ? const Icon(Icons.check_rounded, color: brand, size: 20)
          : null,
    );
  }

  Widget _addressRow(Json addr) {
    final isDefault = addr['isDefault'] == true;
    final fullAddress = [
      str(addr['streetLine']),
      str(addr['wardName']),
      str(addr['districtName']),
      str(addr['provinceName']),
    ].where((s) => s.isNotEmpty).join(', ');
    final note = str(addr['deliveryNote']);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                str(addr['recipientName']),
                style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: _charcoal),
              ),
              Text(
                str(addr['recipientPhone']),
                style: const TextStyle(fontSize: 13.5, color: _subText),
              ),
              if (isDefault)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    border: Border.all(color: brand),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'Mặc định',
                    style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: brand),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${str(addr['label']).isEmpty ? 'Nhà riêng' : str(addr['label'])} · $fullAddress',
            style: const TextStyle(fontSize: 13, height: 1.4, color: _subText),
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text('Ghi chú: $note',
                style: const TextStyle(fontSize: 12, color: _subText)),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            children: [
              if (!isDefault)
                GestureDetector(
                  onTap: () => _setDefault(addr),
                  child: const Text('Đặt mặc định',
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: brand)),
                ),
              GestureDetector(
                onTap: () => _openEditor(existing: addr),
                child: const Text('Sửa',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _charcoal)),
              ),
              GestureDetector(
                onTap: () => _delete(addr),
                child: const Text('Xóa',
                    style: TextStyle(fontSize: 12.5, color: _subText)),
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
        padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sheetHeader(
              context,
              widget.existing == null ? 'Thêm địa chỉ mới' : 'Sửa địa chỉ',
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              children: [
                for (final lbl in const ['Nhà riêng', 'Công ty', 'Khác'])
                  ChoiceChip(
                    label: Text(lbl),
                    selected: _label == lbl,
                    showCheckmark: false,
                    backgroundColor: _fieldFill,
                    selectedColor: _charcoal,
                    side: BorderSide(
                      color: _label == lbl ? _charcoal : _fieldBorder,
                    ),
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      color: _label == lbl ? Colors.white : _charcoal,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (_) => setState(() => _label = lbl),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            _labeledField(
              label: 'Người nhận',
              field: TextField(
                key: const Key('addr-recipient-name'),
                controller: _nameCtrl,
                decoration: _cleanInput(hintText: 'Họ và tên người nhận'),
              ),
            ),
            const SizedBox(height: 12),
            _labeledField(
              label: 'Số điện thoại nhận hàng',
              field: TextField(
                key: const Key('addr-recipient-phone'),
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: _cleanInput(hintText: '0906 500 104'),
              ),
            ),
            const SizedBox(height: 12),
            _labeledField(
              label: 'Số nhà, tên đường',
              field: TextField(
                key: const Key('addr-street-line'),
                controller: _streetCtrl,
                decoration: _cleanInput(hintText: 'Ví dụ: 35 Đường 22/8'),
              ),
            ),
            const SizedBox(height: 12),
            if (zones.isNotEmpty) ...[
              _labeledField(
                label: 'Khu vực giao hàng',
                field: DropdownButtonFormField<String>(
                  value: zones.any((z) => str(z['id']) == _selectedZoneId)
                      ? _selectedZoneId
                      : null,
                  decoration: _cleanInput(hintText: 'Chọn phường / xã'),
                  items: [
                    for (final z in zones)
                      DropdownMenuItem(
                        value: str(z['id']),
                        child: Text(str(z['name']),
                            overflow: TextOverflow.ellipsis),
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
              ),
              const SizedBox(height: 12),
            ],
            _labeledField(
              label: 'Phường / Xã',
              field: TextField(
                key: const Key('addr-ward-name'),
                controller: _wardCtrl,
                decoration: _cleanInput(hintText: 'Phường Cam Linh'),
              ),
            ),
            const SizedBox(height: 12),
            _labeledField(
              label: 'Thành phố / Huyện',
              field: TextField(
                controller: _districtCtrl,
                decoration: _cleanInput(hintText: 'TP. Cam Ranh'),
              ),
            ),
            const SizedBox(height: 12),
            _labeledField(
              label: 'Ghi chú (không bắt buộc)',
              field: TextField(
                controller: _noteCtrl,
                decoration: _cleanInput(hintText: 'Gọi trước khi giao…'),
              ),
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeColor: brand,
              value: _isDefault,
              onChanged: _busy ? null : (v) => setState(() => _isDefault = v),
              title: const Text('Đặt làm địa chỉ mặc định',
                  style: TextStyle(fontSize: 13.5, color: _charcoal)),
            ),
            if (_error != null) ...[
              const SizedBox(height: 6),
              Text(_error!, style: const TextStyle(fontSize: 13, color: brand)),
            ],
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('addr-save-btn'),
              onPressed: _busy ? null : _save,
              style: FilledButton.styleFrom(
                elevation: 0,
                backgroundColor: brand,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: Text(_busy ? 'Đang lưu…' : 'Lưu địa chỉ',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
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
          backgroundColor: _bgBand,
          appBar: AppBar(
            title: const Text('Điểm thành viên',
                style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            bottom: const PreferredSize(
              preferredSize: Size.fromHeight(1),
              child: Divider(height: 1, color: _hairline),
            ),
          ),
          body: !signedIn
              ? _guestLoyaltyView(context)
              : RefreshIndicator(
                  color: brand,
                  onRefresh: () => shop.refreshMember(),
                  child: ListView(
                    children: [
                      Container(
                        color: Colors.white,
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                Text(
                                  tierName.toUpperCase(),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.6,
                                    color: brand,
                                  ),
                                ),
                                Text(
                                  'Hệ số tích điểm ×${bonusRate.toStringAsFixed(1)}',
                                  style: const TextStyle(
                                      fontSize: 12, color: _subText),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '$points điểm',
                              style: const TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.5,
                                color: _charcoal,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Tương đương ${vnd(points * pointVal)} khi đổi tại bước thanh toán',
                              style: const TextStyle(
                                  fontSize: 13, color: _subText),
                            ),
                            const SizedBox(height: 14),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 5,
                                backgroundColor: _hairline,
                                valueColor: const AlwaysStoppedAnimation(brand),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              nextTier != null
                                  ? 'Đã chi tiêu ${vnd(lifetimeSpent)} · Còn ${vnd((nextMinSpend - lifetimeSpent).clamp(0, nextMinSpend))} để đạt ${str(nextTier['name'])}'
                                  : 'Bạn đang ở hạng cao nhất (${vnd(lifetimeSpent)})',
                              style: const TextStyle(
                                  fontSize: 12, color: _subText),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Material(
                        color: Colors.white,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
                              child: Text(
                                'Lịch sử điểm',
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: _subText),
                              ),
                            ),
                            if (ledger.isEmpty)
                              const Padding(
                                padding: EdgeInsets.fromLTRB(16, 8, 16, 20),
                                child: Text(
                                  'Chưa có giao dịch điểm nào.',
                                  style:
                                      TextStyle(fontSize: 13, color: _subText),
                                ),
                              )
                            else
                              for (var i = 0; i < ledger.length; i++) ...[
                                if (i > 0)
                                  const Divider(
                                      height: 1,
                                      indent: 16,
                                      endIndent: 16,
                                      color: _hairline),
                                _ledgerRow(ledger[i]),
                              ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      _tiersSection(),
                    ],
                  ),
                ),
        );
      },
    );
  }

  Widget _guestLoyaltyView(BuildContext context) {
    return ListView(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'KONNI MEMBER',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: brand,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Tặng +50 điểm khi đăng nhập lần đầu',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: _charcoal,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Quy đổi 1 điểm = 1.000 ₫, trừ trực tiếp vào đơn hàng tiếp theo.',
                style: TextStyle(fontSize: 13, height: 1.4, color: _subText),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => showPhoneAuthSheet(context, shop),
                style: FilledButton.styleFrom(
                  elevation: 0,
                  backgroundColor: brand,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 46),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('Đăng nhập bằng SĐT',
                    style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _tiersSection(),
      ],
    );
  }

  Widget _tiersSection() {
    const tiers = [
      ('Thành viên', 'Chi tiêu từ 0 ₫', '×1.0'),
      ('Hạng Bạc', 'Chi tiêu từ 2.000.000 ₫', '×1.2'),
      ('Hạng Vàng', 'Chi tiêu từ 5.000.000 ₫', '×1.5'),
      ('Kim Cương', 'Chi tiêu từ 15.000.000 ₫', '×2.0'),
    ];
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Hạng thành viên & hệ số tích điểm',
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w700, color: _subText),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < tiers.length; i++) ...[
            if (i > 0) const Divider(height: 16, color: _hairline),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tiers[i].$1,
                          style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: _charcoal)),
                      Text(tiers[i].$2,
                          style:
                              const TextStyle(fontSize: 12, color: _subText)),
                    ],
                  ),
                ),
                Text(
                  tiers[i].$3,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700, color: brand),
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
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      title: Text(reason,
          style: const TextStyle(
              fontSize: 13.5, fontWeight: FontWeight.w500, color: _charcoal)),
      subtitle: str(entry['orderId']).isNotEmpty
          ? Text('Đơn ${str(entry['orderId'])}',
              style: const TextStyle(fontSize: 12, color: _subText))
          : null,
      trailing: Text(
        '${positive ? '+' : ''}$delta',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: positive ? const Color(0xff1f8a5b) : brand,
        ),
      ),
    );
  }
}

class PromotionsPage extends StatelessWidget {
  const PromotionsPage({super.key, required this.shop});
  final Shop shop;

  @override
  Widget build(BuildContext context) {
    final promos = shop.catalog?.promotions ?? const <Json>[];
    return Scaffold(
      backgroundColor: _bgBand,
      appBar: AppBar(
        title: const Text('Ưu đãi & Mã giảm giá',
            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: _hairline),
        ),
      ),
      body: promos.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Hiện chưa có mã giảm giá nào.',
                  style: TextStyle(fontSize: 14, color: _subText),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: promos.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: _hairline),
              itemBuilder: (context, index) {
                final promo = promos[index];
                final code = str(promo['code']);
                final name = str(promo['name']).isEmpty
                    ? 'Ưu đãi Konni Mart'
                    : str(promo['name']);
                final desc = str(promo['description']);
                final applied = code.isNotEmpty &&
                    shop.coupon.toUpperCase() == code.toUpperCase();
                return Container(
                  color: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name,
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: _charcoal)),
                            if (code.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(code,
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: brand)),
                            ],
                            if (desc.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(desc,
                                  style: const TextStyle(
                                      fontSize: 12, color: _subText)),
                            ],
                          ],
                        ),
                      ),
                      if (code.isNotEmpty) ...[
                        const SizedBox(width: 12),
                        OutlinedButton(
                          onPressed: () async {
                            await shop.setCoupon(code);
                            await Clipboard.setData(ClipboardData(text: code));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                    content: Text('Đã áp dụng mã $code.')),
                              );
                            }
                          },
                          style: OutlinedButton.styleFrom(
                            backgroundColor:
                                applied ? brand : Colors.transparent,
                            foregroundColor: applied ? Colors.white : brand,
                            side: const BorderSide(color: brand),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            minimumSize: Size.zero,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                          child: Text(applied ? 'Đang dùng' : 'Dùng mã',
                              style: const TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w600)),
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
