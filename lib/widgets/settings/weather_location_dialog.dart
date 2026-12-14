/*
 * LTV Cam fork: pick the built-in weather location (Open-Meteo geocoding, no API key).
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import 'dart:convert';
import 'dart:io';

import 'package:flauncher/providers/settings_service.dart';
import 'package:flauncher/providers/weather_service.dart';
import 'package:flauncher/widgets/settings/focusable_settings_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

class WeatherLocationDialog extends StatefulWidget {
  const WeatherLocationDialog({super.key});

  @override
  State<WeatherLocationDialog> createState() => _WeatherLocationDialogState();
}

class _Place {
  final String label;
  final double lat;
  final double lon;

  _Place(this.label, this.lat, this.lon);
}

class _WeatherLocationDialogState extends State<WeatherLocationDialog> {
  final _controller = TextEditingController();
  final _fieldFocus = FocusNode();
  bool _searching = false;
  String? _message;
  List<_Place> _results = [];

  @override
  void dispose() {
    _controller.dispose();
    _fieldFocus.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _controller.text.trim();
    if (query.length < 2) return;
    setState(() {
      _searching = true;
      _message = null;
      _results = [];
    });
    try {
      final uri = Uri.https("geocoding-api.open-meteo.com", "/v1/search", {"name": query, "count": "8", "format": "json"});
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
      final response = await (await client.getUrl(uri)).close().timeout(const Duration(seconds: 15));
      final body = await response.transform(utf8.decoder).join();
      client.close();
      final results = ((jsonDecode(body) as Map<String, dynamic>)['results'] as List?) ?? [];
      final places = results.whereType<Map<String, dynamic>>().map((r) {
        final parts = [r['name'], r['admin1'], r['country']].whereType<String>().where((p) => p.isNotEmpty).toList();
        return _Place(parts.join(", "), (r['latitude'] as num).toDouble(), (r['longitude'] as num).toDouble());
      }).toList();
      setState(() {
        _results = places;
        if (places.isEmpty) _message = "No place found for \"$query\".";
      });
      // Move the remote's focus onto the first result.
      if (places.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _fieldFocus.hasFocus) _fieldFocus.nextFocus();
        });
      }
    } catch (e) {
      setState(() => _message = "Search failed: $e");
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _pick(_Place? place) async {
    final settings = context.read<SettingsService>();
    final weather = context.read<WeatherService>();
    if (place == null) {
      await settings.clearWeatherLocation();
    } else {
      await settings.setWeatherLocation(place.label, place.lat, place.lon);
    }
    weather.refresh(force: true);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return AlertDialog(
      title: const Text("Weather location"),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Type a city and press OK/Enter. Weather comes from open-meteo.com, no other app needed.",
                style: textTheme.bodySmall?.copyWith(color: Colors.white70)),
            const SizedBox(height: 8),
            // D-pad down/up leave the text field (it would otherwise keep them for the caret).
            Shortcuts(
              shortcuts: const {
                SingleActivator(LogicalKeyboardKey.arrowDown): DirectionalFocusIntent(TraversalDirection.down),
                SingleActivator(LogicalKeyboardKey.arrowUp): DirectionalFocusIntent(TraversalDirection.up),
              },
              child: TextField(
              focusNode: _fieldFocus,
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(labelText: "City"),
              onSubmitted: (_) => _search(),
            ),
            ),
            const SizedBox(height: 8),
            if (_searching) const LinearProgressIndicator(),
            if (_message != null) Text(_message!, style: textTheme.bodySmall),
            if (_results.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final place in _results)
                      FocusableSettingsTile(
                        leading: const Icon(Icons.place_outlined),
                        title: Text(place.label, style: textTheme.bodyMedium),
                        onPressed: () => _pick(place),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _searching ? null : _search, child: const Text("Search")),
        TextButton(onPressed: () => _pick(null), child: const Text("Use weather app instead")),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text("Cancel")),
      ],
    );
  }
}
