/*
 * LTV Cam fork: check GitHub releases (bessa/ltv-cam) and install a newer APK.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import 'dart:convert';
import 'dart:io';

import 'package:flauncher/ltv_cam.dart';
import 'package:flauncher/widgets/settings/focusable_settings_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class _Release {
  final int number;
  final String tag;
  final String name;
  final String apkUrl;
  final String notes;

  _Release(this.number, this.tag, this.name, this.apkUrl, this.notes);
}

class UpdatePage extends StatefulWidget {
  static const String routeName = "ltv_update_panel";

  const UpdatePage({super.key});

  @override
  State<UpdatePage> createState() => _UpdatePageState();
}

class _UpdatePageState extends State<UpdatePage> {
  static const _channel = MethodChannel("ltvl/updater");
  static final _tagPattern = RegExp(r'^cam-v(\d+)$');

  bool _checking = true;
  bool _installing = false;
  String? _error;
  String? _status;
  _Release? _latest;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _error = null;
      _status = null;
    });
    try {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
      final request = await client.getUrl(Uri.parse("https://api.github.com/repos/$LTV_CAM_REPO/releases?per_page=20"));
      request.headers.set(HttpHeaders.acceptHeader, "application/vnd.github+json");
      request.headers.set(HttpHeaders.userAgentHeader, "LTV-Cam-updater");
      final response = await request.close().timeout(const Duration(seconds: 20));
      final body = await response.transform(utf8.decoder).join();
      client.close();
      if (response.statusCode != 200) {
        throw Exception("GitHub answered HTTP ${response.statusCode}");
      }
      _Release? best;
      for (final r in (jsonDecode(body) as List).whereType<Map<String, dynamic>>()) {
        if (r['draft'] == true) continue;
        final match = _tagPattern.firstMatch((r['tag_name'] ?? '') as String);
        if (match == null) continue;
        final apk = ((r['assets'] ?? []) as List)
            .whereType<Map<String, dynamic>>()
            .where((a) => ((a['name'] ?? '') as String).toLowerCase().endsWith('.apk'))
            .firstOrNull;
        if (apk == null) continue;
        final number = int.parse(match.group(1)!);
        if (best == null || number > best.number) {
          best = _Release(number, r['tag_name'], (r['name'] ?? r['tag_name']) as String,
              apk['browser_download_url'] as String, ((r['body'] ?? '') as String).trim());
        }
      }
      setState(() => _latest = best);
    } catch (e) {
      setState(() => _error = "Could not check for updates: $e");
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _install(_Release release) async {
    final canInstall = await _channel.invokeMethod<bool>("canInstall") ?? false;
    if (!canInstall) {
      setState(() => _status = "Allow \"LTV Cam\" to install apps on the screen that opens, then come back and press Install again.");
      await _channel.invokeMethod("openInstallPermission");
      return;
    }
    setState(() {
      _installing = true;
      _status = "Downloading ${release.tag}...";
    });
    try {
      await _channel.invokeMethod("downloadAndInstall", {"url": release.apkUrl});
      setState(() => _status = "Downloaded. Confirm the update on the screen that opens; LTV Cam restarts afterwards.");
    } on PlatformException catch (e) {
      setState(() => _status = "Update failed: ${e.message}");
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final latest = _latest;
    final newer = latest != null && latest.number > LTV_CAM_RELEASE;

    return Column(
      children: [
        Text("Updates", style: textTheme.titleLarge),
        const Divider(),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text("Installed: cam-v$LTV_CAM_RELEASE", style: textTheme.bodyMedium),
              ),
              if (_checking)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                Text(_error!, style: textTheme.bodySmall?.copyWith(color: Colors.orangeAccent))
              else if (latest == null)
                Text("No releases found on github.com/$LTV_CAM_REPO.", style: textTheme.bodySmall)
              else ...[
                Text(
                  newer ? "New version available: ${latest.name}" : "You have the latest version (${latest.tag}).",
                  style: textTheme.bodyMedium,
                ),
                if (newer && latest.notes.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      latest.notes.length > 600 ? "${latest.notes.substring(0, 600)}..." : latest.notes,
                      style: textTheme.bodySmall?.copyWith(color: Colors.white70),
                    ),
                  ),
              ],
              const SizedBox(height: 8),
              if (newer)
                FocusableSettingsTile(
                  autofocus: true,
                  leading: _installing
                      ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.system_update_alt),
                  title: Text("Install ${latest.tag}", style: textTheme.bodyMedium),
                  onPressed: _installing ? null : () => _install(latest),
                ),
              FocusableSettingsTile(
                autofocus: !newer,
                leading: const Icon(Icons.refresh),
                title: Text("Check again", style: textTheme.bodyMedium),
                onPressed: _checking || _installing ? null : _check,
              ),
              if (_status != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(_status!, style: textTheme.bodySmall?.copyWith(color: Colors.white70)),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
