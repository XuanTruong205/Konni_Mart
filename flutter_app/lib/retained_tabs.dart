// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

/// Keeps visited tabs alive while the viewport lays out only the current page.
class RetainedTabView extends StatefulWidget {
  const RetainedTabView(
      {super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  State<RetainedTabView> createState() => _RetainedTabViewState();
}

class _RetainedTabViewState extends State<RetainedTabView> {
  late final PageController _controller =
      PageController(initialPage: widget.index);
  late final List<Widget> _content = List.of(widget.children);
  late final List<Widget?> _pages = List.filled(widget.children.length, null);

  Widget _page(int index, bool active) => _RetainedPage(
        key: ValueKey(index),
        child: TickerMode(enabled: active, child: _content[index]),
      );

  @override
  void initState() {
    super.initState();
    _pages[widget.index] = _page(widget.index, true);
  }

  @override
  void didUpdateWidget(covariant RetainedTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    assert(oldWidget.children.length == widget.children.length);
    if (oldWidget.index != widget.index) {
      _pages[oldWidget.index] = _page(oldWidget.index, false);
    }
    _content[widget.index] = widget.children[widget.index];
    _pages[widget.index] = _page(widget.index, true);
    if (oldWidget.index != widget.index && _controller.hasClients) {
      _controller.jumpToPage(widget.index);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageView.builder(
        controller: _controller,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: widget.children.length,
        itemBuilder: (context, index) =>
            _pages[index] ?? const SizedBox.shrink(),
      );
}

class _RetainedPage extends StatefulWidget {
  const _RetainedPage({super.key, required this.child});
  final Widget child;
  @override
  State<_RetainedPage> createState() => _RetainedPageState();
}

class _RetainedPageState extends State<_RetainedPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
