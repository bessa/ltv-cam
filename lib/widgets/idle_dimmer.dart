/*
 * LTvLauncher camera fork: fades the apps after some idle time on the home
 * screen, so the camera background is left almost alone. Any key brings them
 * back; that first key only wakes the screen and is not passed on.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import 'dart:async';

import 'package:flauncher/providers/settings_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

class IdleDimmer extends StatefulWidget {
  final Widget child;

  const IdleDimmer({super.key, required this.child});

  @override
  State<IdleDimmer> createState() => _IdleDimmerState();
}

class _IdleDimmerState extends State<IdleDimmer> with WidgetsBindingObserver {
  Timer? _timer;
  bool _dimmed = false;
  int _minutes = 0;
  // Keys whose down event woke the screen: their up and repeat events are swallowed too.
  final Set<PhysicalKeyboardKey> _swallowed = {};
  // The focus system gets keys through KeyEventManager.keyMessageHandler, and a
  // HardwareKeyboard handler cannot stop that, so the handler is wrapped instead.
  KeyMessageHandler? _previousHandler;
  KeyMessageHandler? _ownHandler;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final keys = ServicesBinding.instance.keyEventManager;
    _previousHandler = keys.keyMessageHandler;
    _ownHandler = (KeyMessage message) {
      var swallow = false;
      for (final event in message.events) {
        if (_onKey(event)) swallow = true;
      }
      if (swallow) return true;
      return _previousHandler?.call(message) ?? false;
    };
    keys.keyMessageHandler = _ownHandler;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final minutes = context.watch<SettingsService>().idleDimMinutes;
    if (minutes != _minutes) {
      _minutes = minutes;
      _wake();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    final keys = ServicesBinding.instance.keyEventManager;
    if (keys.keyMessageHandler == _ownHandler) keys.keyMessageHandler = _previousHandler;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _wake();
    } else {
      // Not on screen: no countdown, and show the apps when coming back.
      _timer?.cancel();
      if (_dimmed) setState(() => _dimmed = false);
    }
  }

  bool _onKey(KeyEvent event) {
    if (_swallowed.contains(event.physicalKey)) {
      if (event is KeyUpEvent) _swallowed.remove(event.physicalKey);
      return true;
    }
    final wasDimmed = _dimmed;
    _wake();
    if (wasDimmed && event is KeyDownEvent) {
      _swallowed.add(event.physicalKey);
      return true;
    }
    return false;
  }

  void _wake() {
    _timer?.cancel();
    if (_dimmed && mounted) setState(() => _dimmed = false);
    if (_minutes > 0) {
      _timer = Timer(Duration(minutes: _minutes), () {
        if (mounted) setState(() => _dimmed = true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final opacity = context.select<SettingsService, int>((s) => s.idleDimOpacity);
    return AnimatedOpacity(
      opacity: _dimmed ? opacity / 100 : 1,
      duration: Duration(milliseconds: _dimmed ? 1500 : 250),
      child: widget.child,
    );
  }
}
