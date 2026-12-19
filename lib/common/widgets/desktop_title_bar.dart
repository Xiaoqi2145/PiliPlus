import 'dart:io' show Platform;
import 'dart:math' show min;

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/utils/desktop/window_controller.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nativeapi/nativeapi.dart' show Point, Rectangle;

/// 保持 Navigator 所在的子树稳定，切换全屏时只调整可用高度。
class DesktopFrame extends StatelessWidget {
  const DesktopFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final desktop = WindowController.instance;
    return ValueListenableBuilder(
      valueListenable: desktop.hideTitleBar,
      child: child,
      builder: (context, hidden, content) => LayoutBuilder(
        builder: (context, constraints) {
          final media = MediaQuery.of(context);
          final height = hidden ? 0.0 : min(34.0, constraints.maxHeight);
          final width = constraints.maxWidth;
          final buttonWidth = min(46.0, width / 4);
          if (Platform.isWindows) {
            // Windows 11 贴靠布局使用窗口坐标，需还原应用内 UI 缩放。
            final scale = Pref.uiScale;
            final bounds = Rectangle(
              x: (width - buttonWidth * 2) * scale,
              y: 0,
              width: hidden ? 0 : buttonWidth * scale,
              height: height * scale,
            );
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted) {
                desktop.window?.setMaximizeButtonBounds(bounds);
              }
            });
          }
          return Column(
            children: [
              SizedBox(
                height: height,
                child: hidden ? null : _TitleBar(width, buttonWidth),
              ),
              Expanded(
                child: MediaQuery(
                  data: media.copyWith(
                    size: Size(
                      constraints.maxWidth,
                      constraints.maxHeight - height,
                    ),
                  ),
                  child: content!,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TitleBar extends StatelessWidget {
  const _TitleBar(this.width, this.buttonWidth);
  final double buttonWidth;
  final double width;

  @override
  Widget build(BuildContext context) {
    final desktop = WindowController.instance;
    final colors = Theme.of(context).colorScheme;
    final mac = Platform.isMacOS;
    void systemMenu(Offset position) {
      final point = position * Pref.uiScale;
      desktop.window?.showSystemMenu(Point(x: point.dx, y: point.dy));
    }

    return Material(
      color: colors.surfaceContainerLow,
      shape: Border(
        bottom: BorderSide(
          color: colors.outlineVariant.withValues(alpha: 0.5),
          width: 0,
        ),
      ),
      child: MediaQuery.withNoTextScaling(
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => desktop.window?.startDragging(),
              onDoubleTap: () => desktop.window?.performTitleBarDoubleClick(),
              onSecondaryTapUp: Platform.isWindows
                  ? (details) => systemMenu(details.globalPosition)
                  : null,
              onSecondaryTapDown: Platform.isLinux
                  ? (details) => systemMenu(details.globalPosition)
                  : null,
              child: Padding(
                padding: EdgeInsets.only(left: mac ? 86 / Pref.uiScale : 12),
                child: Row(
                  children: [
                    if (width >= 220)
                      Image.asset(Assets.logo, width: 18, height: 18),
                    if (width >= 290) ...[
                      const SizedBox(width: 8),
                      Text(
                        Constants.appName,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (!mac)
              Align(
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _CaptionButton(
                      width: buttonWidth,
                      label: '最小化',
                      icon: Icons.horizontal_rule,
                      onTap: () => desktop.window?.minimize(),
                    ),
                    ValueListenableBuilder(
                      valueListenable: desktop.maximized,
                      builder: (context, maximized, _) => _CaptionButton(
                        width: buttonWidth,
                        label: maximized ? '还原' : '最大化',
                        icon: maximized ? Icons.filter_none : Icons.crop_square,
                        onTap: () {
                          final window = desktop.window;
                          if (window == null) return;
                          window.isMaximized
                              ? window.unmaximize()
                              : window.maximize();
                        },
                      ),
                    ),
                    _CaptionButton(
                      width: buttonWidth,
                      label: '关闭',
                      icon: Icons.close,
                      onTap: () => desktop.window?.close(),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CaptionButton extends StatelessWidget {
  const _CaptionButton({
    required this.width,
    required this.label,
    required this.icon,
    required this.onTap,
  });
  final double width;
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final close = icon == Icons.close;
    return SizedBox(
      width: width,
      height: double.infinity,
      child: TextButton(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(LinearBorder.none),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          minimumSize: const WidgetStatePropertyAll(Size.zero),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => close && states.contains(WidgetState.hovered)
                ? Colors.white
                : Theme.of(context).colorScheme.onSurface,
          ),
          overlayColor: close
              ? WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.hovered)
                      ? const Color(0xffc42b1c)
                      : null,
                )
              : null,
        ),
        onPressed: onTap,
        child: Icon(
          icon,
          size: icon == Icons.filter_none ? 13 : 16,
          semanticLabel: label,
        ),
      ),
    );
  }
}
