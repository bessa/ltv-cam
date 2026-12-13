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

/// Edits the live camera URL. Pops the new URL, or nothing on Back.
class CameraUrlDialog extends StatefulWidget {
  final String initialValue;

  const CameraUrlDialog({super.key, required this.initialValue});

  @override
  State<CameraUrlDialog> createState() => _CameraUrlDialogState();
}

class _CameraUrlDialogState extends State<CameraUrlDialog> {
  late final FocusNode _focusNode;
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  static bool _valid(String value) {
    final uri = Uri.tryParse(value.trim());
    return uri != null && const ['rtsp', 'http', 'https'].contains(uri.scheme) && uri.host.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_focusNode.hasFocus) {
          _focusNode.unfocus();
          SystemChannels.textInput.invokeMethod('TextInput.hide');
        } else {
          Navigator.of(context).pop();
        }
      },
      child: SimpleDialog(
        insetPadding: const EdgeInsets.only(bottom: 120),
        contentPadding: const EdgeInsets.all(24),
        title: const Text("Camera URL"),
        children: [
          TextFormField(
            focusNode: _focusNode,
            autofocus: true,
            controller: _controller,
            decoration: const InputDecoration(
              labelText: "rtsp://host:8554/stream",
              helperText: "RTSP (or HTTP video) stream, played muted",
            ),
            validator: (value) => _valid(value ?? "") ? null : "Enter an rtsp:// or http(s):// URL",
            autovalidateMode: AutovalidateMode.always,
            keyboardType: TextInputType.url,
            autocorrect: false,
            onFieldSubmitted: (value) {
              if (_valid(value)) {
                Navigator.of(context).pop(value.trim());
              }
            },
          ),
        ],
      ),
    );
  }
}
