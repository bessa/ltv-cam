/*
 * LTvLauncher camera fork: live RTSP background.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shows a live camera stream (RTSP) over [fallback], cropped to fill the
/// screen. The stream runs only while the launcher is in front: it stops when
/// another app opens or the TV sleeps, and starts again when Home comes back.
/// Until the first frame arrives, and while the camera is unreachable, the
/// fallback (the normal wallpaper) shows.
class LiveCameraBackground extends StatefulWidget {
  final String url;
  final Widget fallback;

  const LiveCameraBackground({super.key, required this.url, required this.fallback});

  @override
  State<LiveCameraBackground> createState() => _LiveCameraBackgroundState();
}

class _LiveCameraBackgroundState extends State<LiveCameraBackground> with WidgetsBindingObserver {
  static const MethodChannel _channel = MethodChannel('ltvl/live_background');

  int? _textureId;
  Size _videoSize = const Size(16, 9);
  bool _playing = false;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _channel.setMethodCallHandler(_onNativeCall);
    _start();
  }

  @override
  void didUpdateWidget(LiveCameraBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _stop().then((_) => _start());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _channel.setMethodCallHandler(null);
    _stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _start();
        break;
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _stop();
        break;
      case AppLifecycleState.inactive:
        // Settings panels and system overlays: keep playing.
        break;
    }
  }

  Future<dynamic> _onNativeCall(MethodCall call) async {
    if (!mounted) return;
    switch (call.method) {
      case 'videoSize':
        final args = Map<String, dynamic>.from(call.arguments as Map);
        final width = (args['width'] as int).toDouble();
        final height = (args['height'] as int).toDouble();
        final pixelRatio = (args['pixelRatio'] as num?)?.toDouble() ?? 1.0;
        setState(() => _videoSize = Size(width * pixelRatio, height));
        break;
      case 'state':
        setState(() => _playing = call.arguments == 'playing');
        break;
    }
  }

  Future<void> _start() async {
    if (_running || widget.url.trim().isEmpty) return;
    _running = true;
    try {
      final id = await _channel.invokeMethod<int>('start', widget.url);
      if (mounted && _running) {
        setState(() => _textureId = id);
      }
    } on PlatformException {
      _running = false;
    }
  }

  Future<void> _stop() async {
    if (!_running) return;
    _running = false;
    if (mounted) {
      setState(() {
        _textureId = null;
        _playing = false;
      });
    }
    try {
      await _channel.invokeMethod('stop');
    } on PlatformException {
      // Nothing to release.
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = _textureId;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.fallback,
        if (id != null)
          AnimatedOpacity(
            opacity: _playing ? 1 : 0,
            duration: const Duration(milliseconds: 600),
            child: ClipRect(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: _videoSize.width,
                  height: _videoSize.height,
                  child: Texture(textureId: id, filterQuality: FilterQuality.low),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
