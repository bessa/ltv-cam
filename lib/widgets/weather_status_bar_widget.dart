import 'package:flauncher/models/weather_data.dart';
import 'package:flauncher/providers/settings_service.dart';
import 'package:flauncher/providers/weather_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Text shown for the weather: temperature, then (optionally) today's high/low
/// and the rain/snow/storm warning.
String weatherDisplayText(WeatherData weather,
    {required bool useFahrenheit, required bool showWarnings, bool showHighLow = false}) {
  String deg(int c) => useFahrenheit ? "${(c * 9 / 5 + 32).round()}°" : "$c°";
  final parts = <String>[weather.formatTemperature(useFahrenheit: useFahrenheit)];
  if (showHighLow && weather.todayMaxTemp != null && weather.todayMinTemp != null) {
    parts.add("↑${deg(weather.todayMaxTemp!)} ↓${deg(weather.todayMinTemp!)}");
  }
  if (showWarnings && weather.hasWarning && weather.warningText != null) {
    parts.add(weather.warningText!);
  }
  return parts.join(" • ");
}

const _shadows = [Shadow(color: Colors.black54, offset: Offset(0, 2), blurRadius: 4)];

/// Camera fork: weather line drawn with the big clock (not focusable).
class WeatherInline extends StatelessWidget {
  final double fontSize;
  final bool pill;

  const WeatherInline({super.key, required this.fontSize, required this.pill});

  @override
  Widget build(BuildContext context) {
    return Selector<SettingsService, (bool, bool, bool, bool)>(
      selector: (_, s) => (s.showWeatherInStatusBar, s.showWeatherWarnings, s.useFahrenheit, s.weatherShowHighLow),
      builder: (context, values, _) {
        final (show, warnings, fahrenheit, highLow) = values;
        if (!show) return const SizedBox.shrink();
        return Consumer<WeatherService>(builder: (context, service, _) {
          final weather = service.weatherData;
          if (weather == null) return const SizedBox.shrink();
          final shadows = [Shadow(color: Colors.black87, offset: const Offset(0, 2), blurRadius: 4 + fontSize / 8)];
          final row = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(weather.getConditionIcon(), size: fontSize * 1.1, color: Colors.white, shadows: shadows),
              SizedBox(width: fontSize * 0.4),
              Text(
                weatherDisplayText(weather, useFahrenheit: fahrenheit, showWarnings: warnings, showHighLow: highLow),
                style: TextStyle(fontSize: fontSize, color: Colors.white, shadows: shadows),
              ),
            ],
          );
          if (!pill) return row;
          return Container(
            padding: EdgeInsets.symmetric(horizontal: fontSize * 0.7, vertical: fontSize * 0.2),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.3),
              borderRadius: BorderRadius.circular(fontSize),
              border: Border.all(color: Colors.white.withOpacity(0.12), width: 1),
            ),
            child: row,
          );
        });
      },
    );
  }
}

class WeatherStatusBarWidget extends StatefulWidget {
  final FocusNode? focusNode;

  const WeatherStatusBarWidget({Key? key, this.focusNode}) : super(key: key);

  @override
  State<WeatherStatusBarWidget> createState() => _WeatherStatusBarWidgetState();
}

class _WeatherStatusBarWidgetState extends State<WeatherStatusBarWidget> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Selector<SettingsService, (bool, bool, bool, bool, String)>(
      selector: (_, settings) => (
        settings.showWeatherInStatusBar,
        settings.showWeatherWarnings,
        settings.useFahrenheit,
        settings.weatherShowHighLow,
        settings.weatherStyle,
      ),
      builder: (context, settingsTuple, _) {
        final (showWeather, showWarnings, useFahrenheit, showHighLow, style) = settingsTuple;
        if (!showWeather) return const SizedBox.shrink();
        final pill = style != WEATHER_STYLE_PLAIN;

        return Consumer<WeatherService>(
          builder: (context, weatherService, _) {
            final weather = weatherService.weatherData;
            if (weather == null) return const SizedBox.shrink();

            final icon = weather.getConditionIcon();
            final displayText = weatherDisplayText(weather,
                useFahrenheit: useFahrenheit, showWarnings: showWarnings, showHighLow: showHighLow);

            final theme = Theme.of(context);

            return Actions(
              actions: <Type, Action<Intent>>{
                ActivateIntent: CallbackAction<ActivateIntent>(
                  onInvoke: (_) => weatherService.openBreezyWeather(),
                ),
                ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
                  onInvoke: (_) => weatherService.openBreezyWeather(),
                ),
              },
              child: Focus(
                focusNode: widget.focusNode,
                onFocusChange: (hasFocus) => setState(() => _focused = hasFocus),
                child: InkWell(
                  onTap: () => weatherService.openBreezyWeather(),
                  borderRadius: BorderRadius.circular(14),
                  focusColor: Colors.transparent,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    decoration: BoxDecoration(
                      color: pill || _focused ? Colors.black.withOpacity(0.3) : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _focused
                            ? theme.colorScheme.primary
                            : (pill ? Colors.white.withOpacity(0.12) : Colors.transparent),
                        width: 1,
                      ),
                      boxShadow: _focused
                          ? const [BoxShadow(color: Colors.black54, blurRadius: 8, spreadRadius: 1)]
                          : null,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 20, color: Colors.white, shadows: _shadows),
                        const SizedBox(width: 8),
                        Text(
                          displayText,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w400,
                            color: Colors.white,
                            shadows: _shadows,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
