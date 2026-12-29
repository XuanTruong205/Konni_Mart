// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'package:flutter/material.dart';

import 'konni_theme.dart' show KonniHorizontalGestureNotification, KonniMotion;

/// Keeps visited tabs alive while the viewport lays out only the current page
/// (plus adjacent page during interactive finger swipe when [onIndexChanged] is provided).
///
/// Includes a smart outer pointer tracker so horizontal tab swipes work reliably
/// even when the user touches on top of a nested horizontal carousel/shelf inside
/// [HomePage] that has already hit its scroll edge (essential inside mobile WebViews / Expo).
class RetainedTabView extends StatefulWidget {
  const RetainedTabView({
    super.key,
    required this.index,
    required this.children,
    this.onIndexChanged,
    this.onPrepareIndex,
    this.pagePosition,
  });

  final int index;
  final List<Widget> children;

  /// When provided, enables finger-tracking horizontal swipe between tabs with
  /// subtle parallax scale/fade while dragging.
  final ValueChanged<int>? onIndexChanged;

  /// Notifies the parent as soon as an adjacent tab starts sliding into view so
  /// lazy tab content mounts before the user's finger reveals it.
  final ValueChanged<int>? onPrepareIndex;

  /// Optional live page position notifier (`0.0 .. children.length - 1`) so
  /// external tab bars can track continuous finger-swipe progress in real time.
  final ValueNotifier<double>? pagePosition;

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
    duration: const Duration(milliseconds: 260),
    value: 1.0,
  );
  late final Animation<double> _switchCurved = CurvedAnimation(
    parent: _switchCtrl,
    curve: KonniMotion.curve,
  );
  late final Animation<double> _switchOpacity =
      Tween<double>(begin: 0.45, end: 1.0).animate(_switchCurved);
  late final List<_PageOpacityAnimation> _pageFadeAnims = List.generate(
    widget.children.length,
    (_) => _PageOpacityAnimation(1.0),
  );
  int _direction = 1;
  bool _programmaticAnim = false;
  int? _preparedNeighbor;

  // Smart fallback pointer tracking when an inner horizontal list (e.g. Flash Sale / Craving shelf)
  // wins the gesture arena at its boundary or inside a mobile WebView.
  int? _activePointer;
  Offset? _downPos;
  Duration? _downStamp;
  double? _startPage;
  double _innerHorizontalTravel = 0.0;
  bool _innerHorizontalClaimed = false;

  Widget _page(int index, bool active) => _RetainedPage(
        key: ValueKey(index),
        child: TickerMode(enabled: active, child: _content[index]),
      );

  @override
  void initState() {
    super.initState();
    _pages[widget.index] = _page(widget.index, true);
    widget.pagePosition?.value = widget.index.toDouble();
    _controller.addListener(_onScrollPosition);
  }

  void _onScrollPosition() {
    if (!_controller.hasClients ||
        !_controller.position.hasContentDimensions) {
      return;
    }
    final page = _controller.page;
    if (page == null) return;
    widget.pagePosition?.value =
        page.clamp(0.0, (widget.children.length - 1).toDouble());
    for (var i = 0; i < _pageFadeAnims.length; i++) {
      final delta = (page - i).abs().clamp(0.0, 1.0);
      _pageFadeAnims[i].value = (1.0 - delta * 0.22).clamp(0.0, 1.0);
    }

    if (widget.onIndexChanged == null || _programmaticAnim) {
      return;
    }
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

  void _handlePointerDown(PointerDownEvent event) {
    if (widget.onIndexChanged == null || _programmaticAnim) return;
    _activePointer = event.pointer;
    _downPos = event.position;
    _downStamp = event.timeStamp;
    _startPage = _controller.hasClients
        ? (_controller.page ?? widget.index.toDouble())
        : widget.index.toDouble();
    _innerHorizontalTravel = 0.0;
    _innerHorizontalClaimed = false;
  }

  void _handlePointerUp(PointerUpEvent event) {
    if (_activePointer != event.pointer) return;
    final startPos = _downPos;
    final startStamp = _downStamp;
    final startPage = _startPage;
    final innerTravel = _innerHorizontalTravel;
    final innerClaimed = _innerHorizontalClaimed;
    _activePointer = null;
    _downPos = null;
    _downStamp = null;
    _startPage = null;
    _innerHorizontalTravel = 0.0;
    _innerHorizontalClaimed = false;

    if (widget.onIndexChanged == null ||
        _programmaticAnim ||
        innerClaimed ||
        innerTravel > 28.0 ||
        startPos == null ||
        startStamp == null) {
      return;
    }

    // If PageView already settled or crossed halfway to another tab natively, let PageView finish.
    final currentPage = _controller.hasClients
        ? (_controller.page ?? widget.index.toDouble())
        : widget.index.toDouble();
    final pageTarget = currentPage.round();
    if (pageTarget != widget.index ||
        (startPage != null && (currentPage - startPage).abs() >= 0.48)) {
      return;
    }

    final dx = event.position.dx - startPos.dx;
    final dy = event.position.dy - startPos.dy;
    final dtMs = (event.timeStamp - startStamp).inMilliseconds;
    final vx = dtMs <= 0 ? 1000.0 : (dx.abs() / dtMs) * 1000.0;

    // Clear horizontal swipe intent: |dx| >= 56px and predominantly horizontal
    if (dx.abs() >= 56 &&
        dx.abs() > dy.abs() * 1.5 &&
        (dx.abs() >= 76 || vx >= 220)) {
      final nextIndex = (dx < 0 ? widget.index + 1 : widget.index - 1)
          .clamp(0, widget.children.length - 1);
      if (nextIndex != widget.index) {
        if (_pages[nextIndex] == null) {
          setState(() {
            _content[nextIndex] = widget.children[nextIndex];
            _pages[nextIndex] = _page(nextIndex, true);
          });
        }
        widget.onPrepareIndex?.call(nextIndex);
        widget.onIndexChanged?.call(nextIndex);
      }
    }
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    if (_activePointer == event.pointer) {
      _activePointer = null;
      _downPos = null;
      _downStamp = null;
      _startPage = null;
      _innerHorizontalTravel = 0.0;
      _innerHorizontalClaimed = false;
    }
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

    if (oldWidget.pagePosition != widget.pagePosition) {
      widget.pagePosition?.value = _controller.hasClients
          ? (_controller.page ?? widget.index.toDouble())
          : widget.index.toDouble();
    }

    if (oldWidget.index != widget.index && _controller.hasClients) {
      _direction = widget.index > oldWidget.index ? 1 : -1;
      final currentPage = _controller.page ?? oldWidget.index.toDouble();
      final distance = (currentPage - widget.index).abs();
      final reduceMotion = MediaQuery.disableAnimationsOf(context);

      // Already swiped there interactively
      if (distance < 0.02) {
        widget.pagePosition?.value = widget.index.toDouble();
        return;
      }

      // Smooth horizontal slide whenever switching tabs (up to 4 tabs across the bar)
      if (widget.onIndexChanged != null && !reduceMotion) {
        _programmaticAnim = true;
        final expectedIndex = widget.index;
        unawaited(
          _controller
              .animateToPage(
                expectedIndex,
                duration: Duration(
                  milliseconds: distance > 1.5 ? 360 : 290,
                ),
                curve: KonniMotion.curve,
              )
              .whenComplete(() {
            if (!mounted || widget.index != expectedIndex) return;
            _programmaticAnim = false;
            final settledPage = _controller.hasClients
                ? (_controller.page ?? expectedIndex.toDouble())
                : expectedIndex.toDouble();
            if ((settledPage - expectedIndex).abs() < 0.05) {
              widget.pagePosition?.value = expectedIndex.toDouble();
            }
          }),
        );
      } else {
        _controller.jumpToPage(widget.index);
        widget.pagePosition?.value = widget.index.toDouble();
        if (!reduceMotion) {
          _switchCtrl.forward(from: 0.0);
        }
      }
    } else if (oldWidget.index != widget.index) {
      widget.pagePosition?.value = widget.index.toDouble();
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
        final pageChild = RepaintBoundary(
          child: _pages[index] ?? const SizedBox.shrink(),
        );
        if (!swipeEnabled || reduceMotion) return pageChild;
        return FadeTransition(
          opacity: _pageFadeAnims[index],
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              if (!_controller.hasClients ||
                  !_controller.position.hasContentDimensions) {
                return child!;
              }
              final page = _controller.page ?? widget.index.toDouble();
              final delta = (page - index).clamp(-1.0, 1.0);
              if (delta.abs() < 0.001) return child!;
              final scale = 1.0 - delta.abs() * 0.032;
              return Transform.scale(
                scale: scale,
                alignment:
                    delta > 0 ? Alignment.centerRight : Alignment.centerLeft,
                child: child,
              );
            },
            child: pageChild,
          ),
        );
      },
    );

    Widget wrapped = pageView;
    if (swipeEnabled) {
      wrapped = NotificationListener<KonniHorizontalGestureNotification>(
        onNotification: (_) {
          _innerHorizontalClaimed = true;
          return true;
        },
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (notification) {
            final isOuterPage = notification.metrics is PageMetrics &&
                notification.depth == 0;
            if (!isOuterPage &&
                notification.metrics.axis == Axis.horizontal &&
                !notification.metrics.outOfRange) {
              final delta = notification.scrollDelta ?? 0.0;
              // Only count real in-bounds travel (ignore 0-extent shelves where maxScrollExtent <= 0)
              if (notification.metrics.maxScrollExtent > 1.0) {
                _innerHorizontalTravel += delta.abs();
              }
            }
            return false;
          },
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: _handlePointerDown,
            onPointerUp: _handlePointerUp,
            onPointerCancel: _handlePointerCancel,
            child: pageView,
          ),
        ),
      );
    }

    if (reduceMotion) return wrapped;
    return FadeTransition(
      opacity: _switchOpacity,
      child: AnimatedBuilder(
        animation: _switchCurved,
        builder: (_, child) => Transform.translate(
          offset: Offset((1.0 - _switchCurved.value) * 18.0 * _direction, 0),
          child: child,
        ),
        child: wrapped,
      ),
    );
  }
}

class _PageOpacityAnimation extends Animation<double>
    with
        AnimationEagerListenerMixin,
        AnimationLocalListenersMixin,
        AnimationLocalStatusListenersMixin {
  _PageOpacityAnimation(this._value);
  double _value;

  @override
  double get value => _value;

  set value(double next) {
    if ((_value - next).abs() < 0.0005) return;
    _value = next;
    notifyListeners();
  }

  @override
  AnimationStatus get status => AnimationStatus.completed;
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
