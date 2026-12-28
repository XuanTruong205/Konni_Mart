// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'catalog.dart' show ProductImage;
import 'order_history_ui.dart';
import 'orders.dart' show OrderDetailPage;
import 'purchase_ui.dart';
import 'shop.dart';

const _lookupHistoryPrefKey = 'konni_order_lookup_history_v1';

enum LookupCodeMode { orderId, trackingCode }

class _LookupHistoryItem {
  const _LookupHistoryItem({
    required this.code,
    required this.orderId,
    required this.statusLabel,
    required this.maskedPhone,
    required this.savedAt,
  });

  final String code;
  final String orderId;
  final String statusLabel;
  final String maskedPhone;
  final String savedAt;

  Map<String, dynamic> toJson() => {
        'code': code,
        'orderId': orderId,
        'statusLabel': statusLabel,
        'maskedPhone': maskedPhone,
        'savedAt': savedAt,
      };

  static _LookupHistoryItem? fromJson(Object? raw) {
    final map = object(raw);
    final code = str(map['code']).trim();
    final ordId = str(map['orderId']).trim();
    if (code.isEmpty || ordId.isEmpty) return null;
    return _LookupHistoryItem(
      code: code,
      orderId: ordId,
      statusLabel: str(map['statusLabel']),
      maskedPhone: str(map['maskedPhone']),
      savedAt: str(map['savedAt']),
    );
  }
}

class OrderLookupPage extends StatefulWidget {
  const OrderLookupPage({
    super.key,
    required this.shop,
    this.initialCode = '',
  });

  final Shop shop;
  final String initialCode;

  @override
  State<OrderLookupPage> createState() => _OrderLookupPageState();
}

class _OrderLookupPageState extends State<OrderLookupPage> {
  final _codeCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  LookupCodeMode _mode = LookupCodeMode.orderId;
  bool _busy = false;
  bool _expandItems = false;
  String? _error;
  Json? _result;
  List<_LookupHistoryItem> _history = const [];

