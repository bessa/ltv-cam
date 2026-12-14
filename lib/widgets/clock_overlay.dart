/*
 * LTV Cam fork: big clock & date drawn over the home screen (not in the status bar).
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import 'package:flauncher/providers/settings_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'date_time_widget.dart';
import 'weather_status_bar_widget.dart';

class ClockOverlay extends StatelessWidget {
  const ClockOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return Selector<SettingsService, (String, int, bool, bool, String, String, String, String)>(
      selector: (_, s) => (s.clockPosition, s.clockSize, s.showTimeInStatusBar, s.showDateInStatusBar, s.timeFormat,
          s.dateFormat, s.weatherWithClock ? s.weatherPosition : "", s.weatherStyle),
      builder: (context, values, _) {
        final (position, size, showTime, showDate, timeFormat, dateFormat, weatherPosition, weatherStyle) = values;
        if (position == CLOCK_POSITION_STATUS_BAR || (!showTime && !showDate && weatherPosition.isEmpty)) {
          return const SizedBox.shrink();
        }

        final Alignment alignment;
        final CrossAxisAlignment cross;
        switch (position) {
          case CLOCK_POSITION_TOP_LEFT:
            alignment = Alignment.topLeft;
            cross = CrossAxisAlignment.start;
          case CLOCK_POSITION_TOP_RIGHT:
            alignment = Alignment.topRight;
            cross = CrossAxisAlignment.end;
          case CLOCK_POSITION_BOTTOM_LEFT:
            alignment = Alignment.bottomLeft;
            cross = CrossAxisAlignment.start;
          case CLOCK_POSITION_BOTTOM_RIGHT:
            alignment = Alignment.bottomRight;
            cross = CrossAxisAlignment.end;
          default:
            alignment = Alignment.center;
            cross = CrossAxisAlignment.center;
        }

        final shadows = [
          Shadow(color: Colors.black87, offset: const Offset(0, 2), blurRadius: 4 + size / 8),
        ];
        final timeStyle = TextStyle(fontSize: size.toDouble(), fontWeight: FontWeight.bold, color: Colors.white, height: 1.1, shadows: shadows);
        final smallSize = (size * 0.4).clamp(16, 40).toDouble();
        final dateStyle = TextStyle(fontSize: smallSize, fontWeight: FontWeight.w400, color: Colors.white, shadows: shadows);
        final weather = Padding(
          padding: EdgeInsets.symmetric(vertical: smallSize * 0.3),
          child: WeatherInline(fontSize: smallSize, pill: weatherStyle != WEATHER_STYLE_PLAIN),
        );

        // Drawn outside the Scaffold: Material gives it the app text theme
        // (without it Flutter falls back to its yellow-underlined debug style).
        return IgnorePointer(
          child: Material(
          type: MaterialType.transparency,
          child: ExcludeFocus(
            child: Padding(
              // Below the status bar row on top, clear of the screen edge below.
              padding: const EdgeInsets.fromLTRB(40, 52, 40, 32),
              child: Align(
                alignment: alignment,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: cross,
                  children: [
                    if (weatherPosition == WEATHER_POSITION_ABOVE_CLOCK) weather,
                    if (showTime) DateTimeWidget(timeFormat, key: const Key("overlay_clock"), textStyle: timeStyle),
                    if (showDate) DateTimeWidget(dateFormat, key: const Key("overlay_date"), textStyle: dateStyle),
                    if (weatherPosition == WEATHER_POSITION_BELOW_CLOCK) weather,
                  ],
                ),
              ),
            ),
          ),
          ),
        );
      },
    );
  }
}
