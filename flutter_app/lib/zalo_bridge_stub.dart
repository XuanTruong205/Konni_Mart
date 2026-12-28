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

bool isZaloMiniAppRuntime() => false;

Future<ZaloUserPayload> requestZaloIdentity() async =>
    const ZaloUserPayload(ok: false, reason: 'NOT_IN_ZALO');

Future<ZaloFollowResult> followZaloOfficialAccount(String oaId) async =>
    const ZaloFollowResult(ok: false, reason: 'NOT_IN_ZALO');

bool openExternalUrl(String url) => false;
