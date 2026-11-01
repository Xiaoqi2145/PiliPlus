import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

Widget tabBarView({
  required List<Widget> children,
  TabController? controller,
  ScrollPhysics? physics,
}) => _ProjectTabBarView(
  controller: controller,
  physics: physics ?? tabBarScrollPhysics,
  children: children,
);

class _ProjectTabBarView extends StatefulWidget {
  const _ProjectTabBarView({
    required this.children,
    this.controller,
    this.physics,
  });

  final List<Widget> children;
  final TabController? controller;
  final ScrollPhysics? physics;

  @override
  State<_ProjectTabBarView> createState() => _ProjectTabBarViewState();
}

class _ProjectTabBarViewState extends State<_ProjectTabBarView>
    with SingleTickerProviderStateMixin {
  late final TabController _fallbackController = TabController(
    length: widget.children.length,
    vsync: this,
  );
  PageController? _pageController;
  int _currentIndex = 0;

  TabController get _controller =>
      widget.controller ?? DefaultTabController.maybeOf(context) ?? _fallbackController;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _attachController();
    }
  }

  void _attachController() {
    final controller = _controller;
    _currentIndex = controller.index;
    _pageController?.dispose();
    _pageController = PageController(initialPage: _currentIndex);
    controller.addListener(_onTabChanged);
    controller.animation?.addListener(_onAnimationTick);
  }

  void _detachController() {
    final controller = _controller;
    controller.removeListener(_onTabChanged);
    controller.animation?.removeListener(_onAnimationTick);
  }

  void _onTabChanged() {
    final controller = _controller;
    if (controller.index != _currentIndex) {
      _currentIndex = controller.index;
      if (!controller.indexIsChanging) {
        _pageController?.jumpToPage(_currentIndex);
      }
    }
  }

  void _onAnimationTick() {
    final controller = _controller;
    if (!controller.indexIsChanging || _pageController?.hasClients != true) {
      return;
    }
    final animation = controller.animation;
    if (animation == null) return;
    final from = controller.previousIndex;
    final to = controller.index;
    final value = from + (to - from) * animation.value;
    _pageController!.position.correctPixels(
      value * _pageController!.position.viewportDimension,
    );
  }

  @override
  void didUpdateWidget(covariant _ProjectTabBarView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.children.length != widget.children.length) {
      _detachController();
      if (widget.controller != null) {
        _attachController();
      }
    }
  }

  @override
  void dispose() {
    _detachController();
    _pageController?.dispose();
    _fallbackController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.controller == null) {
      return PageView(
        physics: widget.physics,
        children: widget.children,
      );
    }
    return PageView(
      controller: _pageController,
      physics: widget.physics,
      children: widget.children,
    );
  }
}

SpringDescription kSpringDescription = _customSpringDescription();

SpringDescription _customSpringDescription() {
  final List<double> springDescription = Pref.springDescription;
  return SpringDescription(
    mass: springDescription[0],
    stiffness: springDescription[1],
    damping: springDescription[2],
  );
}

const tabBarScrollPhysics = _TabBarViewScrollPhysics();

class _TabBarViewScrollPhysics extends ClampingScrollPhysics {
  const _TabBarViewScrollPhysics({super.parent});

  @override
  _TabBarViewScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return _TabBarViewScrollPhysics(parent: buildParent(ancestor));
  }

  @override
  SpringDescription get spring => kSpringDescription;
}

mixin ReloadMixin {
  late bool reload = false;
}

class ReloadScrollPhysics extends AlwaysScrollableScrollPhysics {
  const ReloadScrollPhysics({super.parent, required this.controller});

  final ReloadMixin controller;

  @override
  ReloadScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return ReloadScrollPhysics(
      parent: buildParent(ancestor),
      controller: controller,
    );
  }

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    if (controller.reload) {
      controller.reload = false;
      return 0;
    }
    return super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
  }
}

final platformClampingPhysics = PlatformUtils.isDarwin
    ? const BouncingScrollPhysicsExt()
    : const ClampingScrollPhysics();

final platformAlwaysClampingPhysics = PlatformUtils.isDarwin
    ? const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysicsExt())
    : const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics());

class BouncingScrollPhysicsExt extends BouncingScrollPhysics
    with ClampingBoundaryMixin {
  const BouncingScrollPhysicsExt({super.parent});

  @override
  BouncingScrollPhysicsExt applyTo(ScrollPhysics? ancestor) {
    return BouncingScrollPhysicsExt(parent: buildParent(ancestor));
  }
}

/// [ClampingScrollPhysics.applyBoundaryConditions]
mixin ClampingBoundaryMixin on ScrollPhysics {
  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) {
    if (value < position.pixels &&
        position.pixels <= position.minScrollExtent) {
      // Underscroll.
      return value - position.pixels;
    }
    if (position.maxScrollExtent <= position.pixels &&
        position.pixels < value) {
      // Overscroll.
      return value - position.pixels;
    }
    if (value < position.minScrollExtent &&
        position.minScrollExtent < position.pixels) {
      // Hit top edge.
      return value - position.minScrollExtent;
    }
    if (position.pixels < position.maxScrollExtent &&
        position.maxScrollExtent < value) {
      // Hit bottom edge.
      return value - position.maxScrollExtent;
    }
    return 0.0;
  }
}
