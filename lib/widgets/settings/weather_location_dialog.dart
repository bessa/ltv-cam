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
  final _firstResultFocus = FocusNode();
  bool _searching = false;
  String? _message;
  List<_Place> _results = [];

  @override
  void dispose() {
    _controller.dispose();
    _fieldFocus.dispose();
    _firstResultFocus.dispose();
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
      final rows = results.whereType<Map<String, dynamic>>().toList();
      String label(Map<String, dynamic> r, {bool detailed = false}) => [
            r['name'],
            if (detailed) r['admin2'],
            if (detailed) r['admin3'],
            r['admin1'],
            r['country'],
          ].whereType<String>().where((p) => p.isNotEmpty).join(", ");
      // Same name twice (e.g. two Carignan): add the region/municipality to tell them apart.
      final counts = <String, int>{};
      for (final r in rows) {
        counts.update(label(r), (c) => c + 1, ifAbsent: () => 1);
      }
      final places = rows.map((r) {
        final short = label(r);
        return _Place(counts[short]! > 1 ? label(r, detailed: true) : short,
            (r['latitude'] as num).toDouble(), (r['longitude'] as num).toDouble());
      }).toList();
      setState(() {
        _results = places;
        if (places.isEmpty) _message = "No place found for \"$query\".";
      });
      // Move the remote's focus onto the first result.
      if (places.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _firstResultFocus.requestFocus();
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
            // D-pad down leaves the text field for the first result (the field would
            // otherwise keep the key for its caret).
            Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: (node, event) {
                if (event.logicalKey != LogicalKeyboardKey.arrowDown) return KeyEventResult.ignored;
                if (event is KeyDownEvent && _results.isNotEmpty) {
                  _firstResultFocus.requestFocus();
                } else if (event is KeyDownEvent) {
                  _fieldFocus.nextFocus();
                }
                return KeyEventResult.handled;
              },
              child: TextField(
              focusNode: _fieldFocus,
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(labelText: "City"),
              // Keep focus on submit (the default unfocuses on "search"); results take it.
              onEditingComplete: () {},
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
                    for (final (i, place) in _results.indexed)
                      FocusableSettingsTile(
                        focusNode: i == 0 ? _firstResultFocus : null,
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
