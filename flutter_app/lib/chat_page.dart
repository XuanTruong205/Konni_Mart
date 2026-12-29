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
      final target = _scrollController.position.maxScrollExtent;
      if (MediaQuery.disableAnimationsOf(context)) {
        _scrollController.jumpTo(target);
      } else {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 220),
          curve: KonniMotion.curve,
        );
      }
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
                tooltip: 'Đóng',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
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
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final largeText = textScale > 1.5;
    final toolbarHeight =
        largeText ? (textScale * 44.0).clamp(72.0, 120.0) : 56.0;
    return Scaffold(
      backgroundColor: KonniColors.canvas,
      appBar: AppBar(
        toolbarHeight: toolbarHeight,
        backgroundColor: KonniColors.canvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 0,
        title: Row(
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
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.shop.catalog?.storeName.isNotEmpty == true
                        ? widget.shop.catalog!.storeName
                        : 'Konni Mart',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.15,
                      color: KonniColors.ink,
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        margin: const EdgeInsets.only(right: 5),
                        decoration: BoxDecoration(
                          color: _isStoreOpen
                              ? KonniColors.success
                              : KonniColors.gold,
                          shape: BoxShape.circle,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          _isStoreOpen
                              ? 'Đang trực · $_storeHours'
                              : 'Ngoài giờ ($_storeHours) · Lưu tin nhắn',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: _isStoreOpen
                                ? KonniColors.success
                                : const Color(0xffb45309),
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
        actions: [
          IconButton(
            tooltip: 'Gọi Hotline $_supportPhone',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.phone_outlined, color: KonniColors.ink),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _supportPhone));
              showAppToast(
                context,
                message: 'Đã sao chép Hotline $_supportPhone',
                icon: Icons.phone_outlined,
                iconColor: KonniColors.brand,
              );
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          if (_pendingProduct != null || _pendingOrder != null)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight:
                    (MediaQuery.sizeOf(context).height * 0.30).clamp(96, 240),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_pendingProduct != null)
                      _productContextBanner(_pendingProduct!),
                    if (_pendingOrder != null)
                      _orderContextBanner(_pendingOrder!),
                  ],
                ),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: KonniColors.brand),
                  )
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 64,
                                height: 64,
                                decoration: const BoxDecoration(
                                  color: KonniColors.dangerSoft,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 28,
                                  color: KonniColors.danger,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  height: 1.45,
                                  color: KonniColors.inkMuted,
                                ),
                              ),
                              const SizedBox(height: 16),
                              FilledButton(
                                onPressed: _loadInitial,
                                style: FilledButton.styleFrom(
                                  elevation: 0,
                                  backgroundColor: KonniColors.brand,
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size(140, 48),
                                  visualDensity: VisualDensity.standard,
                                  shape: const StadiumBorder(),
                                  textStyle: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                child: const Text('Thử lại'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                        itemCount: _messages.length,
                        itemBuilder: (_, idx) => _buildMessage(_messages[idx]),
                      ),
          ),
          if (!_loading && _error == null && _quickPrompts.isNotEmpty)
            _quickPromptsStrip(),
          _composer(),
        ],
      ),
    );
  }

  Widget _quickPromptsStrip() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      child: Row(
        children: [
          for (var i = 0; i < _quickPrompts.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Material(
              color: KonniColors.surfaceMuted,
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: _sending
                    ? null
                    : () => _send(messageType: 'text', body: _quickPrompts[i]),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Center(
                      child: Text(
                        _quickPrompts[i],
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _sending
                              ? KonniColors.inkSubtle
                              : KonniColors.brand,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _productContextBanner(Product product) {
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
    final sendBtn = FilledButton(
      onPressed: _sending
          ? null
          : () => _send(
                messageType: 'product_card',
                productId: product.id,
                body: 'Mình muốn hỏi tư vấn sản phẩm ${product.name}',
                onSuccess: () => setState(() => _pendingProduct = null),
              ),
      style: FilledButton.styleFrom(
        elevation: 0,
        backgroundColor: KonniColors.brand,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        minimumSize: const Size(0, 44),
        visualDensity: VisualDensity.standard,
        shape: const StadiumBorder(),
      ),
      child: const Text(
        'Gửi sản phẩm này',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );

    final infoRow = Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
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
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: KonniColors.ink,
                ),
              ),
              Text(
                vnd(product.price),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: KonniColors.brand,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        if (!largeText) ...[
          const SizedBox(width: 8),
          sendBtn,
        ],
      ],
    );

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: KonniColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(16),
      ),
      child: largeText
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                infoRow,
                const SizedBox(height: 10),
                sendBtn,
              ],
            )
          : infoRow,
    );
  }

  Widget _orderContextBanner(Json order) {
    final oid = str(order['id']);
    final payable = integer(
        object(object(order['amounts'])['agreed'])['payableVnd'] ??
            order['agreedPayableVnd'] ??
            order['total']);
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
    final sendBtn = FilledButton(
      onPressed: _sending
          ? null
          : () => _send(
                messageType: 'order_card',
                orderId: oid,
                body: 'Mình cần hỗ trợ đơn hàng $oid',
                onSuccess: () => setState(() => _pendingOrder = null),
              ),
      style: FilledButton.styleFrom(
        elevation: 0,
        backgroundColor: KonniColors.brand,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        minimumSize: const Size(0, 44),
        visualDensity: VisualDensity.standard,
        shape: const StadiumBorder(),
      ),
      child: const Text(
        'Gửi đơn hàng này',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );

    final infoRow = Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: const BoxDecoration(
            color: KonniColors.brandSoft,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.receipt_long_outlined,
            color: KonniColors.brand,
            size: 20,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Đơn hàng $oid',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: KonniColors.ink,
                ),
              ),
              if (payable > 0)
                Text(
                  vnd(payable),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: KonniColors.brand,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
        ),
        if (!largeText) ...[
          const SizedBox(width: 8),
          sendBtn,
        ],
      ],
    );

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: KonniColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(16),
      ),
      child: largeText
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                infoRow,
                const SizedBox(height: 10),
                sendBtn,
              ],
            )
          : infoRow,
    );
  }

  Widget _buildMessage(Json m) {
    final senderType = str(m['senderType']);
    final msgType = str(m['messageType']);
    final body = str(m['body']);
    final payload = object(m['payload']);

    if (senderType == 'system' || msgType == 'system') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: KonniColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              body,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                height: 1.4,
                color: KonniColors.inkMuted,
              ),
            ),
          ),
        ),
      );
    }

    final isMine = senderType == 'customer';
    final imgBytes =
        msgType == 'image' ? _decodeDataUrl(m['imageDataUrl'] as String?) : null;
    final bubbleMaxWidth =
        (MediaQuery.sizeOf(context).width * 0.82).clamp(220.0, 300.0);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Align(
        alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: bubbleMaxWidth),
          child: Column(
            crossAxisAlignment:
                isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (!isMine && str(m['senderName']).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 6, bottom: 4),
                  child: Text(
                    str(m['senderName']),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: KonniColors.inkMuted,
                    ),
                  ),
                ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isMine ? KonniColors.brand : KonniColors.surfaceMuted,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(20),
                    topRight: const Radius.circular(20),
                    bottomLeft: Radius.circular(isMine ? 20 : 6),
                    bottomRight: Radius.circular(isMine ? 6 : 20),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (imgBytes != null) ...[
                      Semantics(
                        button: true,
                        label: 'Xem ảnh lớn',
                        child: GestureDetector(
                          onTap: () => _openLightbox(imgBytes),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.memory(
                              imgBytes,
                              width: 210,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
                      if (body.isNotEmpty) const SizedBox(height: 6),
                    ],
                    if (msgType == 'product_card') ...[
                      _productCardBubble(payload),
                      if (body.isNotEmpty) const SizedBox(height: 8),
                    ],
                    if (msgType == 'order_card') ...[
                      _orderCardBubble(payload),
                      if (body.isNotEmpty) const SizedBox(height: 8),
                    ],
                    if (body.isNotEmpty)
                      Text(
                        body,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.42,
                          color: isMine ? Colors.white : KonniColors.ink,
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
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;

    final viewBtn = matched != null
        ? OutlinedButton(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => ProductPage(shop: shop, product: matched),
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: KonniColors.ink,
              side: const BorderSide(color: KonniColors.border),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              minimumSize: const Size(0, 44),
              visualDensity: VisualDensity.standard,
              shape: const StadiumBorder(),
            ),
            child: const Text(
              'Xem',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          )
        : null;

    final addBtn = FilledButton(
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
                iconColor: KonniColors.success,
              );
            },
      style: FilledButton.styleFrom(
        elevation: 0,
        backgroundColor: KonniColors.brand,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        minimumSize: const Size(0, 44),
        visualDensity: VisualDensity.standard,
        shape: const StadiumBorder(),
      ),
      child: const Text(
        'Thêm vào giỏ',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 256),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: ProductImage(src: image),
                  ),
                ),
                const SizedBox(width: 10),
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
                          color: KonniColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${vnd(priceVnd)}${unit.isNotEmpty ? ' / $unit' : ''}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: KonniColors.brand,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (pid.isNotEmpty) ...[
              const SizedBox(height: 10),
              if (largeText)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (viewBtn != null) ...[
                      viewBtn,
                      const SizedBox(height: 6),
                    ],
                    addBtn,
                  ],
                )
              else
                Row(
                  children: [
                    if (viewBtn != null) ...[
                      Expanded(child: viewBtn),
                      const SizedBox(width: 6),
                    ],
                    Expanded(flex: viewBtn != null ? 2 : 1, child: addBtn),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _orderCardBubble(Json payload) {
    final oid = str(payload['orderId']);
    final payableVnd = integer(payload['payableVnd']);
    final itemCount = integer(payload['itemCount']);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 256),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: oid.isEmpty
              ? null
              : () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => OrderDetailPage(shop: shop, id: oid),
                    ),
                  ),
          child: Padding(
            padding: const EdgeInsets.all(10),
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
                    Icons.receipt_long_outlined,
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
                        'Đơn $oid',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: KonniColors.ink,
                        ),
                      ),
                      Text(
                        '$itemCount món · ${vnd(payableVnd)}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: KonniColors.inkMuted,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: KonniColors.inkSubtle,
                ),
              ],
            ),
          ),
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
          color: KonniColors.canvas,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              tooltip: 'Gửi hình ảnh',
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              onPressed: _sending ? null : _pickAndSendImage,
              icon: const Icon(
                Icons.image_outlined,
                color: KonniColors.inkSecondary,
              ),
            ),
            const SizedBox(width: 2),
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
                style: const TextStyle(fontSize: 14, color: KonniColors.ink),
                decoration: InputDecoration(
                  hintText: 'Nhắn hỏi sữa, bỉm, date hoặc đơn hàng...',
                  hintStyle: const TextStyle(
                    fontSize: 13.5,
                    color: KonniColors.inkSubtle,
                  ),
                  filled: true,
                  fillColor: KonniColors.surfaceMuted,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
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
                backgroundColor: KonniColors.brand,
                foregroundColor: Colors.white,
                minimumSize: const Size(44, 44),
              ),
              icon: _sending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send_rounded, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}
