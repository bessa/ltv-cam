/*
 * LTvLauncher camera fork: home screen layout (apps at top/bottom or in a side column).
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

class HomeLayoutPage extends StatelessWidget {
  static const String routeName = "home_layout_panel";

  const HomeLayoutPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<SettingsService>(
      builder: (context, service, _) {
        final column = service.homeLayout == HOME_LAYOUT_LEFT || service.homeLayout == HOME_LAYOUT_RIGHT;
        return Column(
          children: [
            Text("Home screen, layout & idle fade", style: Theme.of(context).textTheme.titleLarge),
            const Divider(),
            Expanded(
              child: ListView(
                children: [
                  _radioTile(context, service.takeOverGoogleHome,
                      "Replace the Google TV home screen",
                      () => service.setTakeOverGoogleHome(!service.takeOverGoogleHome),
                      checkbox: true),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Text("Needs the LTV Cam accessibility service. Whenever Google TV shows its own home (after waking, or Home sent from a phone or computer), LTV Cam comes back on top.",
                        style: Theme.of(context).textTheme.bodySmall),
                  ),
                  const Divider(),
                  _layoutTile(context, service, "Apps at the top", Icons.vertical_align_top, HOME_LAYOUT_TOP),
                  _layoutTile(context, service, "Apps at the bottom", Icons.vertical_align_bottom, HOME_LAYOUT_BOTTOM),
                  _layoutTile(context, service, "Column on the left", Icons.view_sidebar_outlined, HOME_LAYOUT_LEFT),
                  _layoutTile(context, service, "Column on the right", Icons.view_sidebar_outlined, HOME_LAYOUT_RIGHT),
                  if (column) ...[
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: Text("Column width (sets the icon size)", style: Theme.of(context).textTheme.bodySmall),
                    ),
                    for (final percent in HOME_COLUMN_WIDTHS)
                      _widthTile(context, service, percent),
                  ] else ...[
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: Text("App icon size", style: Theme.of(context).textTheme.bodySmall),
                    ),
                    for (final scale in APP_ICON_SCALES)
                      _scaleTile(context, service, scale),
                  ],
                  const Divider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Text("Fade the apps when idle (any key brings them back)", style: Theme.of(context).textTheme.bodySmall),
                  ),
                  for (final minutes in IDLE_DIM_MINUTES)
                    _radioTile(context, service.idleDimMinutes == minutes,
                        minutes == 0 ? "Never" : "After $minutes min",
                        () => service.setIdleDimMinutes(minutes)),
                  if (service.idleDimMinutes > 0) ...[
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: Text("Faded apps visibility", style: Theme.of(context).textTheme.bodySmall),
                    ),
                    for (final opacity in IDLE_DIM_OPACITIES)
                      _radioTile(context, service.idleDimOpacity == opacity,
                          opacity == 0 ? "Hidden (0%)" : "$opacity%",
                          () => service.setIdleDimOpacity(opacity)),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _layoutTile(BuildContext context, SettingsService service, String label, IconData icon, String value) {
    final selected = service.homeLayout == value;
    return FocusableSettingsTile(
      autofocus: selected,
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        color: selected ? Theme.of(context).colorScheme.secondary : Colors.grey,
      ),
      title: Text(label, style: Theme.of(context).textTheme.bodyMedium),
      trailing: Icon(icon, color: Colors.grey),
      onPressed: () => service.setHomeLayout(value),
    );
  }

  Widget _scaleTile(BuildContext context, SettingsService service, int scale) {
    final selected = service.appIconScale == scale;
    final label = switch (scale) {
      70 => "Smallest",
      85 => "Small",
      100 => "Normal",
      115 => "Large",
      130 => "Larger",
      _ => "Largest",
    };
    return FocusableSettingsTile(
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        color: selected ? Theme.of(context).colorScheme.secondary : Colors.grey,
      ),
      title: Text("$label ($scale%)", style: Theme.of(context).textTheme.bodyMedium),
      onPressed: () => service.setAppIconScale(scale),
    );
  }

  Widget _radioTile(BuildContext context, bool selected, String label, VoidCallback onPressed, {bool checkbox = false}) {
    return FocusableSettingsTile(
      leading: Icon(
        checkbox
            ? (selected ? Icons.check_box : Icons.check_box_outline_blank)
            : (selected ? Icons.radio_button_checked : Icons.radio_button_unchecked),
        color: selected ? Theme.of(context).colorScheme.secondary : Colors.grey,
      ),
      title: Text(label, style: Theme.of(context).textTheme.bodyMedium),
      onPressed: onPressed,
    );
  }

  Widget _widthTile(BuildContext context, SettingsService service, int percent) {
    final selected = service.homeColumnWidth == percent;
    return FocusableSettingsTile(
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        color: selected ? Theme.of(context).colorScheme.secondary : Colors.grey,
      ),
      title: Text("$percent% of the screen", style: Theme.of(context).textTheme.bodyMedium),
      onPressed: () => service.setHomeColumnWidth(percent),
    );
  }
}
