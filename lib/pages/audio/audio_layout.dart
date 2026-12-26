/*
 * This file is part of PiliPlus
 *
 * PiliPlus is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * PiliPlus is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with PiliPlus.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'package:flutter/widgets.dart';

class AudioLayout extends StatelessWidget {
  const AudioLayout({
    super.key,
    required this.cover,
    required this.info,
    required this.controls,
    this.actions,
    required this.wide,
  });
  final Widget cover, info, controls;
  final Widget? actions;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final minimum = wide ? 240.0 : 280.0;
        if (box.maxHeight >= minimum) return _content();
        return SingleChildScrollView(
          child: SizedBox(height: minimum, child: _content()),
        );
      },
    );
  }

  Widget _content() {
    final details = SingleChildScrollView(
      primary: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!wide) ...[Center(child: cover), const SizedBox(height: 12)],
          info,
        ],
      ),
    );
    if (!wide) {
      return Column(
        children: [
          Expanded(child: Center(child: details)),
          const SizedBox(height: 10),
          ?actions,
          const SizedBox(height: 25),
          controls,
        ],
      );
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1160, maxHeight: 620),
        child: LayoutBuilder(
          builder: (context, box) => Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: details),
                    if (actions != null) ...[
                      const SizedBox(height: 24),
                      actions!,
                    ],
                  ],
                ),
              ),
              SizedBox(width: box.maxWidth * .07),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: Center(heightFactor: 1, child: cover)),
                    const SizedBox(height: 20),
                    controls,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
