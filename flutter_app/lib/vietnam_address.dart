// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'purchase_ui.dart';

class VietnamAddressDirectory {
  VietnamAddressDirectory(this.provinces);
  final List<Json> provinces;
  static Future<VietnamAddressDirectory>? _cached;
  static VietnamAddressDirectory? _loaded;
  static VietnamAddressDirectory? get cached => _loaded;
  static Future<VietnamAddressDirectory> load() =>
      _cached ??= _load().then((dir) {
        _loaded = dir;
        return dir;
      }).catchError((Object e) {
        _cached = null;
        throw e;
      });
  static Future<VietnamAddressDirectory> _load() async => fromJson(jsonDecode(
      await rootBundle.loadString('assets/vietnam-divisions-v2.json')));
  static VietnamAddressDirectory fromJson(Object? value) {
    final list = rows(value);
    if (list.isEmpty ||
        list.any((p) =>
            p['code'] is! int ||
            str(p['name']).isEmpty ||
            rows(p['wards']).isEmpty))
      throw const FormatException('Invalid address directory');
    if (list.map((p) => p['code']).toSet().length != list.length)
      throw const FormatException('Duplicate province code');
    final wards = <int>{};
    for (final p in list) {
      for (final w in rows(p['wards'])) {
        if (w['code'] is! int ||
            str(w['name']).isEmpty ||
            !wards.add(w['code'])) throw const FormatException('Invalid ward');
      }
    }
    return VietnamAddressDirectory(List.unmodifiable(list));
  }

  Json? province(Object? code) =>
      provinces.where((p) => p['code'] == code).firstOrNull;
  Json? ward(Object? provinceCode, Object? code) =>
      rows(province(provinceCode)?['wards'])
          .where((w) => w['code'] == code)
          .firstOrNull;
  Json? resolve(Json? saved) {
    if (saved == null) return null;
    final p = province(saved['provinceCode']);
    if (p == null) return null;
    final w = ward(p['code'], saved['wardCode']);
    return {
      'provinceCode': p['code'],
      'provinceName': p['name'],
      if (w != null) ...{'wardCode': w['code'], 'wardName': w['name']}
    };
  }

  Json? findByNames(String provinceName, String wardName) {
    final normProv = normalizeAddressWords(provinceName)
        .replaceFirst(RegExp(r'^(tinh|thanh pho) '), '');
    if (normProv.isEmpty) return null;
    final matchedProv = provinces.where((p) {
      final pNorm = normalizeAddressWords(str(p['name']))
          .replaceFirst(RegExp(r'^(tinh|thanh pho) '), '');
      return pNorm == normProv ||
          pNorm.contains(normProv) ||
          normProv.contains(pNorm);
    }).firstOrNull;
    if (matchedProv == null) return null;

    final normWard = normalizeAddressWords(wardName)
        .replaceFirst(RegExp(r'^(phuong|xa|thi tran) '), '');
    if (normWard.isEmpty) {
      return {
        'provinceCode': matchedProv['code'],
        'provinceName': matchedProv['name'],
      };
    }
    final wards = rows(matchedProv['wards']);
    final matchedWard = wards.where((w) {
      final wNorm = normalizeAddressWords(str(w['name']))
          .replaceFirst(RegExp(r'^(phuong|xa|thi tran) '), '');
      return wNorm == normWard;
    }).firstOrNull;
    return {
      'provinceCode': matchedProv['code'],
      'provinceName': matchedProv['name'],
      if (matchedWard != null) ...{
        'wardCode': matchedWard['code'],
        'wardName': matchedWard['name'],
      },
    };
  }
}

