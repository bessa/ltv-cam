/*
 * LTV Cam fork: a "Settings" card at the end of the app list, so settings are
 * always reachable with the remote (also when the status bar is hidden).
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import 'package:flauncher/widgets/settings/settings_panel.dart';
import 'package:flutter/material.dart';

class SettingsTileCard extends StatefulWidget {
  /// Card height; the width follows the 16:9 app card shape.
  final double? height;

  const SettingsTileCard({super.key, this.height});

  @override
  State<SettingsTileCard> createState() => _SettingsTileCardState();
}

class _SettingsTileCardState extends State<SettingsTileCard> {
  bool _focused = false;

  void _open() => SettingsPanel.show(context);

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    Widget card = AnimatedScale(
      scale: _focused ? 1.08 : 1.0,
      duration: const Duration(milliseconds: 150),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(_focused ? 0.55 : 0.35),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _focused ? primary : Colors.white.withOpacity(0.15), width: 2),
          boxShadow: _focused ? const [BoxShadow(color: Colors.black54, blurRadius: 12, spreadRadius: 2)] : null,
        ),
        child: LayoutBuilder(builder: (context, c) {
          final size = (c.maxHeight.isFinite ? c.maxHeight : 80) * 0.3;
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.settings, size: size, color: Colors.white),
                SizedBox(height: size * 0.15),
                Text("Settings", style: TextStyle(fontSize: size * 0.5, color: Colors.white)),
              ],
            ),
          );
        }),
      ),
    );
    card = AspectRatio(aspectRatio: 16 / 9, child: card);
    if (widget.height != null) card = SizedBox(height: widget.height, child: card);

    return Actions(
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _open()),
        ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(onInvoke: (_) => _open()),
      },
      child: Focus(
        onFocusChange: (f) {
          setState(() => _focused = f);
          if (f) Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 100));
        },
        child: GestureDetector(onTap: _open, child: card),
      ),
    );
  }
}
