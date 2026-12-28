// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'api.dart';
import 'catalog.dart' show ProductImage;
import 'member_screens.dart' show showPhoneAuthSheet;
import 'orders.dart' show OrderDetailPage;
import 'product_detail.dart' show ProductPage;
import 'purchase_ui.dart';
import 'shop.dart';

Future<void> openShopChat(
  BuildContext context,
  Shop shop, {
  Product? product,
  Json? order,
}) async {
  if (!shop.isMemberSignedIn) {
    await showPhoneAuthSheet(context, shop);
    if (!context.mounted || !shop.isMemberSignedIn) return;
  }
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => ChatPage(
        shop: shop,
        initialProduct: product,
        initialOrder: order,
      ),
    ),
  );
  unawaited(shop.refreshChatUnread());
}

class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.shop,
    this.initialProduct,
    this.initialOrder,
  });

  final Shop shop;
  final Product? initialProduct;
  final Json? initialOrder;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _textController = TextEditingController();
  final _scrollController = ScrollController();

  Shop get shop => widget.shop;

  bool _loading = true;
  bool _sending = false;
  String? _error;
  List<Json> _messages = [];
  List<String> _quickPrompts = const [
    'Tư vấn chọn sữa theo tuổi bé',
    'Kiểm tra Date lô hàng mới nhất',
    'Tư vấn chọn size bỉm cho bé',
    'Hỏi phí ship & thời gian giao hàng',
  ];
  String _storeHours = '07:30 – 21:30';
  String _supportPhone = '0906 50 01 04';
  bool _isStoreOpen = true;
  Product? _pendingProduct;
  Json? _pendingOrder;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _pendingProduct = widget.initialProduct;
    _pendingOrder = widget.initialOrder;
    unawaited(_loadInitial());
    if (!shop.api.base.contains('.example.invalid')) {
      _pollTimer = Timer.periodic(
        const Duration(seconds: 3),
        (_) => unawaited(_pollDelta()),
      );
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  int get _lastId => _messages.isEmpty ? 0 : integer(_messages.last['id']);

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _loadInitial() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final res = await shop.fetchChatThread();
      if (!mounted) return;
      final incoming = rows(res['messages']);
      final prompts = [
        for (final p in (res['quickPrompts'] as List? ?? const []))
          if (str(p).isNotEmpty) str(p),
      ];
      setState(() {
        _messages = incoming;
        if (prompts.isNotEmpty) _quickPrompts = prompts;
        if (str(res['storeHours']).isNotEmpty) {
          _storeHours = str(res['storeHours']);
        }
        if (str(res['supportPhone']).isNotEmpty) {
          _supportPhone = str(res['supportPhone']);
        }
        if (res['isStoreOpen'] is bool) {
          _isStoreOpen = res['isStoreOpen'] as bool;
        }
        _loading = false;
      });
      unawaited(shop.markChatRead());
      _scrollToBottom();
    } on ApiError catch (err) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = err.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Chưa tải được cuộc trò chuyện. Vui lòng thử lại.';
      });
    }
  }

  Future<void> _pollDelta() async {
    if (_loading || !mounted) return;
    final after = _lastId;
    if (after <= 0) return;
    try {
      final res = await shop.fetchChatThread(afterId: after);
      if (!mounted) return;
      final incoming = rows(res['messages']);
      if (incoming.isEmpty) return;
      final seen = {for (final m in _messages) integer(m['id'])};
      final fresh = [
        for (final m in incoming)
          if (!seen.contains(integer(m['id']))) m,
      ];
      if (fresh.isEmpty) return;
      setState(() {
        _messages = [..._messages, ...fresh];
      });
      unawaited(shop.markChatRead());
      _scrollToBottom();
    } catch (_) {
      // Ignore transient poll errors
    }
  }

  Future<void> _send({
    String messageType = 'text',
    String body = '',
    String? imageDataUrl,
    String? productId,
    String? orderId,
    VoidCallback? onSuccess,
  }) async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      final res = await shop.sendChatMessage(
        messageType: messageType,
        body: body,
        imageDataUrl: imageDataUrl,
        productId: productId,
        orderId: orderId,
      );
      if (!mounted) return;
      final msg = object(res['message']);
      final sysNotice =
          res['systemNotice'] is Map ? object(res['systemNotice']) : null;
      setState(() {
        final seen = {for (final m in _messages) integer(m['id'])};
        if (msg.isNotEmpty && !seen.contains(integer(msg['id']))) {
          _messages = [..._messages, msg];
          seen.add(integer(msg['id']));
        }
        if (sysNotice != null &&
            sysNotice.isNotEmpty &&
            !seen.contains(integer(sysNotice['id']))) {
          _messages = [..._messages, sysNotice];
        }
      });
      onSuccess?.call();
      _scrollToBottom();
    } on ApiError catch (err) {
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
        message: 'Không gửi được tin nhắn lúc này. Vui lòng thử lại.',
        icon: Icons.info_outline_rounded,
        iconColor: brand,
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pickAndSendImage() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 960,
        maxHeight: 960,
        imageQuality: 75,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      final lowerName = picked.name.toLowerCase();
      final mime = lowerName.endsWith('.png')
          ? 'image/png'
          : lowerName.endsWith('.webp')
              ? 'image/webp'
              : 'image/jpeg';
      final dataUrl = 'data:$mime;base64,${base64Encode(bytes)}';
      if (dataUrl.length > 680000) {
        if (!mounted) return;
        showAppToast(
          context,
          message: 'Ảnh vượt quá 450 KB. Vui lòng chọn ảnh nhẹ hơn.',
          icon: Icons.info_outline_rounded,
          iconColor: brand,
        );
        return;
      }
      await _send(
        messageType: 'image',
        imageDataUrl: dataUrl,
        body: _textController.text.trim(),
        onSuccess: () => _textController.clear(),
      );
    } catch (_) {
      if (!mounted) return;
      showAppToast(
        context,
        message: 'Chưa truy cập được thư viện ảnh.',
        icon: Icons.info_outline_rounded,
        iconColor: brand,
      );
    }
  }

  void _openLightbox(Uint8List bytes) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Uint8List? _decodeDataUrl(String? raw) {
    if (raw == null || !raw.contains(',')) return null;
    try {
      return base64Decode(raw.split(',').last);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        title: Row(
          children: [
            ClipOval(
              child: Image.asset(
                'assets/konni-mart-logo.jpg',
                width: 32,
                height: 32,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.shop.catalog?.storeName.isNotEmpty == true
                        ? widget.shop.catalog!.storeName
                        : 'Konni Mart',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Color(0xff111827),
                    ),
                  ),
                  Text(
                    _isStoreOpen
                        ? 'Đang trực · $_storeHours'
                        : 'Ngoài giờ ($_storeHours) · Lưu tin nhắn',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: _isStoreOpen
                          ? const Color(0xff16794f)
                          : const Color(0xffb45309),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Gọi Hotline $_supportPhone',
            icon: const Icon(Icons.phone_outlined, color: Color(0xff111827)),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _supportPhone));
              showAppToast(
                context,
                message: 'Đã sao chép Hotline $_supportPhone',
                icon: Icons.phone_outlined,
                iconColor: brand,
              );
            },
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Color(0xffe5e7eb)),
        ),
      ),
      body: Column(
        children: [
          if (_pendingProduct != null) _productContextBanner(_pendingProduct!),
          if (_pendingOrder != null) _orderContextBanner(_pendingOrder!),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: brand),
                  )
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  color: Color(0xff6b7280),
                                ),
                              ),
                              const SizedBox(height: 12),
                              FilledButton(
                                onPressed: _loadInitial,
                                style: FilledButton.styleFrom(
                                  backgroundColor: brand,
                                  foregroundColor: Colors.white,
                                ),
                                child: const Text('Thử lại'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                        itemCount: _messages.length,
                        itemBuilder: (_, idx) => _buildMessage(_messages[idx]),
                      ),
          ),
          if (!_loading && _error == null && _quickPrompts.isNotEmpty)
            SizedBox(
              height: 40,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                scrollDirection: Axis.horizontal,
                itemCount: _quickPrompts.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (_, idx) {
                  final prompt = _quickPrompts[idx];
                  return ActionChip(
                    backgroundColor: const Color(0xfff4f5f7),
                    side: const BorderSide(color: sakuraBorder),
                    label: Text(
                      prompt,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: brand,
                      ),
                    ),
                    onPressed: _sending
                        ? null
                        : () => _send(messageType: 'text', body: prompt),
                  );
                },
              ),
            ),
          _composer(),
        ],
      ),
    );
  }

  Widget _productContextBanner(Product product) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 2),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xfff4f5f7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: sakuraBorder),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 44,
              height: 44,
              child: ProductImage(src: product.image),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xff111827),
                  ),
                ),
                Text(
                  vnd(product.price),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: brand,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: _sending
                ? null
                : () => _send(
                      messageType: 'product_card',
                      productId: product.id,
                      body: 'Mình muốn hỏi tư vấn sản phẩm ${product.name}',
                      onSuccess: () => setState(() => _pendingProduct = null),
                    ),
            style: FilledButton.styleFrom(
              backgroundColor: brand,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'Gửi sản phẩm này',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _orderContextBanner(Json order) {
    final oid = str(order['id']);
    final payable = integer(
        object(object(order['amounts'])['agreed'])['payableVnd'] ??
            order['agreedPayableVnd'] ??
            order['total']);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 2),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xfff4f5f7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: sakuraBorder),
      ),
      child: Row(
        children: [
          const Icon(Icons.receipt_long_outlined, color: brand, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Đơn hàng $oid',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xff111827),
                  ),
                ),
                if (payable > 0)
                  Text(
                    vnd(payable),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: brand,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: _sending
                ? null
                : () => _send(
                      messageType: 'order_card',
                      orderId: oid,
                      body: 'Mình cần hỗ trợ đơn hàng $oid',
                      onSuccess: () => setState(() => _pendingOrder = null),
                    ),
            style: FilledButton.styleFrom(
              backgroundColor: brand,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'Gửi đơn hàng này',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessage(Json m) {
    final senderType = str(m['senderType']);
    final msgType = str(m['messageType']);
    final body = str(m['body']);
    final payload = object(m['payload']);

    if (senderType == 'system' || msgType == 'system') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xfff9fafb),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xffe5e7eb)),
            ),
            child: Text(
              body,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                height: 1.4,
                color: Color(0xff6b7280),
              ),
            ),
          ),
        ),
      );
    }

    final isMine = senderType == 'customer';
    final imgBytes =
        msgType == 'image' ? _decodeDataUrl(m['imageDataUrl'] as String?) : null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Align(
        alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 290),
          child: Column(
            crossAxisAlignment:
                isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (!isMine && str(m['senderName']).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 3),
                  child: Text(
                    str(m['senderName']),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xff6b7280),
                    ),
                  ),
                ),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isMine ? brand : const Color(0xfff4f5f7),
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(14),
                    topRight: const Radius.circular(14),
                    bottomLeft: Radius.circular(isMine ? 14 : 4),
                    bottomRight: Radius.circular(isMine ? 4 : 14),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (imgBytes != null) ...[
                      GestureDetector(
                        onTap: () => _openLightbox(imgBytes),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.memory(
                            imgBytes,
                            width: 210,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      if (body.isNotEmpty) const SizedBox(height: 6),
                    ],
                    if (msgType == 'product_card') ...[
                      _productCardBubble(payload),
                      if (body.isNotEmpty) const SizedBox(height: 6),
                    ],
                    if (msgType == 'order_card') ...[
                      _orderCardBubble(payload),
                      if (body.isNotEmpty) const SizedBox(height: 6),
                    ],
                    if (body.isNotEmpty)
                      Text(
                        body,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.4,
                          color:
                              isMine ? Colors.white : const Color(0xff111827),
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

  Widget _productCardBubble(Json payload) {
    final pid = str(payload['productId']);
    final name = str(payload['name']);
    final image = str(payload['image']);
    final priceVnd = integer(payload['priceVnd']);
    final unit = str(payload['unit']);
    final matched = shop.product(pid);

    return Container(
      width: 245,
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xffe5e7eb)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 46,
                  height: 46,
                  child: ProductImage(src: image),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? 'Sản phẩm Konni Mart' : name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xff111827),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${vnd(priceVnd)}${unit.isNotEmpty ? ' / $unit' : ''}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: brand,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (pid.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                if (matched != null)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) =>
                              ProductPage(shop: shop, product: matched),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xff111827),
                        side: const BorderSide(color: Color(0xffe5e7eb)),
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('Xem', style: TextStyle(fontSize: 11.5)),
                    ),
                  ),
                if (matched != null) const SizedBox(width: 6),
                Expanded(
                  child: FilledButton(
                    onPressed: matched == null ||
                            !matched.purchasable ||
                            matched.stock <= 0 ||
                            shop.checkoutLocked
                        ? null
                        : () {
                            shop.setQuantity(pid, (shop.cart[pid] ?? 0) + 1);
                            showAppToast(
                              context,
                              message: 'Đã thêm ${matched.name} vào giỏ',
                              icon: Icons.shopping_cart_outlined,
                              iconColor: const Color(0xff16794f),
                            );
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor: brand,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      'Thêm vào giỏ',
                      style:
                          TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _orderCardBubble(Json payload) {
    final oid = str(payload['orderId']);
    final payableVnd = integer(payload['payableVnd']);
    final itemCount = integer(payload['itemCount']);
    return InkWell(
      onTap: oid.isEmpty
          ? null
          : () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => OrderDetailPage(shop: shop, id: oid),
                ),
              ),
      child: Container(
        width: 235,
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xffe5e7eb)),
        ),
        child: Row(
          children: [
            const Icon(Icons.receipt_long_outlined, size: 20, color: brand),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Đơn $oid',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xff111827),
                    ),
                  ),
                  Text(
                    '$itemCount món · ${vnd(payableVnd)}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xff6b7280),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                size: 18, color: Color(0xff9ca3af)),
          ],
        ),
      ),
    );
  }

  Widget _composer() {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Color(0xffe5e7eb))),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              tooltip: 'Gửi hình ảnh',
              onPressed: _sending ? null : _pickAndSendImage,
              icon: const Icon(Icons.image_outlined, color: Color(0xff4b5563)),
            ),
            Expanded(
              child: TextField(
                controller: _textController,
                minLines: 1,
                maxLines: 3,
                textInputAction: TextInputAction.send,
                onSubmitted: (val) {
                  if (val.trim().isNotEmpty && !_sending) {
                    _send(
                      messageType: 'text',
                      body: val,
                      onSuccess: () => _textController.clear(),
                    );
                  }
                },
                style: const TextStyle(fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Nhắn hỏi sữa, bỉm, date hoặc đơn hàng...',
                  hintStyle: const TextStyle(
                      fontSize: 13.5, color: Color(0xff9ca3af)),
                  filled: true,
                  fillColor: const Color(0xfff4f5f7),
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filled(
              tooltip: 'Gửi tin nhắn',
              onPressed: _sending
                  ? null
                  : () {
                      final txt = _textController.text.trim();
                      if (txt.isEmpty) return;
                      _send(
                        messageType: 'text',
                        body: txt,
                        onSuccess: () => _textController.clear(),
                      );
                    },
              style: IconButton.styleFrom(
                backgroundColor: brand,
                foregroundColor: Colors.white,
              ),
              icon: _sending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.send_rounded, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}