Json? resolveDeliveryZoneForAddress(
  List<Json> zones, {
  required String provinceName,
  required String wardName,
  String storeAddress = '',
}) {
  final active = zones.where((z) => z['active'] != false).toList();
  if (active.isEmpty) return null;

  bool isNationwide(Json z) {
    final n = normalizeAddressWords(str(z['name']));
    return n.contains('toan quoc') || n.contains('chuyen phat nhanh');
  }

  final normProv = normalizeAddressWords(provinceName)
      .replaceFirst(RegExp(r'^(tinh|thanh pho) '), '');
  final normWard = normalizeAddressWords(wardName)
      .replaceFirst(RegExp(r'^(phuong|xa|thi tran) '), '');
  final normStore = normalizeAddressWords(storeAddress);
  final inStoreProvince = normProv.isNotEmpty &&
      (normStore.isEmpty
          ? normProv == 'khanh hoa'
          : (' $normStore ').contains(' $normProv '));

  if (inStoreProvince && normWard.isNotEmpty) {
    for (final z in active) {
      if (isNationwide(z)) continue;
      final zoneCore = normalizeAddressWords(str(z['name']).split(',').first)
          .replaceFirst(RegExp(r'^(phuong|xa|thi tran) '), '');
      final keywords = z['ward_keywords'];
      final keys = <String>[
        zoneCore,
        if (keywords is List) ...keywords.whereType<String>().map(normalizeAddressWords),
      ].where((k) => k.isNotEmpty);
      if (keys.any((k) => k == normWard || ' $normWard '.contains(' $k '))) {
        return z;
      }
    }
  }

  return active.where(isNationwide).firstOrNull;
}

String composeAdministrativeAddress(String street, Json? selection) {
  final parts = [
    street.trim(),
    str(selection?['wardName']).trim(),
    str(selection?['provinceName']).trim()
  ];
  return parts.where((p) => p.isNotEmpty).join(', ');
}

class VietnamAddressFields extends StatefulWidget {
  const VietnamAddressFields(
      {super.key,
      required this.value,
      required this.enabled,
      required this.onChanged});
  final Json? value;
  final bool enabled;
  final ValueChanged<Json?> onChanged;
  @override
  State<VietnamAddressFields> createState() => _VietnamAddressFieldsState();
}

class _VietnamAddressFieldsState extends State<VietnamAddressFields> {
  late Future<VietnamAddressDirectory> directory =
      VietnamAddressDirectory.load();
  Future<void> _choose(VietnamAddressDirectory data,
      {required bool province}) async {
    final provinceAtOpen = widget.value?['provinceCode'];
    final options = province
        ? data.provinces
        : rows(data.province(widget.value?['provinceCode'])?['wards']);
    if (options.isEmpty) return;
    final chosen = await showModalBottomSheet<Json>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (c) => _AddressSearchSheet(
            title: province ? 'Chọn tỉnh / thành phố' : 'Chọn phường / xã',
            options: options,
            selected: widget.value?[province ? 'provinceCode' : 'wardCode']));
    if (!mounted || chosen == null) return;
    if (!province &&
        (widget.value?['provinceCode'] != provinceAtOpen ||
            data.ward(provinceAtOpen, chosen['code']) == null)) return;
    if (province) {
      if (chosen['code'] == widget.value?['provinceCode']) return;
      widget.onChanged(
          {'provinceCode': chosen['code'], 'provinceName': chosen['name']});
    } else
      widget.onChanged({
        ...?data.resolve(widget.value),
        'wardCode': chosen['code'],
        'wardName': chosen['name']
      });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<VietnamAddressDirectory>(
      initialData: VietnamAddressDirectory._loaded,
      future: directory,
      builder: (c, s) {
        if (s.hasError)
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                    'Chưa mở được danh mục địa chỉ. Thử lại hoặc nhập địa chỉ đầy đủ bên dưới.',
                    style: TextStyle(fontSize: 12, color: inkMuted)),
                TextButton(
                    onPressed: widget.enabled
                        ? () => setState(
                            () => directory = VietnamAddressDirectory.load())
                        : null,
                    child: const Text('Tải lại danh mục'))
              ]);
        final data = s.data;
        final value = data?.resolve(widget.value);
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _field('Tỉnh / thành phố', str(value?['provinceName']),
                  key: const Key('address-province'),
                  onTap: widget.enabled && data != null
                      ? () => _choose(data, province: true)
                      : null),
              const SizedBox(height: 12),
              _field('Phường / xã', str(value?['wardName']),
                  key: const Key('address-ward'),
                  onTap: widget.enabled && data != null && value != null
                      ? () => _choose(data, province: false)
                      : null),
              if (s.data == null && s.connectionState != ConnectionState.done)
                const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: LinearProgressIndicator(minHeight: 2)),
              const SizedBox(height: 6),
              const Text('Địa chỉ hiện hành gồm tỉnh/thành phố và phường/xã.',
                  style: TextStyle(fontSize: 11, color: inkMuted)),
            ]);
      });
  Widget _field(String label, String value, {Key? key, VoidCallback? onTap}) =>
      Semantics(
          button: true,
          enabled: onTap != null,
          label: '$label ${value.isEmpty ? 'Chưa chọn' : value}',
          child: Material(
              color: const Color(0xffffffff),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: sakuraBorder)),
              child: InkWell(
                  key: key,
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 13, vertical: 12),
                      child: Row(children: [
                        const Icon(Icons.location_on_outlined,
                            size: 19, color: inkMuted),
                        const SizedBox(width: 10),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(label,
                                  style: const TextStyle(
                                      fontSize: 11, color: inkMuted)),
                              const SizedBox(height: 3),
                              Text(
                                  value.isEmpty
                                      ? 'Chọn ${label.toLowerCase()}'
                                      : value,
                                  style: TextStyle(
                                      fontSize: 13,
                                      color:
                                          onTap == null ? inkMuted : inkDark))
                            ])),
                        const Icon(Icons.keyboard_arrow_down,
                            size: 20, color: inkMuted)
                      ])))));
}

