import 'package:material_ui/material_ui.dart';

/// Compatibility wrapper for [DraggableScrollableSheet].
///
/// The Flutter 3.47 implementation keeps its scroll controller and position
/// private. Keep the public constructor surface used by this project and let
/// the framework handle the drag/scroll handoff.
class DynDraggableScrollableSheet extends DraggableScrollableSheet {
  const DynDraggableScrollableSheet({
    super.key,
    super.initialChildSize,
    super.minChildSize,
    super.maxChildSize,
    super.expand,
    super.snap,
    super.snapSizes,
    super.snapAnimationDuration,
    super.controller,
    super.shouldCloseOnMinExtent,
    required super.builder,
  });
}
