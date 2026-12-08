import 'package:flutter/material.dart';

/// Mount expensive tab contents after motion settles, then retain their state.
class TransitionAwareTab extends StatefulWidget {
  const TransitionAwareTab(
      {super.key,
      required this.controller,
      required this.index,
      required this.builder});
  final TabController controller;
  final int index;
  final WidgetBuilder builder;
  @override
  State<TransitionAwareTab> createState() => _TransitionAwareTabState();
}

class _TransitionAwareTabState extends State<TransitionAwareTab>
    with AutomaticKeepAliveClientMixin {
  Animation<double>? _routeAnimation;
  Animation<double>? _tabAnimation;
  bool _activated = false;
  bool _scheduled = false;
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _attachTab();
  }

  void _attachTab() {
    widget.controller.addListener(_scheduleActivation);
    _tabAnimation = widget.controller.animation;
    _tabAnimation?.addListener(_scheduleActivation);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animation = ModalRoute.of(context)?.animation;
    if (animation != _routeAnimation) {
      _routeAnimation?.removeStatusListener(_routeChanged);
      _routeAnimation = animation;
      animation?.addStatusListener(_routeChanged);
    }
    _scheduleActivation();
  }

  @override
  void didUpdateWidget(covariant TransitionAwareTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_scheduleActivation);
      _tabAnimation?.removeListener(_scheduleActivation);
      _attachTab();
    }
    _scheduleActivation();
  }

  bool get _settled =>
      widget.controller.index == widget.index &&
      !widget.controller.indexIsChanging &&
      ((_tabAnimation?.value ?? widget.index) - widget.index).abs() < 0.001 &&
      (_routeAnimation == null ||
          _routeAnimation!.status == AnimationStatus.completed);

  void _routeChanged(AnimationStatus _) => _scheduleActivation();

  void _scheduleActivation() {
    if (_activated || _scheduled || !_settled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted && !_activated && _settled) {
        setState(() => _activated = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return _activated
        ? widget.builder(context)
        : const Center(
            child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2)));
  }

  @override
  void dispose() {
    widget.controller.removeListener(_scheduleActivation);
    _tabAnimation?.removeListener(_scheduleActivation);
    _routeAnimation?.removeStatusListener(_routeChanged);
    super.dispose();
  }
}