class _AddressSearchSheet extends StatefulWidget {
  const _AddressSearchSheet(
      {required this.title, required this.options, this.selected});
  final String title;
  final List<Json> options;
  final Object? selected;
  @override
  State<_AddressSearchSheet> createState() => _AddressSearchSheetState();
}

class _AddressSearchSheetState extends State<_AddressSearchSheet> {
  final _ctrl = TextEditingController();
  String query = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens =
        normalizeAddressWords(query).split(' ').where((t) => t.isNotEmpty);
    final options = widget.options
        .where((o) => tokens
            .every((t) => normalizeAddressWords(str(o['name'])).contains(t)))
        .toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .82,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            16, 10, 16, 12 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: const Color(0xffd1d5db),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: inkDark,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Đóng danh sách',
                  constraints:
                      const BoxConstraints(minWidth: 44, minHeight: 44),
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: inkMuted),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _ctrl,
              autofocus: false,
              decoration: InputDecoration(
                hintText: 'Tìm kiếm tên, có hoặc không dấu',
                hintStyle: const TextStyle(
                  fontSize: 13.5,
                  color: Color(0xff9ca3af),
                ),
                prefixIcon: const Icon(Icons.search_rounded,
                    size: 20, color: inkMuted),
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Xóa từ khóa',
                        constraints:
                            const BoxConstraints(minWidth: 44, minHeight: 44),
                        onPressed: () {
                          _ctrl.clear();
                          setState(() => query = '');
                        },
                        icon: const Icon(Icons.close_rounded,
                            size: 18, color: inkMuted),
                      ),
                filled: true,
                fillColor: const Color(0xfff6f7f8),
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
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
                  borderSide: const BorderSide(color: inkDark, width: 1.3),
                ),
              ),
              onChanged: (v) => setState(() => query = v),
            ),
            const SizedBox(height: 10),
            const Divider(height: 1, color: Color(0xffe5e7eb)),
            Expanded(
              child: options.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: const Color(0xfff3f4f6),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(Icons.search_off_rounded,
                                  size: 24, color: inkMuted),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Không tìm thấy địa chỉ phù hợp',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: inkDark,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Thử nhập tên ngắn hơn hoặc gõ không dấu.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: options.length,
                      separatorBuilder: (_, __) =>
                          const Divider(height: 1, color: Color(0xfff1f5f9)),
                      itemBuilder: (c, i) {
                        final o = options[i];
                        final selected = o['code'] == widget.selected;
                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          tileColor:
                              selected ? const Color(0xfffff1f2) : null,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 2),
                          title: Text(
                            str(o['name']),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight:
                                  selected ? FontWeight.w700 : FontWeight.w500,
                              color: selected ? brand : inkDark,
                            ),
                          ),
                          trailing: selected
                              ? const Icon(Icons.check_circle_rounded,
                                  size: 20, color: brand)
                              : null,
                          onTap: () => Navigator.pop(context, o),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
