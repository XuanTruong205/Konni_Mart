// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'package:flutter/material.dart';

/// Keeps visited tabs alive while the viewport lays out only the current page
/// (plus adjacent page during interactive finger swipe when [onIndexChanged] is provided).
class RetainedTabView extends StatefulWidget {
  const RetainedTabView({
    super.key,
    required this.index,
    required this.children,
    this.onIndexChanged,
    this.onPrepareIndex,
  });

  final int index;
  final List<Widget> children;

  /// When provided, enables finger-tracking horizontal swipe between tabs with
  /// subtle parallax scale/fade while dragging.
  final ValueChanged<int>? onIndexChanged;

  /// Notifies the parent as soon as an adjacent tab starts sliding into view so
  /// lazy tab content mounts before the user's finger reveals it.
  final ValueChanged<int>? onPrepareIndex;

  @override
  State<RetainedTabView> createState() => _RetainedTabViewState();
}

class _RetainedTabViewState extends State<RetainedTabView>
    with SingleTickerProviderStateMixin {
  late final PageController _controller =
      PageController(initialPage: widget.index);
  late final List<Widget> _content = List.of(widget.children);
  late final List<Widget?> _pages = List.filled(widget.children.length, null);
  late final AnimationController _switchCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 230),
    value: 1.0,
  );
  int _direction = 1;
  bool _programmaticAnim = false;
  int? _preparedNeighbor;

  Widget _page(int index, bool active) => _RetainedPage(
        key: ValueKey(index),
        child: TickerMode(enabled: active, child: _content[index]),
      );

  @override
  void initState() {
    super.initState();
    _pages[widget.index] = _page(widget.index, true);
    _controller.addListener(_onScrollPosition);
  }

  void _onScrollPosition() {
    if (widget.onIndexChanged == null ||
        _programmaticAnim ||
        !_controller.hasClients ||
        !_controller.position.hasContentDimensions) {
      return;
    }
    final page = _controller.page;
    if (page == null) return;
    final diff = page - widget.index;
    if (diff.abs() < 0.03) return;
    final candidate =
        (diff > 0 ? widget.index + 1 : widget.index - 1).clamp(
      0,
      widget.children.length - 1,
    );
    if (candidate == widget.index || _preparedNeighbor == candidate) return;
    _preparedNeighbor = candidate;
    if (_pages[candidate] == null) {
      setState(() {
        _content[candidate] = widget.children[candidate];
        _pages[candidate] = _page(candidate, true);
      });
    }
    widget.onPrepareIndex?.call(candidate);
  }

  @override
  void didUpdateWidget(covariant RetainedTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    assert(oldWidget.children.length == widget.children.length);
    if (oldWidget.index != widget.index && _pages[oldWidget.index] != null) {
      _pages[oldWidget.index] = _page(oldWidget.index, false);
    }
    _content[widget.index] = widget.children[widget.index];
    _pages[widget.index] = _page(widget.index, true);
    if (_preparedNeighbor != null &&
        _preparedNeighbor != widget.index &&
        _preparedNeighbor != oldWidget.index &&
        _pages[_preparedNeighbor!] != null) {
      _pages[_preparedNeighbor!] = _page(_preparedNeighbor!, false);
    }
    _preparedNeighbor = null;

    if (oldWidget.index != widget.index && _controller.hasClients) {
      _direction = widget.index > oldWidget.index ? 1 : -1;
      final currentPage = _controller.page ?? oldWidget.index.toDouble();
      final distance = (currentPage - widget.index).abs();
      final reduceMotion = MediaQuery.disableAnimationsOf(context);

      // Already swiped there interactively
      if (distance < 0.02) return;

      // Neighboring tab tap with interactive swipe enabled -> smooth finger-like slide
      if (widget.onIndexChanged != null && !reduceMotion && distance <= 1.05) {
        _programmaticAnim = true;
        unawaited(
          _controller
              .animateToPage(
                widget.index,
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
              )
              .whenComplete(() => _programmaticAnim = false),
        );
      } else {
        // Distant tab jump (e.g. tab 0 -> tab 3) -> instant jump without laying out intermediate tabs + directional slide-in
        _controller.jumpToPage(widget.index);
        if (!reduceMotion) {
          _switchCtrl.forward(from: 0.0);
        }
      }
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onScrollPosition);
    _switchCtrl.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final swipeEnabled = widget.onIndexChanged != null;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    final pageView = PageView.builder(
      controller: _controller,
      physics: swipeEnabled
          ? const PageScrollPhysics(parent: BouncingScrollPhysics())
          : const NeverScrollableScrollPhysics(),
      onPageChanged: swipeEnabled
          ? (newIdx) {
              if (!_programmaticAnim && newIdx != widget.index) {
                widget.onIndexChanged?.call(newIdx);
              }
            }
          : null,
      itemCount: widget.children.length,
      itemBuilder: (context, index) {
        final pageChild = _pages[index] ?? const SizedBox.shrink();
        if (!swipeEnabled || reduceMotion) return pageChild;
        return AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            if (!_controller.hasClients ||
                !_controller.position.hasContentDimensions) {
              return child!;
            }
            final page = _controller.page ?? widget.index.toDouble();
            final delta = (page - index).clamp(-1.0, 1.0);
            if (delta.abs() < 0.001) return child!;
            final scale = 1.0 - delta.abs() * 0.035;
            final opacity = 1.0 - delta.abs() * 0.22;
            return Opacity(
              opacity: opacity.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: scale,
                alignment:
                    delta > 0 ? Alignment.centerRight : Alignment.centerLeft,
                child: child,
              ),
            );
          },
          child: pageChild,
        );
      },
    );

    if (reduceMotion) return pageView;
    return AnimatedBuilder(
      animation: _switchCtrl,
      builder: (_, child) {
        final t = Curves.easeOutCubic.transform(_switchCtrl.value);
        final dx = (1.0 - t) * 18.0 * _direction;
        final opacity = 0.45 + 0.55 * t;
        return Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(dx, 0),
            child: child,
          ),
        );
      },
      child: pageView,
    );
  }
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
