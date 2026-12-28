import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

class ZaloUserPayload {
  const ZaloUserPayload({
    required this.ok,
    this.id = '',
    this.name = '',
    this.avatar = '',
    this.accessToken = '',
    this.phoneToken = '',
    this.reason = '',
  });

  final bool ok;
  final String id;
  final String name;
  final String avatar;
  final String accessToken;
  final String phoneToken;
  final String reason;
}

class ZaloFollowResult {
  const ZaloFollowResult({required this.ok, this.reason = ''});
  final bool ok;
  final String reason;
}

@JS('__konniZaloBridge.isAvailable')
external JSBoolean _jsIsAvailable();

@JS('__konniZaloBridge.getUserInfo')
external JSPromise<JSString> _jsGetUserInfo();

@JS('__konniZaloBridge.followOA')
external JSPromise<JSString> _jsFollowOa(JSString oaId);

bool isZaloMiniAppRuntime() {
  try {
    return _jsIsAvailable().toDart;
  } catch (_) {
    return false;
  }
}

Future<ZaloUserPayload> requestZaloIdentity() async {
  try {
    final raw = (await _jsGetUserInfo().toDart).toDart;
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return ZaloUserPayload(
      ok: map['ok'] == true,
      id: (map['id'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      avatar: (map['avatar'] ?? '').toString(),
      accessToken: (map['accessToken'] ?? '').toString(),
      phoneToken: (map['phoneToken'] ?? '').toString(),
      reason: (map['reason'] ?? '').toString(),
    );
  } catch (_) {
    return const ZaloUserPayload(ok: false, reason: 'BRIDGE_ERROR');
  }
}

Future<ZaloFollowResult> followZaloOfficialAccount(String oaId) async {
  if (oaId.trim().isEmpty) {
    return const ZaloFollowResult(ok: false, reason: 'OA_ID_MISSING');
  }
  try {
    final raw = (await _jsFollowOa(oaId.trim().toJS).toDart).toDart;
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return ZaloFollowResult(
      ok: map['ok'] == true,
      reason: (map['reason'] ?? '').toString(),
    );
  } catch (_) {
    return const ZaloFollowResult(ok: false, reason: 'BRIDGE_ERROR');
  }
}

bool openExternalUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
    return false;
  }
  try {
    web.window.open(url, '_blank', 'noopener,noreferrer');
    return true;
  } catch (_) {
    return false;
  }
}
