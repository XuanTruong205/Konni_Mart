// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'catalog.dart' show ProductImage;
import 'motion_ui.dart' show KonniSpringTap, KonniStaggerIn;
import 'order_history_ui.dart';
import 'orders.dart' show OrderDetailPage;
import 'purchase_ui.dart';
import 'shop.dart';

const _lookupHistoryPrefKey = 'konni_order_lookup_history_v1';
const int _maxHistoryEntries = 5;
final _orderCodePattern = RegExp(r'^KM\d{6}-\d+$');
final _trackingCodePattern = RegExp(r'^[A-Z0-9._-]{4,40}$');
final _vnPhonePattern = RegExp(r'^0[35789]\d{8}$');

enum LookupCodeMode { orderId, trackingCode }

enum _LookupErrorKind { validation, notFound, offline, server }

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
    final code = str(map['code']).trim().toUpperCase();
    final ordId = str(map['orderId']).trim().toUpperCase();
    if (code.isEmpty || ordId.isEmpty) return null;
    if (code.startsWith('LOCAL-') || ordId.startsWith('LOCAL-')) return null;
    final rawPhone = str(map['maskedPhone']).trim();
    return _LookupHistoryItem(
      code: code,
      orderId: ordId,
      statusLabel: str(map['statusLabel']).trim(),
      maskedPhone: _ensureMaskedPhone(rawPhone),
      savedAt: str(map['savedAt']).trim(),
    );
  }
}

String _normalizeVnPhone(String raw) {
  final digits = raw.replaceAll(RegExp(r'[\s().-]'), '');
  if (RegExp(r'^\+84[35789]\d{8}$').hasMatch(digits)) {
    return '0${digits.substring(3)}';
  }
  if (RegExp(r'^84[35789]\d{8}$').hasMatch(digits)) {
    return '0${digits.substring(2)}';
  }
  return digits;
}

