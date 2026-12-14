/*
 * LTV Cam fork: clock & date size and position.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import 'package:flauncher/providers/settings_service.dart';
import 'package:flauncher/widgets/settings/focusable_settings_tile.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class ClockPage extends StatelessWidget {
  static const String routeName = "clock_panel";

  const ClockPage({super.key});

  static const Map<String, String> _positions = {
    CLOCK_POSITION_STATUS_BAR: "Status bar (top right, small row)",
    CLOCK_POSITION_TOP_LEFT: "Top left",
    CLOCK_POSITION_TOP_RIGHT: "Top right",
    CLOCK_POSITION_CENTER: "Center",
    CLOCK_POSITION_BOTTOM_LEFT: "Bottom left",
    CLOCK_POSITION_BOTTOM_RIGHT: "Bottom right",
  };

  static const Map<int, String> _sizeNames = {
    18: "Small",
    24: "Medium",
    32: "Large",
    44: "Extra large",
    60: "Huge",
    80: "Giant",
  };

  @override
  Widget build(BuildContext context) {
    return Consumer<SettingsService>(
      builder: (context, service, _) {
        final textTheme = Theme.of(context).textTheme;
        return Column(
          children: [
            Text("Clock & date", style: textTheme.titleLarge),
            const Divider(),
            Expanded(
              child: ListView(
                children: [
                  _header(context, "Position"),
                  for (final entry in _positions.entries)
                    _radio(context, entry.value, service.clockPosition == entry.key,
                        () => service.setClockPosition(entry.key), autofocus: service.clockPosition == entry.key),
                  const Divider(),
                  _header(context, "Text size"),
                  for (final size in CLOCK_SIZES)
                    _radio(context, "${_sizeNames[size] ?? size} ($size)", service.clockSize == size,
                        () => service.setClockSize(size)),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      "Date and time can each be switched off in Status bar settings. Away from the status bar the date is shown smaller, under the time; the weather can sit above the clock or under the date (Status bar settings, Weather position).",
                      style: textTheme.bodySmall?.copyWith(color: Colors.white70),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _header(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Text(text, style: Theme.of(context).textTheme.bodySmall),
      );

  Widget _radio(BuildContext context, String label, bool selected, VoidCallback onPressed, {bool autofocus = false}) =>
      FocusableSettingsTile(
        autofocus: autofocus,
        leading: Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
          color: selected ? Theme.of(context).colorScheme.secondary : Colors.grey,
        ),
        title: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        onPressed: onPressed,
      );
}
