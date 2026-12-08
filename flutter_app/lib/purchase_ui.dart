// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

const brand = Color(0xffc8102e);
const brandDeep = Color(0xff9e0b22);
const blush = Color(0xfffce8ec);
const sakuraLight = Color(0xfffff5f7);
const sakuraBorder = Color(0xfff3dce1);
const cream = Color(0xfffffdfb);
const purchaseTint = Color(0xfffcf2f4);
const inkDark = Color(0xff23181b);
const inkMuted = Color(0xff6f6064);
const goldStar = Color(0xffe89a1c);

const konniCardShadow = [
  BoxShadow(
    color: Color(0x0d7a1026),
    blurRadius: 12,
    offset: Offset(0, 4),
  ),
];

class PurchasePanel extends StatelessWidget {
  const PurchasePanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color = Colors.white,
    this.borderColor,
    this.elevationShadow = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color? borderColor;
  final bool elevationShadow;

  @override
  Widget build(BuildContext context) {
    final border = borderColor ?? sakuraBorder;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: elevationShadow ? konniCardShadow : null,
      ),
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class PurchaseBar extends StatelessWidget {
  const PurchaseBar({super.key, required this.child, this.safeArea = true});

  final Widget child;
  final bool safeArea;

  @override
  Widget build(BuildContext context) {
    final content = Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: child,
        ),
      ),
    );
    return Material(
      color: Colors.white,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top:
                BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
          ),
        ),
        child: safeArea ? SafeArea(top: false, child: content) : content,
      ),
    );
  }
}

class PurchaseEmpty extends StatelessWidget {
  const PurchaseEmpty(this.title,
      {super.key, required this.icon, this.message, this.action});

  final String title;
  final IconData icon;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PurchasePanel(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
      elevationShadow: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: blush,
            foregroundColor: brand,
            child: Icon(icon, size: 24),
          ),
          const SizedBox(height: 12),
          Text(title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                  color: inkDark, fontWeight: FontWeight.w700)),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(message!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: inkMuted)),
          ],
          if (action != null) ...[
            const SizedBox(height: 14),
            Center(child: action!),
          ],
        ],
      ),
    );
  }
}

class HomeSkeletonLoader extends StatelessWidget {
  const HomeSkeletonLoader({super.key});

  @override
  Widget build(BuildContext context) {
    const bone = Color(0xfff4e7ea);
    const cardBone = Color(0xfffcf6f7);
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 22,
                width: 210,
                decoration: BoxDecoration(
                    color: bone, borderRadius: BorderRadius.circular(8)),
              ),
              const SizedBox(height: 12),
              Container(
                height: 46,
                decoration: BoxDecoration(
                    color: bone, borderRadius: BorderRadius.circular(14)),
              ),
              const SizedBox(height: 14),
              Container(
                height: 156,
                decoration: BoxDecoration(
                    color: blush, borderRadius: BorderRadius.circular(20)),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: sakuraBorder),
                ),
                child: Column(children: [
                  Row(children: [
                    for (var i = 0; i < 4; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(
                        child: Column(children: [
                          Container(
                            height: 48,
                            decoration: BoxDecoration(
                                color: cardBone,
                                borderRadius: BorderRadius.circular(14)),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            height: 12,
                            decoration: BoxDecoration(
                                color: bone,
                                borderRadius: BorderRadius.circular(6)),
                          ),
                        ]),
                      ),
                    ],
                  ]),
                ]),
              ),
              const SizedBox(height: 16),
              Container(
                height: 18,
                width: 150,
                decoration: BoxDecoration(
                    color: bone, borderRadius: BorderRadius.circular(6)),
              ),
              const SizedBox(height: 10),
              Row(children: [
                for (var i = 0; i < 2; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      height: 240,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: sakuraBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            height: 120,
                            decoration: BoxDecoration(
                                color: cardBone,
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          const SizedBox(height: 10),
                          Container(
                              height: 14,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                  color: bone,
                                  borderRadius: BorderRadius.circular(6))),
                          const SizedBox(height: 6),
                          Container(
                              height: 14,
                              width: 90,
                              decoration: BoxDecoration(
                                  color: bone,
                                  borderRadius: BorderRadius.circular(6))),
                          const Spacer(),
                          Container(
                              height: 36,
                              decoration: BoxDecoration(
                                  color: blush,
                                  borderRadius: BorderRadius.circular(10))),
                        ],
                      ),
                    ),
                  ),
                ],
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