  @override
  void initState() {
    super.initState();
    final initial = widget.initialCode.trim().toUpperCase();
    if (initial.isNotEmpty) {
      _codeCtrl.text = initial;
      if (!RegExp(r'^KM\d{6}-\d+$').hasMatch(initial)) {
        _mode = LookupCodeMode.trackingCode;
      }
    }
    final memberPhone = _normalizeVnPhone(str(widget.shop.memberCustomer?['phone']));
    if (memberPhone.isNotEmpty) {
      _phoneCtrl.text = memberPhone;
    }
    _loadHistory();
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _phoneCtrl.dispose();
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

  static String _maskPhone(String phone) {
    if (phone.length < 7) return phone;
    return '${phone.substring(0, 3)}***${phone.substring(phone.length - 4)}';
  }

  Future<void> _loadHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawList = prefs.getStringList(_lookupHistoryPrefKey) ?? const <String>[];
      final parsed = <_LookupHistoryItem>[];
      for (final raw in rawList) {
        try {
          final item = _LookupHistoryItem.fromJson(jsonDecode(raw));
          if (item != null) parsed.add(item);
        } catch (_) {
          // Skip corrupted entry cleanly
        }
      }
      if (mounted) {
        setState(() => _history = parsed.take(5).toList());
      }
    } catch (_) {
      // Ignore storage errors on restricted environments
    }
  }

  Future<void> _saveHistoryEntry({
    required String code,
    required Json order,
    required String phone,
  }) async {
    final ordId = orderId(order);
    if (ordId.isEmpty) return;
    final entry = _LookupHistoryItem(
      code: code,
      orderId: ordId,
      statusLabel: orderBadgeLabel(order),
      maskedPhone: _maskPhone(phone),
      savedAt: DateTime.now().toIso8601String(),
    );
    final updated = <_LookupHistoryItem>[
      entry,
      ..._history.where((h) => h.code != code && h.orderId != ordId),
    ].take(5).toList();
    if (mounted) setState(() => _history = updated);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _lookupHistoryPrefKey,
        updated.map((e) => jsonEncode(e.toJson())).toList(),
      );
    } catch (_) {
      // Non-fatal persistence error
    }
  }

  Future<void> _clearHistory() async {
    if (mounted) setState(() => _history = const []);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_lookupHistoryPrefKey);
    } catch (_) {
      // Non-fatal persistence error
    }
  }

  Future<void> _pasteCode() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = str(data?.text).trim().toUpperCase();
      if (text.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Bộ nhớ tạm chưa có mã để dán.')),
          );
        }
        return;
      }
      setState(() {
        _codeCtrl.text = text;
        _error = null;
        if (RegExp(r'^KM\d{6}-\d+$').hasMatch(text)) {
          _mode = LookupCodeMode.orderId;
        } else if (RegExp(r'^[A-Z0-9._-]{4,40}$').hasMatch(text)) {
          _mode = LookupCodeMode.trackingCode;
        }
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không đọc được nội dung từ bộ nhớ tạm.')),
        );
      }
    }
  }

  Future<void> _submit() async {
    final code = _codeCtrl.text.trim().toUpperCase();
    final phone = _normalizeVnPhone(_phoneCtrl.text);

    if (code.startsWith('LOCAL-')) {
      setState(() {
        _error =
            'Mã đơn thử trên thiết bị (LOCAL-...) không thể tra cứu trên hệ thống.';
      });
      return;
    }

    final isOrderCode = RegExp(r'^KM\d{6}-\d+$').hasMatch(code);
    final isTrackingCode = RegExp(r'^[A-Z0-9._-]{4,40}$').hasMatch(code);
    if (_mode == LookupCodeMode.orderId && !isOrderCode && !isTrackingCode) {
      setState(() {
        _error = 'Nhập đúng định dạng mã đơn (VD: KM261208-0001).';
      });
      return;
    }
    if (!isOrderCode && !isTrackingCode) {
      setState(() {
        _error = 'Nhập đúng mã đơn KM... hoặc mã vận đơn đối tác (4–40 ký tự).';
      });
      return;
    }
    if (!RegExp(r'^0[35789]\d{8}$').hasMatch(phone)) {
      setState(() {
        _error = 'Vui lòng nhập đủ 10 số điện thoại người nhận.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _expandItems = false;
    });

    try {
      final response = object(await widget.shop.api.request(
        '/orders/lookup-verify',
        body: {
          'lookupCode': code,
          'orderId': code,
          'recipientPhone': phone,
        },
        buyer: true,
      ));
      final order = object(response['order'] ?? response);
      if (!mounted) return;
      if (orderId(order).isEmpty) {
        throw const ApiError('Chưa xác minh được đơn hàng.');
      }
      setState(() {
        _result = order;
        _error = null;
      });
      await _saveHistoryEntry(code: code, order: order, phone: phone);
    } on ApiError catch (err) {
      if (mounted) {
        setState(() {
          _error = err.message;
          _result = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Chưa tra cứu được đơn hàng. Vui lòng kiểm tra mạng và thử lại.';
          _result = null;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openDetail(Json order) {
    final id = orderId(order);
    if (id.isEmpty) return;
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => OrderDetailPage(
          shop: widget.shop,
          id: id,
          initial: order,
        ),
      ),
    );
  }

  String _carrierLabel(String code) => switch (code.toLowerCase()) {
        'ghtk' => 'Giao Hàng Tiết Kiệm (GHTK)',
        'ghn' => 'Giao Hàng Nhanh (GHN)',
        'viettel_post' => 'Viettel Post',
        _ => code.isEmpty ? 'Đối tác vận chuyển' : code.toUpperCase(),
      };

  String _paymentLabel(String method) => switch (method.toLowerCase()) {
        'cod' => 'Thanh toán khi nhận (COD)',
        'vietqr' || 'vietqr_sepay' || 'bank_transfer' => 'Chuyển khoản VietQR',
        'momo' => 'Ví MoMo',
        'zalopay' => 'Ví ZaloPay',
        _ => method.isEmpty ? 'Thanh toán' : method.toUpperCase(),
      };

  String _paymentStatusText(String status) => switch (status.toLowerCase()) {
        'paid' || 'succeeded' => 'Đã thanh toán',
        'pending' || 'awaiting_payment' => 'Chờ thanh toán',
        'refunded' => 'Đã hoàn tiền',
        _ => 'Chưa thanh toán',
      };

  @override
  Widget build(BuildContext context) {
    final recent = widget.shop.recentOrders.take(4).toList();
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text(
          'Tra cứu đơn hàng',
          style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
        ),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Color(0xffe5e7eb)),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          _introBanner(),
          const SizedBox(height: 14),
          _formCard(),
          if (_result != null) ...[
            const SizedBox(height: 16),
            _resultCard(_result!),
          ],
          if (recent.isNotEmpty) ...[
            const SizedBox(height: 16),
            _recentOrdersSection(recent),
          ],
          if (_history.isNotEmpty) ...[
            const SizedBox(height: 16),
            _historySection(),
          ],
        ],
      ),
    );
  }

  Widget _introBanner() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xfff4f5f7),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: sakuraBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: Color(0xfffef3f2),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.local_shipping_outlined,
              color: brand,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kiểm tra hành trình đơn hàng',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: inkDark,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Hỗ trợ mã đơn Konni Mart (KM...) hoặc mã vận đơn GHTK, GHN, Viettel Post.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _formCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xffe5e7eb)),
        boxShadow: konniCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xfff4f5f7),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: sakuraBorder),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _modeTab(
                    mode: LookupCodeMode.orderId,
                    label: 'Mã đơn KM...',
                    icon: Icons.receipt_long_outlined,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _modeTab(
                    mode: LookupCodeMode.trackingCode,
                    label: 'Mã vận đơn',
                    icon: Icons.qr_code_2_rounded,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            _mode == LookupCodeMode.orderId
                ? 'Mã đơn hàng'
                : 'Mã vận đơn đối tác',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: inkDark,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            key: const Key('lookup-code-input'),
            controller: _codeCtrl,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {
              _error = null;
            }),
            decoration: InputDecoration(
              hintText: _mode == LookupCodeMode.orderId
                  ? 'VD: KM261208-0001'
                  : 'VD: S12345678 hoặc GHN...',
              hintStyle: const TextStyle(fontSize: 13.5, color: Color(0xff9ca3af)),
              prefixIcon: Icon(
                _mode == LookupCodeMode.orderId
                    ? Icons.confirmation_number_outlined
                    : Icons.local_shipping_outlined,
                size: 20,
                color: brand,
              ),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_codeCtrl.text.isNotEmpty)
                    IconButton(
                      tooltip: 'Xóa mã',
                      onPressed: () => setState(() {
                        _codeCtrl.clear();
                        _error = null;
                      }),
                      icon: const Icon(Icons.close_rounded,
                          size: 18, color: inkMuted),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: TextButton(
                      onPressed: _busy ? null : _pasteCode,
                      style: TextButton.styleFrom(
                        backgroundColor: const Color(0xfffef3f2),
                        foregroundColor: brand,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      child: const Text(
                        'Dán',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
              filled: true,
              fillColor: Colors.white,
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xffe5e7eb)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xffe5e7eb)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: brand, width: 1.3),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Số điện thoại người nhận',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: inkDark,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            key: const Key('lookup-phone-input'),
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            onChanged: (_) => setState(() {
              _error = null;
            }),
            decoration: InputDecoration(
              hintText: '0906 500 104',
              hintStyle: const TextStyle(fontSize: 13.5, color: Color(0xff9ca3af)),
              prefixIcon: const Icon(
                Icons.phone_outlined,
                size: 20,
                color: brand,
              ),
              suffixIcon: _phoneCtrl.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Xóa số điện thoại',
                      onPressed: () => setState(() {
                        _phoneCtrl.clear();
                        _error = null;
                      }),
                      icon: const Icon(Icons.close_rounded,
                          size: 18, color: inkMuted),
                    ),
              filled: true,
              fillColor: Colors.white,
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xffe5e7eb)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xffe5e7eb)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: brand, width: 1.3),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              key: const Key('lookup-error-banner'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xfffef3f2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xffe5e7eb)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(Icons.error_outline_rounded,
                        size: 18, color: brand),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                        color: brandDeep,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [KonniColors.brand, KonniColors.brandPressed],
              ),
              borderRadius: BorderRadius.circular(14),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x29d92d20),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: const Key('lookup-submit-btn'),
                onTap: _busy ? null : _submit,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  height: 48,
                  alignment: Alignment.center,
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.search_rounded,
                                color: Colors.white, size: 20),
                            SizedBox(width: 8),
                            Text(
                              'Tra cứu đơn hàng',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _modeTab({
    required LookupCodeMode mode,
    required String label,
    required IconData icon,
  }) {
    final selected = _mode == mode;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => setState(() {
          _mode = mode;
          _error = null;
        }),
        borderRadius: BorderRadius.circular(9),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x12d92d20),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? brand : inkMuted,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? brand : inkMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _resultCard(Json order) {
    final id = orderId(order);
    final created = orderEventDate(order['createdAt'] ?? order['created_at']);
    final group = orderGroup(order);
    final statuses = object(order['statuses']);
    final shipment = object(order['shipment']);
    final trackingCode = str(shipment['externalTrackingCode']).trim();
    final carrierCode = str(shipment['externalCarrier']).trim();
    final shipperName = str(shipment['shipperName']).trim();
    final lines = rows(order['lines'] ?? order['items']);
    final visibleLines = _expandItems ? lines : lines.take(2).toList();
    final amounts = object(order['amounts']);
    final agreedTotal = integer(object(amounts['agreed'])['payableVnd']);
    final fulfilledTotal = orderCardTotal(order);
    final paymentMethod = str(order['paymentMethod']);
    final paymentStatus = str(statuses['payment']);

    return Container(
      key: const Key('lookup-result-card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: sakuraBorder),
        boxShadow: konniCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'Đơn hàng #$id',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: inkDark,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () async {
                            await Clipboard.setData(ClipboardData(text: id));
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Đã sao chép mã $id')),
                              );
                            }
                          },
                          borderRadius: BorderRadius.circular(6),
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(Icons.copy_outlined,
                                size: 15, color: inkMuted),
                          ),
                        ),
                      ],
                    ),
                    if (created.isNotEmpty)
                      Text(
                        'Đặt lúc $created',
                        style: const TextStyle(fontSize: 11.5, color: inkMuted),
                      ),
                  ],
                ),
              ),
              OrderStatusBadge(order: order),
            ],
          ),
          const Divider(height: 22, color: sakuraBorder),
          if (group == OrderGroup.cancelled)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xfff4f5f7),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(Icons.cancel_outlined, color: inkMuted, size: 20),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Đơn hàng này đã hủy. Bạn có thể xem chi tiết để kiểm tra hoàn tiền (nếu có).',
                      style: TextStyle(fontSize: 12.5, color: inkMuted),
                    ),
                  ),
                ],
              ),
            )
          else
            OrderTrackingTimeline(order: order),
          if (trackingCode.isNotEmpty ||
              carrierCode.isNotEmpty ||
              shipperName.isNotEmpty) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xfff4f5f7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: sakuraBorder),
              ),
              child: Row(
                children: [
                  const Icon(Icons.local_shipping_outlined,
                      size: 20, color: brand),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          carrierCode.isNotEmpty
                              ? _carrierLabel(carrierCode)
                              : shipperName,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: inkDark,
                          ),
                        ),
                        if (trackingCode.isNotEmpty)
                          Text(
                            'Mã vận đơn: $trackingCode',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: brand,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (trackingCode.isNotEmpty)
                    IconButton(
                      tooltip: 'Sao chép mã vận đơn',
                      onPressed: () async {
                        await Clipboard.setData(
                            ClipboardData(text: trackingCode));
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content:
                                    Text('Đã sao chép vận đơn $trackingCode')),
                          );
                        }
                      },
                      icon: const Icon(Icons.copy_outlined,
                          size: 17, color: brand),
                    ),
                ],
              ),
            ),
          ],
          if (lines.isNotEmpty) ...[
            const Divider(height: 22, color: sakuraBorder),
            Text(
              'Sản phẩm trong đơn (${lines.length})',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: inkDark,
              ),
            ),
            const SizedBox(height: 8),
            for (final line in visibleLines) _lineRow(line),
            if (lines.length > 2)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () =>
                      setState(() => _expandItems = !_expandItems),
                  style: TextButton.styleFrom(
                    foregroundColor: brand,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                  ),
                  child: Text(
                    _expandItems
                        ? 'Thu gọn sản phẩm'
                        : '+ ${lines.length - 2} sản phẩm khác',
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
          ],
          const Divider(height: 22, color: sakuraBorder),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _paymentLabel(paymentMethod),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: inkDark,
                    ),
                  ),
                  Text(
                    _paymentStatusText(paymentStatus),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: paymentStatus == 'paid' ||
                              paymentStatus == 'succeeded'
                          ? const Color(0xff1f8a5b)
                          : inkMuted,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (agreedTotal > 0 && agreedTotal != fulfilledTotal)
                    Text(
                      'Đặt ${vnd(agreedTotal)}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        decoration: TextDecoration.lineThrough,
                        color: inkMuted,
                      ),
                    ),
                  Text(
                    vnd(fulfilledTotal),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: brand,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () => _openDetail(order),
                  style: FilledButton.styleFrom(
                    elevation: 0,
                    backgroundColor: brand,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text(
                    'Xem chi tiết đầy đủ',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: () => showOrderSupport(context, widget.shop),
                style: OutlinedButton.styleFrom(
                  foregroundColor: brand,
                  side: const BorderSide(color: sakuraBorder),
                  backgroundColor: const Color(0xfff4f5f7),
                  minimumSize: const Size(0, 44),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.headset_mic_outlined, size: 17),
                label: const Text(
                  'Hỗ trợ',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _lineRow(Json line) {
    final agreed = object(line['agreed']);
    final fulfilled = object(line['fulfilled']);
    final ordQty = integer(agreed['qty'] ?? line['orderedQty'] ?? 1);
    final fulQty = integer(fulfilled['qty'] ?? line['fulfilledQty'] ?? ordQty);
    final img = str(line['image']);
    final unit = str(line['unit']);
    final lineTotal =
        integer(fulfilled['lineTotalVnd'] ?? agreed['lineTotalVnd']);
    final qtyText = ordQty != fulQty
        ? 'Đặt $ordQty · Thực giao $fulQty${unit.isNotEmpty ? ' $unit' : ''}'
        : 'SL: $fulQty${unit.isNotEmpty ? ' $unit' : ''}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: const Color(0xfff4f5f7),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: sakuraBorder),
            ),
            clipBehavior: Clip.antiAlias,
            child: ProductImage(src: img, fit: BoxFit.cover),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  str(line['name']),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: inkDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  qtyText,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight:
                        ordQty != fulQty ? FontWeight.w700 : FontWeight.w400,
                    color: ordQty != fulQty ? brand : inkMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            vnd(lineTotal),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: inkDark,
            ),
          ),
        ],
      ),
    );
  }

  Widget _recentOrdersSection(List<Json> recent) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xffe5e7eb)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Đơn hàng gần đây của bạn',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: inkDark,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final ord in recent)
                InkWell(
                  onTap: () => _openDetail(ord),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 11, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xfff4f5f7),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: sakuraBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.receipt_long_outlined,
                            size: 15, color: brand),
                        const SizedBox(width: 6),
                        Text(
                          orderId(ord),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: inkDark,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          orderBadgeLabel(ord),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: brand,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _historySection() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xffe5e7eb)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Lịch sử tra cứu trên máy',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: inkDark,
                  ),
                ),
              ),
              TextButton(
                onPressed: _clearHistory,
                style: TextButton.styleFrom(
                  foregroundColor: inkMuted,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  minimumSize: Size.zero,
                ),
                child: const Text(
                  'Xóa lịch sử',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < _history.length; i++) ...[
            if (i > 0) const Divider(height: 12, color: Color(0xffe5e7eb)),
            Builder(builder: (_) {
              final h = _history[i];
              return InkWell(
                onTap: () {
                  setState(() {
                    _codeCtrl.text = h.code;
                    _mode = RegExp(r'^KM\d{6}-\d+$').hasMatch(h.code)
                        ? LookupCodeMode.orderId
                        : LookupCodeMode.trackingCode;
                    _error = null;
                  });
                },
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      const Icon(Icons.history_rounded,
                          size: 17, color: inkMuted),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              h.code == h.orderId
                                  ? h.orderId
                                  : '${h.code} (${h.orderId})',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: inkDark,
                              ),
                            ),
                            Text(
                              '${h.statusLabel} · ${h.maskedPhone}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.north_west_rounded,
                          size: 16, color: brand),
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
