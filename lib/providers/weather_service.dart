import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpClient;
import 'dart:developer' as developer;
import 'dart:io' show Platform;
import 'package:flauncher/flauncher_channel.dart';
import 'package:flauncher/models/weather_data.dart';
import 'package:flutter/widgets.dart';
import 'package:flauncher/providers/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WeatherService extends ChangeNotifier with WidgetsBindingObserver {
  final FLauncherChannel _channel;
  final SharedPreferences? _prefs;
  DateTime? _lastBuiltInFetch;
  StreamSubscription<dynamic>? _subscription;
  Timer? _refreshTimer;
  DateTime? _lastResumeCheck;
  String? _lastJson;

  WeatherData? _weatherData;
  bool _isBreezyInstalled = false;
  bool _initialized = false;

  bool get _isTest => Platform.environment.containsKey('FLUTTER_TEST');

  WeatherService(this._channel, [this._prefs]) {
    if (!_isTest) {
      WidgetsBinding.instance.addObserver(this);
    }
    _init();
  }

  WeatherData? get weatherData => _weatherData;
  bool get isBreezyInstalled => _isBreezyInstalled;
  bool get initialized => _initialized;
  bool get hasWeather => _weatherData != null;

  Future<void> _init() async {
    try {
      await _fetchLatest();

      _subscription = _channel.addWeatherChangedListener((event) {
        if (event is String && event.isNotEmpty) {
          _processWeatherJson(event);
        }
      });
      _startPeriodicTimer();
    } catch (e, stack) {
      developer.log("Error initializing WeatherService", error: e, stackTrace: stack);
    } finally {
      _initialized = true;
      notifyListeners();
    }
  }

  void _startPeriodicTimer() {
    _refreshTimer?.cancel();
    // 15-minute fallback timer in case a broadcast was missed while paused
    _refreshTimer = Timer.periodic(const Duration(minutes: 15), (_) => _fetchLatest());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _refreshTimer?.cancel();
      _refreshTimer = null;
    } else if (state == AppLifecycleState.resumed) {
      _checkWeatherOnResume();
      _startPeriodicTimer();
    }
  }

  Future<void> _checkWeatherOnResume() async {
    final now = DateTime.now();
    if (_lastResumeCheck != null && now.difference(_lastResumeCheck!).inSeconds < 60) {
      return;
    }
    _lastResumeCheck = now;
    await _fetchLatest();
  }

  /// LTV Cam fork: a location picked in settings switches to built-in Open-Meteo weather.
  (double, double, String)? get _builtInLocation {
    final prefs = _prefs;
    if (prefs == null) return null;
    final lat = double.tryParse(prefs.getString(WEATHER_LOCATION_LAT_KEY) ?? "");
    final lon = double.tryParse(prefs.getString(WEATHER_LOCATION_LON_KEY) ?? "");
    if (lat == null || lon == null) return null;
    return (lat, lon, prefs.getString(WEATHER_LOCATION_NAME_KEY) ?? "");
  }

  bool get usesBuiltInWeather => _builtInLocation != null;

  // WMO weather code (Open-Meteo) -> OpenWeatherMap-style code used by WeatherData.
  static int _owmCode(int wmo) {
    switch (wmo) {
      case 0: return 800;
      case 1: return 801;
      case 2: return 802;
      case 3: return 804;
      case 45: case 48: return 741;
      case 51: case 53: case 55: case 56: case 57: return 300;
      case 61: case 80: return 500;
      case 63: case 81: return 501;
      case 65: case 82: return 502;
      case 66: case 67: return 511;
      case 71: case 77: case 85: return 600;
      case 73: return 601;
      case 75: case 86: return 602;
      case 95: return 211;
      case 96: case 99: return 202;
      default: return 804;
    }
  }

  Future<void> _fetchBuiltIn((double, double, String) location, {bool force = false}) async {
    final now = DateTime.now();
    if (!force && _lastBuiltInFetch != null && now.difference(_lastBuiltInFetch!).inMinutes < 10) return;
    final (lat, lon, name) = location;
    final uri = Uri.https("api.open-meteo.com", "/v1/forecast", {
      "latitude": lat.toString(),
      "longitude": lon.toString(),
      "current": "temperature_2m,relative_humidity_2m,weather_code,wind_speed_10m",
      "daily": "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max",
      "timezone": "auto",
      "forecast_days": "7",
    });
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final response = await (await client.getUrl(uri)).close().timeout(const Duration(seconds: 20));
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) throw Exception("Open-Meteo HTTP ${response.statusCode}");
      final data = jsonDecode(body) as Map<String, dynamic>;
      final current = data['current'] as Map<String, dynamic>;
      final daily = data['daily'] as Map<String, dynamic>;
      List l(String k) => (daily[k] as List?) ?? const [];
      final codes = l('weather_code'), maxT = l('temperature_2m_max'), minT = l('temperature_2m_min'), pop = l('precipitation_probability_max');
      final forecasts = [
        for (int i = 0; i < codes.length; i++)
          {
            "conditionCode": codes[i] == null ? null : _owmCode((codes[i] as num).toInt()),
            "maxTemp": i < maxT.length ? maxT[i] : null,
            "minTemp": i < minT.length ? minT[i] : null,
            "precipProbability": i < pop.length ? pop[i] : null,
          }
      ];
      _lastBuiltInFetch = now;
      _processWeatherJson(jsonEncode({
        "timestamp": now.millisecondsSinceEpoch ~/ 1000,
        "location": name,
        "currentTemp": current['temperature_2m'],
        "currentConditionCode": _owmCode((current['weather_code'] as num).toInt()),
        "currentHumidity": current['relative_humidity_2m'],
        "windSpeed": current['wind_speed_10m'],
        "todayMaxTemp": maxT.isNotEmpty ? maxT[0] : null,
        "todayMinTemp": minT.isNotEmpty ? minT[0] : null,
        "forecasts": forecasts,
      }));
    } finally {
      client.close();
    }
  }

  Future<void> _fetchLatest({bool force = false}) async {
    final location = _builtInLocation;
    if (location != null) {
      try {
        await _fetchBuiltIn(location, force: force);
      } catch (e, stack) {
        developer.log("Built-in weather fetch failed", error: e, stackTrace: stack);
      }
      return;
    }
    try {
      _isBreezyInstalled = await _channel.isBreezyWeatherInstalled();
      final latestJson = await _channel.getLatestWeatherData();
      if (latestJson != null && latestJson.isNotEmpty) {
        _processWeatherJson(latestJson);
      }
    } catch (e, stack) {
      developer.log("Failed to fetch latest weather data", error: e, stackTrace: stack);
    }
  }

  void _processWeatherJson(String jsonString) {
    if (jsonString == _lastJson && _weatherData != null) {
      return;
    }
    try {
      _weatherData = WeatherData.fromJsonString(jsonString);
      _lastJson = jsonString;
      notifyListeners();
    } catch (e, stack) {
      developer.log("Failed to parse weather JSON", error: e, stackTrace: stack);
    }
  }

  Future<bool> openBreezyWeather() async {
    if (usesBuiltInWeather) {
      await refresh(force: true);
      return true;
    }
    try {
      return await _channel.openBreezyWeather();
    } catch (e) {
      return false;
    }
  }

  Future<void> refresh({bool force = false}) async {
    // Switched back to the weather app: drop the Open-Meteo reading until it sends data.
    if (force && !usesBuiltInWeather) {
      _weatherData = null;
      _lastJson = null;
    }
    await _fetchLatest(force: force);
    notifyListeners();
  }

  @override
  void dispose() {
    if (!_isTest) {
      WidgetsBinding.instance.removeObserver(this);
    }
    _refreshTimer?.cancel();
    _subscription?.cancel();
    super.dispose();
  }
}
