import 'package:flauncher/providers/settings_service.dart';
import 'package:flauncher/widgets/idle_dimmer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('fades after idle time, any key wakes and is swallowed', (tester) async {
    SharedPreferences.setMockInitialValues({"idle_dim_minutes": 5, "idle_dim_opacity": 10});
    final settings = SettingsService(await SharedPreferences.getInstance());
    int keysSeen = 0;
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: settings,
      child: MaterialApp(
        home: IdleDimmer(
          child: Focus(
            autofocus: true,
            onKeyEvent: (_, e) { if (e is KeyDownEvent) keysSeen++; return KeyEventResult.handled; },
            child: const SizedBox(width: 100, height: 100),
          ),
        ),
      ),
    ));
    double opacity() => tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity;

    expect(opacity(), 1.0);
    await tester.pump(const Duration(minutes: 4, seconds: 59));
    expect(opacity(), 1.0);
    // A key before the timeout restarts the countdown and passes through.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(keysSeen, 1);
    await tester.pump(const Duration(minutes: 4));
    expect(opacity(), 1.0);
    await tester.pump(const Duration(minutes: 1, seconds: 1));
    await tester.pumpAndSettle();
    expect(opacity(), closeTo(0.10, 1e-9));

    // Waking key: apps back, key not passed on.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(opacity(), 1.0);
    expect(keysSeen, 1);
    // Next key is normal again.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(keysSeen, 2);

    // Settings change applies: opacity 30%, 1 minute.
    await settings.setIdleDimOpacity(30);
    await settings.setIdleDimMinutes(1);
    await tester.pump();
    await tester.pump(const Duration(minutes: 1, seconds: 1));
    await tester.pumpAndSettle();
    expect(opacity(), closeTo(0.30, 1e-9));

    // Never: wakes and stays.
    await settings.setIdleDimMinutes(0);
    await tester.pumpAndSettle();
    expect(opacity(), 1.0);
    await tester.pump(const Duration(hours: 2));
    expect(opacity(), 1.0);
  });
}