String _ensureMaskedPhone(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  final visibleDigits = trimmed.replaceAll(RegExp(r'\D'), '').length;
  if (RegExp(r'\*{3,}').hasMatch(trimmed) && visibleDigits <= 7) {
    return trimmed;
  }
  final digits = _normalizeVnPhone(trimmed).replaceAll(RegExp(r'\D'), '');
  if (digits.length < 7) return '***';
  return '${digits.substring(0, 3)}***${digits.substring(digits.length - 4)}';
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
  final _phoneFocus = FocusNode();

  LookupCodeMode _mode = LookupCodeMode.orderId;
  bool _busy = false;
  bool _expandItems = false;
  String? _error;
  _LookupErrorKind? _errorKind;
  Json? _result;
  List<_LookupHistoryItem> _history = const [];
  int _historyRevision = 0;
  Future<void>? _historyLoadFuture;
  int _resultRevision = 0;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialCode.trim().toUpperCase();
    if (initial.isNotEmpty) {
      _codeCtrl.text = initial;
      if (!_orderCodePattern.hasMatch(initial)) {
        _mode = LookupCodeMode.trackingCode;
      }
    }
    final memberPhone =
        _normalizeVnPhone(str(widget.shop.memberCustomer?['phone']));
    if (memberPhone.isNotEmpty) {
      _phoneCtrl.text = memberPhone;
    }
    _historyLoadFuture = _loadHistory();
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _phoneCtrl.dispose();
    _phoneFocus.dispose();
    super.dispose();
  }

  static String _formatVnPhone(String normalized) {
    if (normalized.length == 10 && normalized.startsWith('0')) {
      return '${normalized.substring(0, 4)} '
          '${normalized.substring(4, 7)} '
          '${normalized.substring(7)}';
    }
    return normalized;
  }

  static String _maskPhone(String phone) => _ensureMaskedPhone(phone);

  bool _isNotFoundError(ApiError err) {
    final code = err.code.toUpperCase();
    final msg = err.message.toLowerCase();
    return err.status == 404 ||
        code.contains('NOT_FOUND') ||
        msg.contains('không tìm thấy');
  }

  bool _isOfflineError(ApiError err) {
    final code = err.code.toUpperCase();
    final msg = err.message.toLowerCase();
    return err.status == 0 ||
        code.contains('NETWORK') ||
        code.contains('TIMEOUT') ||
        code.contains('OFFLINE') ||
        msg.contains('kết nối') ||
        msg.contains('mạng');
  }

  Future<void> _loadHistory() async {
    final startRevision = _historyRevision;
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawList =
          prefs.getStringList(_lookupHistoryPrefKey) ?? const <String>[];
      final parsed = <_LookupHistoryItem>[];
      var needsRewrite = false;
      for (final raw in rawList) {
        try {
          final decoded = object(jsonDecode(raw));
          final rawPhone = str(decoded['maskedPhone']).trim();
          final item = _LookupHistoryItem.fromJson(decoded);
          if (item == null) {
            needsRewrite = true;
            continue;
          }
          if (item.maskedPhone != rawPhone) {
            needsRewrite = true;
          }
          parsed.add(item);
        } catch (_) {
          // Skip corrupted entry cleanly and rewrite sanitized storage.
          needsRewrite = true;
        }
      }
      if (parsed.length > _maxHistoryEntries) {
        needsRewrite = true;
      }
      final sanitized = parsed.take(_maxHistoryEntries).toList();
      if (_historyRevision != startRevision) return;
      if (mounted) {
        setState(() => _history = sanitized);
      }
      if (needsRewrite) {
        if (sanitized.isEmpty) {
          await prefs.remove(_lookupHistoryPrefKey);
        } else {
          await prefs.setStringList(
            _lookupHistoryPrefKey,
            sanitized.map((e) => jsonEncode(e.toJson())).toList(),
          );
        }
      }
    } catch (_) {
      // Ignore storage errors on restricted environments.
    }
  }

  Future<void> _saveHistoryEntry({
    required String code,
    required Json order,
    required String phone,
  }) async {
    await _historyLoadFuture;
    final normCode = code.trim().toUpperCase();
    final ordId = orderId(order).trim().toUpperCase();
    if (normCode.isEmpty ||
        ordId.isEmpty ||
        normCode.startsWith('LOCAL-') ||
        ordId.startsWith('LOCAL-')) {
      return;
    }
    _historyRevision++;
    final entry = _LookupHistoryItem(
      code: normCode,
      orderId: ordId,
      statusLabel: orderBadgeLabel(order),
      maskedPhone: _maskPhone(phone),
      savedAt: DateTime.now().toIso8601String(),
    );
    final updated = <_LookupHistoryItem>[
      entry,
      ..._history.where((h) => h.code != normCode && h.orderId != ordId),
    ].take(_maxHistoryEntries).toList();
    if (mounted) setState(() => _history = updated);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _lookupHistoryPrefKey,
        updated.map((e) => jsonEncode(e.toJson())).toList(),
      );
    } catch (_) {
      // Non-fatal persistence error.
    }
  }

  Future<void> _clearHistory() async {
    HapticFeedback.selectionClick();
    _historyRevision++;
    if (mounted) setState(() => _history = const []);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_lookupHistoryPrefKey);
    } catch (_) {
      // Non-fatal persistence error.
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
      HapticFeedback.selectionClick();
      setState(() {
        _codeCtrl.text = text;
        _error = null;
        _errorKind = null;
        if (_orderCodePattern.hasMatch(text)) {
          _mode = LookupCodeMode.orderId;
        } else if (!text.startsWith('LOCAL-') &&
            _trackingCodePattern.hasMatch(text)) {
          _mode = LookupCodeMode.trackingCode;
        }
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không đọc được nội dung từ bộ nhớ tạm.'),
          ),
        );
      }
    }
  }

  Future<void> _copyText(String value, String successMessage) async {
    if (value.isEmpty) return;
    HapticFeedback.selectionClick();
    try {
      await Clipboard.setData(ClipboardData(text: value));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(successMessage)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không sao chép được vào bộ nhớ tạm.')),
      );
    }
  }

  void _setValidationError(String message) {
    setState(() {
      _error = message;
      _errorKind = _LookupErrorKind.validation;
    });
  }

  Future<void> _submit() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final code = _codeCtrl.text.trim().toUpperCase();
    final phone = _normalizeVnPhone(_phoneCtrl.text);

    if (code.startsWith('LOCAL-')) {
      _setValidationError(
        'Mã đơn thử trên thiết bị (LOCAL-...) không thể tra cứu trên hệ thống.',
      );
      return;
    }

    final isOrderCode = _orderCodePattern.hasMatch(code);
    final isTrackingCode = _trackingCodePattern.hasMatch(code);
    if (_mode == LookupCodeMode.orderId && !isOrderCode && !isTrackingCode) {
      _setValidationError('Nhập đúng định dạng mã đơn (VD: KM261208-0001).');
      return;
    }
    if (!isOrderCode && !isTrackingCode) {
      _setValidationError(
        'Nhập đúng mã đơn KM... hoặc mã vận đơn đối tác (4–40 ký tự).',
      );
      return;
    }
    if (!_vnPhonePattern.hasMatch(phone)) {
      _setValidationError('Vui lòng nhập đủ 10 số điện thoại người nhận.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _errorKind = null;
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
        _resultRevision++;
        _error = null;
        _errorKind = null;
      });
      await _saveHistoryEntry(code: code, order: order, phone: phone);
    } on ApiError catch (err) {
      if (mounted) {
        setState(() {
          _error = err.message;
          _errorKind = _isNotFoundError(err)
              ? _LookupErrorKind.notFound
              : _isOfflineError(err)
                  ? _LookupErrorKind.offline
                  : _LookupErrorKind.server;
          _result = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error =
              'Chưa tra cứu được đơn hàng. Vui lòng kiểm tra mạng và thử lại.';
          _errorKind = _LookupErrorKind.offline;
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

  (String label, Color fg, Color bg) _paymentStatusBadge(String status) =>
      switch (status.toLowerCase()) {
        'paid' || 'succeeded' => (
            'Đã thanh toán',
            KonniColors.success,
            KonniColors.successSoft,
          ),
        'pending' || 'awaiting_payment' => (
            'Chờ thanh toán',
            const Color(0xff996717),
            const Color(0xfffff3da),
          ),
        'refunded' => (
            'Đã hoàn tiền',
            const Color(0xff486caa),
            const Color(0xffedf3ff),
          ),
        _ => (
            'Chưa thanh toán',
            KonniColors.inkSecondary,
            KonniColors.surfaceMuted,
          ),
      };

  InputDecoration _softInputDecoration({
    required String hintText,
    required Widget prefixIcon,
    Widget? suffixIcon,
  }) {
    final radius = BorderRadius.circular(14);
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(
        fontSize: 14,
        color: KonniColors.inkSubtle,
      ),
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: KonniColors.surfaceMuted,
      isDense: false,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: KonniColors.brand, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final canPop = ModalRoute.of(context)?.canPop == true;
    return Scaffold(
      backgroundColor: KonniColors.canvas,
      appBar: AppBar(
        backgroundColor: KonniColors.canvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: canPop ? 4 : 16,
        title: const Text(
          'Tra cứu đơn hàng',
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
          listenable: widget.shop,
          builder: (context, _) {
            final recent = widget.shop.recentOrders
                .where((o) {
                  final id = orderId(o).trim().toUpperCase();
                  return id.isNotEmpty && !id.startsWith('LOCAL-');
                })
                .take(4)
                .toList();
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.fromLTRB(16, 12, 16, bottomInset + 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      KonniStaggerIn(
                        index: 0,
                        offsetY: 10,
                        child: _buildLeadHeader(),
                      ),
                      const SizedBox(height: 18),
                      KonniStaggerIn(
                        index: 1,
                        offsetY: 12,
                        child: _buildFormSection(),
                      ),
                      if (_result != null) ...[
                        const SizedBox(height: 20),
                        KonniStaggerIn(
                          key: ValueKey('lookup-result-$_resultRevision'),
                          index: 0,
                          offsetY: 14,
                          child: _buildResultCard(_result!),
                        ),
                      ],
                      if (recent.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        KonniStaggerIn(
                          index: 2,
                          offsetY: 12,
                          child: _buildRecentOrdersSection(recent),
                        ),
                      ],
                      if (_history.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        KonniStaggerIn(
                          index: 3,
                          offsetY: 12,
                          child: _buildHistorySection(),
                        ),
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

  Widget _buildLeadHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: const BoxDecoration(
            color: KonniColors.brandSoft,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.local_shipping_outlined,
            color: KonniColors.brand,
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
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: KonniColors.ink,
                  height: 1.25,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Hỗ trợ mã đơn Konni Mart (KM...) hoặc mã vận đơn GHTK, GHN, Viettel Post.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: KonniColors.inkMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFormSection() {
    final rawPhone = _phoneCtrl.text.trim();
    final normalizedPhone = _normalizeVnPhone(rawPhone);
    final showNormalizedHint = rawPhone != normalizedPhone &&
        _vnPhonePattern.hasMatch(normalizedPhone);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Rounded pill segmented mode switcher
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: KonniColors.surfaceMuted,
            borderRadius: BorderRadius.circular(999),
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
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                _mode == LookupCodeMode.orderId
                    ? 'Mã đơn hàng'
                    : 'Mã vận đơn đối tác',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: KonniColors.ink,
                ),
              ),
              TextButton.icon(
                key: const Key('lookup-paste-btn'),
                onPressed: _busy ? null : _pasteCode,
                style: TextButton.styleFrom(
                  backgroundColor: KonniColors.brandSoft,
                  foregroundColor: KonniColors.brand,
                  minimumSize: const Size(64, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  visualDensity: VisualDensity.standard,
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(Icons.content_paste_rounded, size: 15),
                label: const Text(
                  'Dán',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Semantics(
          textField: true,
          label: _mode == LookupCodeMode.orderId
              ? 'Nhập mã đơn hàng Konni Mart'
              : 'Nhập mã vận đơn đối tác',
          child: TextField(
            key: const Key('lookup-code-input'),
            controller: _codeCtrl,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: (_) => _phoneFocus.requestFocus(),
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: KonniColors.ink,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
            onChanged: (_) => setState(() {
              _error = null;
              _errorKind = null;
            }),
            decoration: _softInputDecoration(
              hintText: _mode == LookupCodeMode.orderId
                  ? 'VD: KM261208-0001'
                  : 'VD: S12345678 hoặc GHN...',
              prefixIcon: Icon(
                _mode == LookupCodeMode.orderId
                    ? Icons.confirmation_number_outlined
                    : Icons.local_shipping_outlined,
                size: 20,
                color: KonniColors.brand,
              ),
              suffixIcon: _codeCtrl.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Xóa mã',
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      visualDensity: VisualDensity.standard,
                      onPressed: () => setState(() {
                        _codeCtrl.clear();
                        _error = null;
                        _errorKind = null;
                      }),
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: KonniColors.inkMuted,
                      ),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Số điện thoại người nhận',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: KonniColors.ink,
          ),
        ),
        const SizedBox(height: 8),
        Semantics(
          textField: true,
          label: 'Nhập số điện thoại người nhận gồm 10 số',
          child: TextField(
            key: const Key('lookup-phone-input'),
            controller: _phoneCtrl,
            focusNode: _phoneFocus,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _busy ? null : _submit(),
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: KonniColors.ink,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
            onChanged: (_) => setState(() {
              _error = null;
              _errorKind = null;
            }),
            decoration: _softInputDecoration(
              hintText: '0906 500 104',
              prefixIcon: const Icon(
                Icons.phone_outlined,
                size: 20,
                color: KonniColors.brand,
              ),
              suffixIcon: _phoneCtrl.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Xóa số điện thoại',
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      visualDensity: VisualDensity.standard,
                      onPressed: () => setState(() {
                        _phoneCtrl.clear();
                        _error = null;
                        _errorKind = null;
                      }),
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: KonniColors.inkMuted,
                      ),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          showNormalizedHint
              ? 'Sẽ xác minh bằng số ${_formatVnPhone(normalizedPhone)}.'
              : 'Dùng SĐT người nhận để bảo mật thông tin đơn hàng.',
          style: TextStyle(
            fontSize: 12,
            height: 1.35,
            color: showNormalizedHint
                ? KonniColors.success
                : KonniColors.inkMuted,
            fontFeatures: showNormalizedHint
                ? const [FontFeature.tabularFigures()]
                : null,
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          _buildErrorBanner(_error!, _errorKind ?? _LookupErrorKind.server),
        ],
        const SizedBox(height: 18),
        KonniSpringTap(
          enabled: !_busy,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: KonniColors.brand,
              borderRadius: BorderRadius.circular(14),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x24c8102e),
                  blurRadius: 14,
                  offset: Offset(0, 5),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: Semantics(
                container: true,
                button: true,
                enabled: !_busy,
                excludeSemantics: true,
                label: _busy ? 'Đang tra cứu đơn hàng' : 'Tra cứu đơn hàng',
                child: InkWell(
                  key: const Key('lookup-submit-btn'),
                  onTap: _busy ? null : _submit,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    alignment: Alignment.center,
                    child: _busy
                        ? const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(width: 10),
                              Text(
                                'Đang tra cứu...',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          )
                        : const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.search_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                              SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Tra cứu đơn hàng',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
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
        ),
      ],
    );
  }

  Widget _buildErrorBanner(String message, _LookupErrorKind kind) {
    final isOffline = kind == _LookupErrorKind.offline;
    final isNotFound = kind == _LookupErrorKind.notFound;
    final isServer = kind == _LookupErrorKind.server;
    final showRetry = isOffline || isServer;

    final bgColor = isOffline ? KonniColors.surfaceMuted : KonniColors.brandSoft;
    final iconColor = isOffline ? KonniColors.inkSecondary : KonniColors.brand;
    final titleColor = isOffline ? KonniColors.ink : KonniColors.brandPressed;
    final icon = isOffline
        ? Icons.wifi_off_rounded
        : isNotFound
            ? Icons.search_off_rounded
            : Icons.error_outline_rounded;

    final title = switch (kind) {
      _LookupErrorKind.offline => 'Không thể kết nối',
      _LookupErrorKind.notFound => 'Chưa tìm thấy đơn hàng',
      _LookupErrorKind.server => 'Chưa thể tra cứu lúc này',
      _LookupErrorKind.validation => null,
    };

    return Semantics(
      liveRegion: true,
      child: Container(
        key: const Key('lookup-error-banner'),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(icon, size: 19, color: iconColor),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title != null) ...[
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: titleColor,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                      ],
                      Text(
                        message,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.4,
                          fontWeight:
                              title == null ? FontWeight.w600 : FontWeight.w400,
                          color: title == null
                              ? titleColor
                              : KonniColors.inkSecondary,
                        ),
                      ),
                      if (isNotFound) ...[
                        const SizedBox(height: 4),
                        const Text(
                          'Hãy kiểm tra lại mã đơn/vận đơn và 10 số điện thoại người nhận.',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: KonniColors.inkMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (showRetry) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  key: const Key('lookup-retry-btn'),
                  onPressed: _busy ? null : _submit,
                  style: TextButton.styleFrom(
                    foregroundColor:
                        isOffline ? KonniColors.ink : KonniColors.brand,
                    backgroundColor: KonniColors.canvas,
                    minimumSize: const Size(88, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    visualDensity: VisualDensity.standard,
                    shape: const StadiumBorder(),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  label: const Text(
                    'Thử lại',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _modeTab({
    required LookupCodeMode mode,
    required String label,
    required IconData icon,
  }) {
    final selected = _mode == mode;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      excludeSemantics: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key(
            mode == LookupCodeMode.orderId
                ? 'lookup-mode-order-id'
                : 'lookup-mode-tracking',
          ),
          onTap: () {
            if (_mode == mode) return;
            HapticFeedback.selectionClick();
            setState(() {
              _mode = mode;
              _error = null;
              _errorKind = null;
            });
          },
          borderRadius: BorderRadius.circular(999),
          child: AnimatedContainer(
            duration: reduceMotion ? Duration.zero : KonniMotion.fast,
            curve: KonniMotion.curve,
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? KonniColors.canvas : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              boxShadow: selected
                  ? const [
                      BoxShadow(
                        color: Color(0x14111827),
                        blurRadius: 8,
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
                  color:
                      selected ? KonniColors.brand : KonniColors.inkSecondary,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected
                          ? KonniColors.brand
                          : KonniColors.inkSecondary,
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

  Widget _buildResultCard(Json order) {
    final id = orderId(order);
    final created = orderEventDate(order['createdAt'] ?? order['created_at']);
    final group = orderGroup(order);
    final statuses = object(order['statuses']);
    final fulfillmentStatus = str(statuses['fulfillment']);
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
    final payBadge = _paymentStatusBadge(paymentStatus);
    final isDeliveryIssue = fulfillmentStatus == 'delivery_failed' ||
        fulfillmentStatus == 'returned_to_branch';
    final isLargeText = MediaQuery.textScalerOf(context).scale(14) > 20;

    return Container(
      key: const Key('lookup-result-card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KonniColors.canvas,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: KonniColors.border),
        boxShadow: konniCardShadow,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stackLayout = isLargeText || constraints.maxWidth < 310;
          final copyOrderBtn = IconButton(
            key: const Key('lookup-copy-order-id'),
            tooltip: 'Sao chép mã đơn',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            visualDensity: VisualDensity.standard,
            onPressed: () => _copyText(id, 'Đã sao chép mã $id'),
            icon: const Icon(
              Icons.copy_rounded,
              size: 16,
              color: KonniColors.inkMuted,
            ),
          );
          final orderHeading = Text(
            'Đơn hàng #$id',
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.15,
              color: KonniColors.ink,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          );
          final carrierTitle = carrierCode.isNotEmpty
              ? _carrierLabel(carrierCode)
              : shipperName.isNotEmpty
                  ? shipperName
                  : 'Đối tác vận chuyển';
          final showDistinctShipper = shipperName.isNotEmpty &&
              carrierCode.isNotEmpty &&
              shipperName.toLowerCase() != carrierCode.toLowerCase() &&
              !carrierTitle.toLowerCase().contains(shipperName.toLowerCase());

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (stackLayout) ...[
                Row(
                  children: [
                    Expanded(child: orderHeading),
                    copyOrderBtn,
                  ],
                ),
                if (created.isNotEmpty)
                  Text(
                    'Đặt lúc $created',
                    style: const TextStyle(
                      fontSize: 12,
                      color: KonniColors.inkMuted,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OrderStatusBadge(order: order),
                ),
              ] else ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(child: orderHeading),
                          copyOrderBtn,
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    OrderStatusBadge(order: order),
                  ],
                ),
                if (created.isNotEmpty)
                  Text(
                    'Đặt lúc $created',
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.25,
                      color: KonniColors.inkMuted,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
              const Divider(height: 24, color: KonniColors.border),
              if (group == OrderGroup.cancelled)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: KonniColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.cancel_outlined,
                        color: KonniColors.inkMuted,
                        size: 20,
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Đơn hàng này đã hủy. Bạn có thể xem chi tiết để kiểm tra hoàn tiền (nếu có).',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            color: KonniColors.inkSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                if (isDeliveryIssue) ...[
                  Container(
                    key: const Key('lookup-delivery-issue-banner'),
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xfffff3da),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: Color(0xff996717),
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            fulfillmentStatus == 'returned_to_branch'
                                ? 'Đơn hàng đang được hoàn về cửa hàng. Vui lòng liên hệ hỗ trợ để hẹn giao lại.'
                                : 'Đơn hàng giao chưa thành công. Bạn có thể liên hệ cửa hàng để xác nhận lại thời gian giao.',
                            style: const TextStyle(
                              fontSize: 12.5,
                              height: 1.4,
                              fontWeight: FontWeight.w500,
                              color: Color(0xff784f0f),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                _buildTimeline(order),
              ],
              if (trackingCode.isNotEmpty ||
                  carrierCode.isNotEmpty ||
                  shipperName.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                  decoration: BoxDecoration(
                    color: KonniColors.surfaceStage,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: const BoxDecoration(
                          color: KonniColors.brandSoft,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.local_shipping_outlined,
                          size: 18,
                          color: KonniColors.brand,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              carrierTitle,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: KonniColors.ink,
                              ),
                            ),
                            if (showDistinctShipper)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  'Người giao: $shipperName',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: KonniColors.inkSecondary,
                                  ),
                                ),
                              ),
                            if (trackingCode.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  'Mã vận đơn: $trackingCode',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: KonniColors.brand,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (trackingCode.isNotEmpty)
                        IconButton(
                          key: const Key('lookup-copy-tracking-code'),
                          tooltip: 'Sao chép mã vận đơn',
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          visualDensity: VisualDensity.standard,
                          onPressed: () => _copyText(
                            trackingCode,
                            'Đã sao chép vận đơn $trackingCode',
                          ),
                          icon: const Icon(
                            Icons.copy_rounded,
                            size: 18,
                            color: KonniColors.brand,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              if (lines.isNotEmpty) ...[
                const Divider(height: 24, color: KonniColors.border),
                Text(
                  'Sản phẩm trong đơn (${lines.length})',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: KonniColors.ink,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 10),
                for (final line in visibleLines) _lineRow(line),
                if (lines.length > 2)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const Key('lookup-toggle-items'),
                      onPressed: () =>
                          setState(() => _expandItems = !_expandItems),
                      style: TextButton.styleFrom(
                        foregroundColor: KonniColors.brand,
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        visualDensity: VisualDensity.standard,
                      ),
                      icon: Icon(
                        _expandItems
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 18,
                      ),
                      label: Text(
                        _expandItems
                            ? 'Thu gọn sản phẩm'
                            : '+ ${lines.length - 2} sản phẩm khác',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
              const Divider(height: 24, color: KonniColors.border),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _paymentLabel(paymentMethod),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: KonniColors.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: payBadge.$3,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          payBadge.$1,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: payBadge.$2,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: stackLayout
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (agreedTotal > 0 && agreedTotal != fulfilledTotal)
                        Text(
                          'Đặt ${vnd(agreedTotal)}',
                          style: KonniText.price(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: KonniColors.inkMuted,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      Text(
                        vnd(fulfilledTotal),
                        style: KonniText.price(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: KonniColors.brand,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (stackLayout) ...[
                KonniSpringTap(
                  child: FilledButton(
                    onPressed: () => _openDetail(order),
                    style: FilledButton.styleFrom(
                      elevation: 0,
                      backgroundColor: KonniColors.brand,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Xem chi tiết đầy đủ',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => showOrderSupport(context, widget.shop),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: KonniColors.ink,
                    side: const BorderSide(color: KonniColors.border),
                    backgroundColor: KonniColors.surfaceSubtle,
                    minimumSize: const Size(double.infinity, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.headset_mic_outlined, size: 18),
                  label: const Text(
                    'Hỗ trợ',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ] else
                Row(
                  children: [
                    Expanded(
                      child: KonniSpringTap(
                        child: FilledButton(
                          onPressed: () => _openDetail(order),
                          style: FilledButton.styleFrom(
                            elevation: 0,
                            backgroundColor: KonniColors.brand,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text(
                            'Xem chi tiết đầy đủ',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: () => showOrderSupport(context, widget.shop),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: KonniColors.ink,
                        side: const BorderSide(color: KonniColors.border),
                        backgroundColor: KonniColors.surfaceSubtle,
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.headset_mic_outlined, size: 18),
                      label: const Text(
                        'Hỗ trợ',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTimeline(Json order) {
    final states = object(order['statuses']);
    final events = rows(order['history']);
    final shipment = object(order['shipment']);
    final f = str(states['fulfillment']);
    final isPickup = order['fulfillmentMethod'] == 'counter_pickup';
    final isIssue = f == 'delivery_failed' || f == 'returned_to_branch';
    final stage = states['order'] == 'completed' || f == 'delivered'
        ? 4
        : [
            'shipping',
            'out_for_delivery',
            'delivery_failed',
            'returned_to_branch',
          ].contains(f)
            ? 3
            : ['picking', 'packed', 'awaiting_customer'].contains(f)
                ? 2
                : states['order'] == 'confirmed'
                    ? 1
                    : 0;
    final step3Label = f == 'returned_to_branch'
        ? 'Đang hoàn về cửa hàng'
        : f == 'delivery_failed'
            ? 'Giao chưa thành công'
            : isPickup
                ? 'Sẵn sàng tại quầy'
                : 'Đang vận chuyển';
    final labels = [
      'Đã đặt hàng',
      'Đã xác nhận',
      'Đang chuẩn bị hàng',
      step3Label,
      isPickup ? 'Đã nhận tại quầy' : 'Đã giao hàng',
    ];

    return Column(
      children: [
        for (var i = 0; i < labels.length; i++)
          _timelineStep(
            order: order,
            shipment: shipment,
            index: i,
            stage: stage,
            isIssueAtStep: isIssue && i == 3,
            label: labels[i],
            events: events,
            isLast: i == labels.length - 1,
          ),
      ],
    );
  }

  Widget _timelineStep({
    required Json order,
    required Json shipment,
    required int index,
    required int stage,
    required bool isIssueAtStep,
    required String label,
    required List<Json> events,
    required bool isLast,
  }) {
    final event = events
        .where((e) => switch (index) {
              0 => e['status'] == 'pending',
              1 => e['status'] == 'confirmed' &&
                  ['', 'unassigned'].contains(str(e['fulfillment'])),
              2 => ['picking', 'packed', 'awaiting_customer']
                  .contains(e['fulfillment']),
              3 => [
                  'shipping',
                  'out_for_delivery',
                  'delivery_failed',
                  'returned_to_branch',
                ].contains(e['fulfillment']),
              _ => e['fulfillment'] == 'delivered' || e['status'] == 'completed'
            })
        .firstOrNull;
    final fallbackAt = switch (index) {
      0 => order['createdAt'],
      3 => shipment['handedOverAt'],
      4 => shipment['completedAt'],
      _ => null,
    };
    final time = orderEventDate(event?['at'] ?? fallbackAt);
    final isDone = index < stage;
    final isActive = index == stage;
    final dotColor = isIssueAtStep
        ? KonniColors.gold
        : (isDone || isActive)
            ? KonniColors.brand
            : KonniColors.borderStrong;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                if (isDone)
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 18,
                    color: KonniColors.brand,
                  )
                else if (isActive)
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: isIssueAtStep
                          ? const Color(0xfffff3da)
                          : KonniColors.brandSoft,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: dotColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  )
                else
                  Container(
                    width: 18,
                    height: 18,
                    alignment: Alignment.center,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: KonniColors.borderStrong,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: isDone
                            ? KonniColors.brand
                            : KonniColors.border,
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 4 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.3,
                      fontWeight: isActive
                          ? FontWeight.w700
                          : isDone
                              ? FontWeight.w600
                              : FontWeight.w400,
                      color: isIssueAtStep
                          ? const Color(0xff996717)
                          : (isDone || isActive)
                              ? KonniColors.ink
                              : KonniColors.inkMuted,
                    ),
                  ),
                  if (time.isNotEmpty && (isDone || isActive))
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        time,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: KonniColors.inkMuted,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                ],
              ),
            ),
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
    final qtyChanged = ordQty != fulQty;
    final qtyText = qtyChanged
        ? 'Đặt $ordQty · Thực giao $fulQty${unit.isNotEmpty ? ' $unit' : ''}'
        : 'SL: $fulQty${unit.isNotEmpty ? ' $unit' : ''}';
    final isLargeText = MediaQuery.textScalerOf(context).scale(14) > 20;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: KonniColors.surfaceMuted,
              borderRadius: BorderRadius.circular(12),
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
                    fontSize: 13.5,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: KonniColors.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  qtyText,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: qtyChanged ? FontWeight.w700 : FontWeight.w400,
                    color: qtyChanged
                        ? KonniColors.brand
                        : KonniColors.inkMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (isLargeText) ...[
                  const SizedBox(height: 4),
                  Text(
                    vnd(lineTotal),
                    style: KonniText.price(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: KonniColors.ink,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (!isLargeText) ...[
            const SizedBox(width: 8),
            Text(
              vnd(lineTotal),
              style: KonniText.price(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: KonniColors.ink,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRecentOrdersSection(List<Json> recent) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Đơn hàng gần đây của bạn',
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            color: KonniColors.ink,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final ord in recent)
              Semantics(
                container: true,
                button: true,
                excludeSemantics: true,
                label: 'Xem đơn ${orderId(ord)}, ${orderBadgeLabel(ord)}',
                child: Material(
                  color: KonniColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    key: Key('lookup-recent-${orderId(ord)}'),
                    onTap: () => _openDetail(ord),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.receipt_long_outlined,
                            size: 16,
                            color: KonniColors.brand,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              orderId(ord),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: KonniColors.ink,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              orderBadgeLabel(ord),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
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
          ],
        ),
      ],
    );
  }

  Widget _buildHistorySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              const Text(
                'Lịch sử tra cứu trên máy',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: KonniColors.ink,
                ),
              ),
              TextButton(
                key: const Key('lookup-clear-history-btn'),
                onPressed: _clearHistory,
                style: TextButton.styleFrom(
                  foregroundColor: KonniColors.inkMuted,
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  visualDensity: VisualDensity.standard,
                ),
                child: const Text(
                  'Xóa lịch sử',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        for (var i = 0; i < _history.length; i++) ...[
          if (i > 0)
            const Divider(
              height: 1,
              thickness: 1,
              color: KonniColors.border,
            ),
          _buildHistoryRow(_history[i]),
        ],
        const SizedBox(height: 8),
        const Text(
          'Số điện thoại được ẩn một phần khi lưu trên thiết bị.',
          style: TextStyle(
            fontSize: 11.5,
            color: KonniColors.inkMuted,
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryRow(_LookupHistoryItem h) {
    final title =
        h.code == h.orderId ? h.orderId : '${h.code} (${h.orderId})';
    final metaParts = <String>[
      if (h.statusLabel.isNotEmpty) h.statusLabel,
      if (h.maskedPhone.isNotEmpty) h.maskedPhone,
    ];
    return Semantics(
      container: true,
      button: true,
      excludeSemantics: true,
      label: [
        'Điền lại mã $title',
        ...metaParts,
      ].join(', '),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() {
            _codeCtrl.text = h.code;
            _mode = _orderCodePattern.hasMatch(h.code)
                ? LookupCodeMode.orderId
                : LookupCodeMode.trackingCode;
            _error = null;
            _errorKind = null;
          });
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Row(
            children: [
              const Icon(
                Icons.history_rounded,
                size: 19,
                color: KonniColors.inkMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: KonniColors.ink,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (metaParts.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          metaParts.join(' · '),
                          style: const TextStyle(
                            fontSize: 12,
                            color: KonniColors.inkMuted,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.north_west_rounded,
                size: 18,
                color: KonniColors.brand,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
