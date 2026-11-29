import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:permission_handler/permission_handler.dart' hide ServiceStatus;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

typedef TripData = Map<String, dynamic>;
typedef ChartBar = Map<String, dynamic>;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const JourneyTrackerApp());
}

Future<void> openGoogleMapsNav(double lat, double lng) async {
  final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving');
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
}

IconData getParkingIcon(String? type) {
  switch (type) {
    case 'bike':
      return Icons.two_wheeler_rounded;
    case 'car':
      return Icons.directions_car_rounded;
    case 'cycle':
      return Icons.pedal_bike_rounded;
    default:
      return Icons.local_parking_rounded;
  }
}

const Map<String, Map<String, String>> kTranslations = {
  'en': {
    'name': 'English',
    'title': 'Journey Tracker',
    'dist': 'Total Distance',
    'dur': 'Duration',
    'start_time': 'Start Time',
    'start_btn': 'Start Your Journey',
    'finish_btn': 'Finish Your Journey',
    'daily': 'Daily',
    'weekly': 'Weekly',
    'monthly': 'Monthly',
    'yearly': 'Yearly',
    'total_km': 'Total KM',
    'total_time': 'Total Time',
    'trips': 'Trips',
    'history': 'Trip History',
    'clear_all': 'Clear All Data',
    'no_trips': 'No trips recorded for this period.',
    'delete': 'Delete',
    'ready': 'Keep GPS enabled and tap Start.',
    'tracking': 'Tracking active in background...',
    'saved': 'Trip saved successfully!',
    'clear_confirm': 'Delete ALL saved trip history to free up space?',
    'cancel': 'Cancel',
    'confirm': 'Clear',
    'view_map': 'Tap to view route & preview',
    'route_map': 'Journey Route Map',
    'live_map': 'Live Travel Preview',
    'no_route': 'No GPS route points saved yet.',
    'mark_park': 'Mark Parking',
    'go_park': 'Go to Park',
    'park_hist': 'Parking History',
  },
  'bn': {
    'name': 'বাংলা',
    'title': 'জার্নি ট্র্যাকার',
    'dist': 'মোট দূরত্ব',
    'dur': 'মোট সময়',
    'start_time': 'শুরুর সময়',
    'start_btn': 'যাত্রা শুরু করুন',
    'finish_btn': 'যাত্রা শেষ করুন',
    'daily': 'দৈনিক',
    'weekly': 'সাপ্তাহিক',
    'monthly': 'মাসিক',
    'yearly': 'বার্ষিক',
    'total_km': 'মোট কিমি',
    'total_time': 'মোট সময়',
    'trips': 'ট্রিপ',
    'history': 'ট্রিপ হিস্ট্রি',
    'clear_all': 'সব ডেটা মুছুন',
    'no_trips': 'এই সময়ের কোনো ডেটা নেই।',
    'delete': 'ডিলিট',
    'ready': 'GPS চালু রেখে শুরু করুন।',
    'tracking': 'ব্যাকগ্রাউন্ডে ট্র্যাকিং চলছে...',
    'saved': 'ট্রিপ সেভ হয়েছে!',
    'clear_confirm': 'সব সেভ করা ডেটা কি মুছে ফেলতে চান?',
    'cancel': 'বাতিল',
    'confirm': 'মুছুন',
    'view_map': 'ম্যাপ ও প্রিভিউ দেখতে ট্যাপ করুন',
    'route_map': 'জার্নি রুট ম্যাপ',
    'live_map': 'লাইভ ট্রাভেল প্রিভিউ',
    'no_route': 'এখনো কোনো ম্যাপ পয়েন্ট সেভ হয়নি।',
    'mark_park': 'পার্কিং মার্ক',
    'go_park': 'পার্কিং-এ যান',
    'park_hist': 'পার্কিং হিস্ট্রি',
  },
  'hi': {
    'name': 'हिन्दी',
    'title': 'जर्नी ट्रैकर',
    'dist': 'कुल दूरी',
    'dur': 'अवधि',
    'start_time': 'शुरू समय',
    'start_btn': 'यात्रा शुरू करें',
    'finish_btn': 'यात्रा समाप्त करें',
    'daily': 'दैनिक',
    'weekly': 'साप्ताहिक',
    'monthly': 'मासिक',
    'yearly': 'वार्षिक',
    'total_km': 'कुल किमी',
    'total_time': 'कुल समय',
    'trips': 'ट्रिप्स',
    'history': 'ट्रिप हिस्ट्री',
    'clear_all': 'सभी डेटा हटाएं',
    'no_trips': 'इस अवधि के लिए कोई ट्रिप नहीं।',
    'delete': 'हटाएं',
    'ready': 'GPS चालू रखें और शुरू करें।',
    'tracking': 'बैकग्राउंड में ट्रैकिंग चालू है...',
    'saved': 'ट्रिप सेव हो गई!',
    'clear_confirm': 'क्या आप सभी ट्रिप डेटा हटाना चाहते हैं?',
    'cancel': 'रद्द करें',
    'confirm': 'हटाएं',
    'view_map': 'मैप और प्रीव्यू देखने के लिए टैप करें',
    'route_map': 'यात्रा रूट मैप',
    'live_map': 'लाइव ट्रैवल प्रीव्यू',
    'no_route': 'अभी कोई रूट पॉइंट नहीं है।',
    'mark_park': 'पार्किंग मार्क',
    'go_park': 'पार्किंग जाएं',
    'park_hist': 'पार्किंग हिस्ट्री',
  },
};

const List<Color> kAccentColors = [
  Color(0xFF0284C7),
  Color(0xFF16A34A),
  Color(0xFFDC2626),
  Color(0xFF7C3AED),
  Color(0xFFD97706),
];

class JourneyTrackerApp extends StatefulWidget {
  const JourneyTrackerApp({super.key});

  @override
  State<JourneyTrackerApp> createState() => _JourneyTrackerAppState();
}

class _JourneyTrackerAppState extends State<JourneyTrackerApp> {
  ThemeMode _themeMode = ThemeMode.system;
  int _colorIndex = 0;
  String _lang = 'en';

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTheme = prefs.getString('theme_mode') ?? 'system';
    setState(() {
      _themeMode = savedTheme == 'light'
          ? ThemeMode.light
          : savedTheme == 'dark'
              ? ThemeMode.dark
              : ThemeMode.system;
      _colorIndex = prefs.getInt('accent_idx') ?? 0;
      _lang = prefs.getString('app_lang') ?? 'en';
    });
  }

  Future<void> _toggleTheme(Brightness currentBrightness) async {
    final prefs = await SharedPreferences.getInstance();
    final nextIsDark = currentBrightness == Brightness.light;
    setState(() => _themeMode = nextIsDark ? ThemeMode.dark : ThemeMode.light);
    await prefs.setString('theme_mode', nextIsDark ? 'dark' : 'light');
  }

  Future<void> _setColor(int idx) async {
    final prefs = await SharedPreferences.getInstance();
    setState(() => _colorIndex = idx);
    await prefs.setInt('accent_idx', idx);
  }

  Future<void> _setLang(String code) async {
    final prefs = await SharedPreferences.getInstance();
    setState(() => _lang = code);
    await prefs.setString('app_lang', code);
  }

  @override
  Widget build(BuildContext context) {
    final accent = kAccentColors[_colorIndex];
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Journey Tracker',
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(seedColor: accent, brightness: Brightness.light),
        scaffoldBackgroundColor: const Color(0xFFF1F5F9),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(seedColor: accent, brightness: Brightness.dark),
        scaffoldBackgroundColor: const Color(0xFF0F172A),
      ),
      home: HomePage(
        accentColor: accent,
        colorIndex: _colorIndex,
        lang: _lang,
        onToggleTheme: _toggleTheme,
        onSelectColor: _setColor,
        onSelectLang: _setLang,
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  final Color accentColor;
  final int colorIndex;
  final String lang;
  final Function(Brightness) onToggleTheme;
  final Function(int) onSelectColor;
  final Function(String) onSelectLang;

  const HomePage({
    super.key,
    required this.accentColor,
    required this.colorIndex,
    required this.lang,
    required this.onToggleTheme,
    required this.onSelectColor,
    required this.onSelectLang,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  static const String _dbKey = 'trips_db_v3';
  static const String _activeKey = 'active_session_v2';
  static const String _parkingKey = 'parking_db_v1';

  List<TripData> _trips = [];
  List<TripData> _parkingSpots = [];
  String _filter = 'daily';

  bool _isTracking = false;
  bool _isMarkingParking = false;
  DateTime? _startTime;
  double _totalKm = 0.0;
  double? _lastLat;
  double? _lastLng;
  DateTime? _lastMoveTime;
  bool _stopRecordedAtLast = false;
  List _routePoints = [];
  List _stops = [];
  List _tripParkings = [];
  int _elapsedSec = 0;
  String _statusMsg = '';
  bool _gpsDialogOpen = false;

  final ValueNotifier<TripData> _liveNotifier = ValueNotifier<TripData>({});

  StreamSubscription<Position>? _posSub;
  StreamSubscription<ServiceStatus>? _gpsSub;
  Timer? _timer;

  String t(String key) => kTranslations[widget.lang]?[key] ?? kTranslations['en']![key]!;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadTrips();
    _loadParkingSpots();
    _listenToGpsStatus();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _checkAndResumeActiveSession();
      await _checkGpsEnabledPrompt();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _posSub?.cancel();
    _gpsSub?.cancel();
    _timer?.cancel();
    _liveNotifier.dispose();
    super.dispose();
  }

  void _broadcastLive() {
    _liveNotifier.value = {
      'isTracking': _isTracking,
      'distanceKm': double.parse(_totalKm.toStringAsFixed(2)),
      'durationSec': _elapsedSec,
      'route': List.from(_routePoints),
      'stops': List.from(_stops),
      'parkings': List.from(_tripParkings),
    };
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkGpsEnabledPrompt();
    }
  }

  void _listenToGpsStatus() {
    _gpsSub = Geolocator.getServiceStatusStream().listen((ServiceStatus status) {
      if (status == ServiceStatus.disabled) {
        setState(() => _statusMsg = 'GPS turned OFF! Please turn ON Location.');
        _showGpsOffDialog();
      } else if (status == ServiceStatus.enabled && _isTracking) {
        setState(() => _statusMsg = t('tracking'));
      }
    });
  }

  Future<void> _checkGpsEnabledPrompt() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) _showGpsOffDialog();
  }

  Future<void> _showGpsOffDialog() async {
    if (!mounted || _gpsDialogOpen) return;
    _gpsDialogOpen = true;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.location_off, color: Colors.red),
            SizedBox(width: 8),
            Text('GPS is Turned Off'),
          ],
        ),
        content: const Text('Please turn ON your phone Location (GPS) to track your journey accurately.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await Geolocator.openLocationSettings();
            },
            child: const Text('Turn On GPS'),
          ),
        ],
      ),
    );
    _gpsDialogOpen = false;
  }

  Future<void> _loadTrips() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_dbKey);
    if (raw != null) {
      final List decoded = jsonDecode(raw);
      setState(() => _trips = decoded.map((e) => Map<String, dynamic>.from(e)).toList());
    }
  }

  Future<void> _saveTrips() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dbKey, jsonEncode(_trips));
  }

  Future<void> _loadParkingSpots() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_parkingKey);
    if (raw != null) {
      final List decoded = jsonDecode(raw);
      setState(() => _parkingSpots = decoded.map((e) => Map<String, dynamic>.from(e)).toList());
    }
  }

  Future<void> _saveParkingSpots() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_parkingKey, jsonEncode(_parkingSpots));
  }

  Future<void> _markParking() async {
    if (!await _requestAllPermissions()) return;

    final String? chosenType = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Select Parking Icon'),
        content: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _parkTypeBtn(ctx, 'bike', Icons.two_wheeler_rounded, 'Bike'),
            _parkTypeBtn(ctx, 'car', Icons.directions_car_rounded, 'Car'),
            _parkTypeBtn(ctx, 'cycle', Icons.pedal_bike_rounded, 'Cycle'),
            _parkTypeBtn(ctx, 'p', Icons.local_parking_rounded, 'P'),
          ],
        ),
      ),
    );
    if (chosenType == null) return;

    setState(() => _isMarkingParking = true);
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      final now = DateTime.now();
      final spot = {
        'id': now.millisecondsSinceEpoch,
        'lat': pos.latitude,
        'lng': pos.longitude,
        'type': chosenType,
        'date': DateFormat('dd MMM yyyy').format(now),
        'time': DateFormat('hh:mm a').format(now),
      };
      setState(() {
        _parkingSpots.insert(0, spot);
        if (_isTracking) {
          _tripParkings.add(spot);
          _saveActiveSession();
          _broadcastLive();
        }
        _statusMsg = 'Parking marked at ${spot['time']}';
      });
      await _saveParkingSpots();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Parking #${_parkingSpots.length} saved!')),
        );
      }
    } catch (_) {
      setState(() => _statusMsg = 'Could not get GPS for parking.');
    } finally {
      setState(() => _isMarkingParking = false);
    }
  }

  Widget _parkTypeBtn(BuildContext ctx, String val, IconData icon, String lbl) {
    return GestureDetector(
      onTap: () => Navigator.pop(ctx, val),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: Colors.indigo,
            child: Icon(icon, color: Colors.white),
          ),
          const SizedBox(height: 4),
          Text(lbl, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  void _showParkingHistorySheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(t('park_hist'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                if (_parkingSpots.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text('No parking spots saved yet.', style: TextStyle(color: Colors.grey)),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: _parkingSpots.length,
                      itemBuilder: (_, i) {
                        final spot = _parkingSpots[i];
                        final parkNumber = _parkingSpots.length - i;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: Colors.indigo,
                              child: Icon(getParkingIcon(spot['type']), color: Colors.white, size: 20),
                            ),
                            title: Text('Parking #$parkNumber (${spot['time']})', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                            subtitle: Text('${spot['date']}', style: const TextStyle(fontSize: 12)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.directions, color: Colors.green),
                                  onPressed: () => openGoogleMapsNav(
                                    (spot['lat'] as num).toDouble(),
                                    (spot['lng'] as num).toDouble(),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                                  onPressed: () async {
                                    setState(() => _parkingSpots.removeAt(i));
                                    setSheetState(() {});
                                    await _saveParkingSpots();
                                  },
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _saveActiveSession() async {
    if (!_isTracking || _startTime == null) return;
    final prefs = await SharedPreferences.getInstance();
    final data = {
      'startTimeISO': _startTime!.toIso8601String(),
      'totalKm': _totalKm,
      'lastLat': _lastLat,
      'lastLng': _lastLng,
      'route': _routePoints,
      'stops': _stops,
      'parkings': _tripParkings,
    };
    await prefs.setString(_activeKey, jsonEncode(data));
  }

  Future<void> _clearActiveSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_activeKey);
  }

  Future<void> _checkAndResumeActiveSession() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_activeKey);
    if (raw != null) {
      try {
        final Map<String, dynamic> data = jsonDecode(raw);
        _startTime = DateTime.parse(data['startTimeISO']);
        _totalKm = (data['totalKm'] as num).toDouble();
        _lastLat = (data['lastLat'] as num?)?.toDouble();
        _lastLng = (data['lastLng'] as num?)?.toDouble();
        _routePoints = List.from(data['route'] ?? []);
        _stops = List.from(data['stops'] ?? []);
        _tripParkings = List.from(data['parkings'] ?? []);
        await _startJourney(isResume: true);
      } catch (_) {
        await _clearActiveSession();
      }
    }
  }

  Future<bool> _requestAllPermissions() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      await _showGpsOffDialog();
      return false;
    }

    if (await Permission.notification.isDenied) {
      await Permission.notification.request();
    }

    var locStatus = await Permission.locationWhenInUse.status;
    if (!locStatus.isGranted) {
      locStatus = await Permission.locationWhenInUse.request();
      if (!locStatus.isGranted) {
        setState(() => _statusMsg = 'Location permission is required.');
        return false;
      }
    }

    var bgStatus = await Permission.locationAlways.status;
    if (!bgStatus.isGranted && mounted) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Background Location'),
          content: const Text('Select "Allow all the time" so tracking never stops when minimized.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Later')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Allow All The Time')),
          ],
        ),
      );
      if (proceed == true) {
        await Permission.locationAlways.request();
      }
    }

    if (await Permission.ignoreBatteryOptimizations.isDenied) {
      await Permission.ignoreBatteryOptimizations.request();
    }

    return true;
  }

  Future<void> _startJourney({bool isResume = false}) async {
    if (!isResume) {
      if (!await _requestAllPermissions()) return;
      _startTime = DateTime.now();
      _totalKm = 0.0;
      _lastLat = null;
      _lastLng = null;
      _routePoints = [];
      _stops = [];
      _tripParkings = [];
      _elapsedSec = 0;
    }

    setState(() {
      _isTracking = true;
      _lastMoveTime = DateTime.now();
      _stopRecordedAtLast = false;
      _statusMsg = isResume ? 'Resumed active journey...' : t('tracking');
    });

    await _saveActiveSession();
    _broadcastLive();

    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_startTime != null) {
        setState(() => _elapsedSec = DateTime.now().difference(_startTime!).inSeconds);
        _broadcastLive();
      }
    });

    final LocationSettings settings = AndroidSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 8,
      intervalDuration: const Duration(seconds: 2),
      foregroundNotificationConfig: const ForegroundNotificationConfig(
        notificationTitle: 'Journey Tracker Active',
        notificationText: 'Tracking distance & route in background',
        enableWakeLock: true,
        enableWifiLock: true,
        setOngoing: true,
      ),
    );

    await _posSub?.cancel();
    _posSub = Geolocator.getPositionStream(locationSettings: settings).listen((Position pos) {
      // Allow up to 65m accuracy so bus/indoor-roof travel doesn't drop distance
      if (pos.accuracy > 65) return;

      final now = DateTime.now();
      if (_lastLat != null && _lastLng != null) {
        final distMeters = Geolocator.distanceBetween(
          _lastLat!,
          _lastLng!,
          pos.latitude,
          pos.longitude,
        );

        // Ignore sudden GPS glitch jumps (> 1.5 km in single update)
        if (distMeters > 1500) return;

        // Count if moved >= 10m (while moving) OR >= 20m (even if speed unavailable in bus)
        if ((distMeters >= 10 && pos.speed >= 0.5) || distMeters >= 20) {
          setState(() {
            _totalKm += (distMeters / 1000.0);
            _lastLat = pos.latitude;
            _lastLng = pos.longitude;
            _lastMoveTime = now;
            _stopRecordedAtLast = false;
            _routePoints.add([pos.latitude, pos.longitude]);
            _statusMsg = 'GPS Locked (${pos.accuracy.round()}m)';
          });
          _saveActiveSession();
          _broadcastLive();
        } else if (_lastMoveTime != null &&
            !_stopRecordedAtLast &&
            now.difference(_lastMoveTime!).inSeconds >= 75) {
          _stops.add({
            'lat': _lastLat,
            'lng': _lastLng,
            'time': DateFormat('hh:mm a').format(now),
          });
          _stopRecordedAtLast = true;
          _saveActiveSession();
          _broadcastLive();
        }
      } else {
        setState(() {
          _lastLat = pos.latitude;
          _lastLng = pos.longitude;
          _lastMoveTime = now;
          _routePoints.add([pos.latitude, pos.longitude]);
          _statusMsg = 'GPS Locked (${pos.accuracy.round()}m)';
        });
        _saveActiveSession();
        _broadcastLive();
      }
    });
  }

  Future<void> _finishJourney() async {
    await _posSub?.cancel();
    _timer?.cancel();
    await _clearActiveSession();

    final endTime = DateTime.now();
    final durSec = _startTime != null ? endTime.difference(_startTime!).inSeconds : _elapsedSec;

    final TripData trip = {
      'id': DateTime.now().millisecondsSinceEpoch,
      'dateISO': (_startTime ?? endTime).toIso8601String(),
      'startStr': DateFormat('hh:mm:ss a').format(_startTime ?? endTime),
      'endStr': DateFormat('hh:mm:ss a').format(endTime),
      'durationSec': durSec,
      'distanceKm': double.parse(_totalKm.toStringAsFixed(2)),
      'route': _routePoints,
      'stops': _stops,
      'parkings': _tripParkings,
    };

    setState(() {
      _isTracking = false;
      _trips.insert(0, trip);
      _statusMsg = '${t('saved')} (${trip['distanceKm']} km)';
    });
    _broadcastLive();
    await _saveTrips();
  }

  Future<void> _deleteTrip(int id) async {
    setState(() => _trips.removeWhere((e) => e['id'] == id));
    await _saveTrips();
  }

  Future<void> _clearAllData() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('clear_all')),
        content: Text(t('clear_confirm')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('confirm')),
          ),
        ],
      ),
    );
    if (ok == true) {
      setState(() {
        _trips.clear();
        if (!_isTracking) {
          _totalKm = 0.0;
          _elapsedSec = 0;
          _startTime = null;
        }
      });
      await _saveTrips();
    }
  }

  List<TripData> get _filteredTrips {
    final now = DateTime.now();
    return _trips.where((item) {
      final d = DateTime.parse(item['dateISO']);
      if (_filter == 'daily') {
        return d.year == now.year && d.month == now.month && d.day == now.day;
      } else if (_filter == 'weekly') {
        return now.difference(d).inDays < 7;
      } else if (_filter == 'monthly') {
        return d.year == now.year && d.month == now.month;
      } else {
        return d.year == now.year;
      }
    }).toList();
  }

  List<ChartBar> _buildChartData() {
    final now = DateTime.now();
    final List<ChartBar> bars = [];

    if (_filter == 'weekly') {
      for (int i = 6; i >= 0; i--) {
        final day = now.subtract(Duration(days: i));
        double km = 0;
        for (final item in _trips) {
          final d = DateTime.parse(item['dateISO']);
          if (d.year == day.year && d.month == day.month && d.day == day.day) {
            km += (item['distanceKm'] as num).toDouble();
          }
        }
        if (i == 0 && _isTracking) km += _totalKm;
        bars.add({'label': DateFormat('E').format(day), 'km': km});
      }
    } else if (_filter == 'monthly') {
      final curWeek = ((now.day - 1) ~/ 7) + 1;
      for (int w = 1; w <= 5; w++) {
        double km = 0;
        for (final item in _trips) {
          final d = DateTime.parse(item['dateISO']);
          if (d.year == now.year && d.month == now.month) {
            final weekNum = ((d.day - 1) ~/ 7) + 1;
            if (weekNum == w) km += (item['distanceKm'] as num).toDouble();
          }
        }
        if (w == curWeek && _isTracking) km += _totalKm;
        bars.add({'label': 'W$w', 'km': km});
      }
    } else if (_filter == 'yearly') {
      const months = ['J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'];
      for (int m = 1; m <= 12; m++) {
        double km = 0;
        for (final item in _trips) {
          final d = DateTime.parse(item['dateISO']);
          if (d.year == now.year && d.month == m) {
            km += (item['distanceKm'] as num).toDouble();
          }
        }
        if (m == now.month && _isTracking) km += _totalKm;
        bars.add({'label': months[m - 1], 'km': km});
      }
    }
    return bars;
  }

  String _fmtHMS(int sec) {
    final h = (sec ~/ 3600).toString().padLeft(2, '0');
    final m = ((sec % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  String _fmtHMSText(int sec) {
    final h = sec ~/ 3600;
    final m = (sec % 3600) ~/ 60;
    final s = sec % 60;
    return '${h}h ${m}m ${s}s';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF1E293B) : Colors.white;
    final innerColor = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final filtered = _filteredTrips;

    final sumKm = filtered.fold<double>(0.0, (p, e) => p + (e['distanceKm'] as num).toDouble()) +
        (_isTracking ? _totalKm : 0.0);
    final sumSec = filtered.fold<int>(0, (p, e) => p + (e['durationSec'] as int)) +
        (_isTracking ? _elapsedSec : 0);
    final chartData = _buildChartData();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          t('title'),
          style: TextStyle(fontWeight: FontWeight.bold, color: widget.accentColor),
        ),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.translate),
            onSelected: widget.onSelectLang,
            itemBuilder: (_) => kTranslations.entries
                .map((e) => PopupMenuItem(value: e.key, child: Text(e.value['name']!)))
                .toList(),
          ),
          IconButton(
            icon: Icon(isDark ? Icons.light_mode : Icons.dark_mode),
            onPressed: () => widget.onToggleTheme(Theme.of(context).brightness),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(kAccentColors.length, (idx) {
                final selected = idx == widget.colorIndex;
                return GestureDetector(
                  onTap: () => widget.onSelectColor(idx),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    width: selected ? 28 : 22,
                    height: selected ? 28 : 22,
                    decoration: BoxDecoration(
                      color: kAccentColors[idx],
                      shape: BoxShape.circle,
                      border: selected ? Border.all(color: isDark ? Colors.white : Colors.black, width: 2.5) : null,
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 14),

            // Live Tracking Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 10)],
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: innerColor, borderRadius: BorderRadius.circular(12)),
                          child: Column(
                            children: [
                              Text(t('dist'), style: const TextStyle(fontSize: 12, color: Colors.grey)),
                              const SizedBox(height: 4),
                              Text(
                                '${_totalKm.toStringAsFixed(2)} km',
                                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: widget.accentColor),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: innerColor, borderRadius: BorderRadius.circular(12)),
                          child: Column(
                            children: [
                              Text(t('dur'), style: const TextStyle(fontSize: 12, color: Colors.grey)),
                              const SizedBox(height: 4),
                              Text(
                                _fmtHMS(_elapsedSec),
                                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: widget.accentColor),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${t('start_time')}: ${_startTime != null ? DateFormat('hh:mm:ss a').format(_startTime!) : '--:--:--'}',
                    style: const TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  const SizedBox(height: 14),

                  // Start/Finish Button + Live Map Eye Button
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _isTracking ? Colors.red : widget.accentColor,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            onPressed: _isTracking ? _finishJourney : () => _startJourney(),
                            child: Text(
                              _isTracking ? t('finish_btn') : t('start_btn'),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        height: 52,
                        width: 56,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: innerColor,
                            foregroundColor: widget.accentColor,
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(color: widget.accentColor, width: 1.5),
                            ),
                          ),
                          onPressed: () {
                            _broadcastLive();
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => LiveMapScreen(
                                  liveNotifier: _liveNotifier,
                                  title: t('live_map'),
                                  accentColor: widget.accentColor,
                                ),
                              ),
                            );
                          },
                          child: const Icon(Icons.visibility_rounded, size: 26),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _statusMsg.isEmpty ? t('ready') : _statusMsg,
                    style: TextStyle(fontSize: 12, color: widget.accentColor),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Bike Parking Card
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8)],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.indigo,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _isMarkingParking ? null : _markParking,
                      icon: const Icon(Icons.local_parking, size: 18),
                      label: Text(_isMarkingParking ? '...' : t('mark_park'), style: const TextStyle(fontSize: 12)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.teal,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _parkingSpots.isEmpty
                          ? null
                          : () => openGoogleMapsNav(
                                (_parkingSpots.first['lat'] as num).toDouble(),
                                (_parkingSpots.first['lng'] as num).toDouble(),
                              ),
                      icon: const Icon(Icons.directions_bike, size: 18),
                      label: Text(t('go_park'), style: const TextStyle(fontSize: 12)),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: t('park_hist'),
                    icon: Icon(Icons.history, color: widget.accentColor),
                    onPressed: _showParkingHistorySheet,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Summary & Bar Chart Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 10)],
              ),
              child: Column(
                children: [
                  Row(
                    children: ['daily', 'weekly', 'monthly', 'yearly'].map((f) {
                      final active = _filter == f;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _filter = f),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: active ? widget.accentColor : innerColor,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              t(f),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: active ? Colors.white : Colors.grey,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _sumBox(innerColor, sumKm.toStringAsFixed(2), t('total_km')),
                      const SizedBox(width: 8),
                      _sumBox(innerColor, _fmtHMSText(sumSec), t('total_time')),
                      const SizedBox(width: 8),
                      _sumBox(innerColor, '${filtered.length}', t('trips')),
                    ],
                  ),
                  if (_filter != 'daily' && chartData.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _buildBarChart(chartData, innerColor),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Trip History Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 10)],
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(t('history'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                      TextButton(
                        onPressed: _trips.isEmpty ? null : _clearAllData,
                        child: Text(t('clear_all'), style: const TextStyle(color: Colors.red, fontSize: 12)),
                      ),
                    ],
                  ),
                  if (filtered.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(t('no_trips'), style: const TextStyle(color: Colors.grey)),
                    )
                  else
                    ...filtered.map((item) {
                      final dateStr = DateFormat('dd MMM yyyy').format(DateTime.parse(item['dateISO']));
                      return GestureDetector(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => RouteMapScreen(
                                trip: item,
                                title: t('route_map'),
                                noRouteMsg: t('no_route'),
                                accentColor: widget.accentColor,
                                durationText: _fmtHMSText(item['durationSec']),
                              ),
                            ),
                          );
                        },
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: innerColor,
                            borderRadius: BorderRadius.circular(12),
                            border: Border(left: BorderSide(color: widget.accentColor, width: 4)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(dateStr, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                  Text('${item['startStr']} - ${item['endStr']}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                                  Text(_fmtHMSText(item['durationSec']), style: const TextStyle(fontSize: 12, color: Colors.grey)),
                                  const SizedBox(height: 3),
                                  Row(
                                    children: [
                                      Icon(Icons.play_circle_outline, size: 14, color: widget.accentColor),
                                      const SizedBox(width: 4),
                                      Text(t('view_map'), style: TextStyle(fontSize: 11, color: widget.accentColor)),
                                    ],
                                  ),
                                ],
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text('${item['distanceKm']} km', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: widget.accentColor)),
                                  const SizedBox(height: 6),
                                  GestureDetector(
                                    onTap: () => _deleteTrip(item['id']),
                                    child: Text(t('delete'), style: const TextStyle(fontSize: 12, color: Colors.red)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const Text('Developed by Riju De', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.grey)),
          ],
        ),
      ),
    );
  }

  Widget _buildBarChart(List<ChartBar> data, Color bg) {
    double maxKm = 1.0;
    for (final d in data) {
      if ((d['km'] as double) > maxKm) maxKm = d['km'] as double;
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      height: 155,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: data.map((d) {
          final km = d['km'] as double;
          final barHeight = km <= 0 ? 4.0 : (km / maxKm) * 90.0;
          return Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  km > 0 ? km.toStringAsFixed(km >= 10 ? 0 : 1) : '',
                  style: const TextStyle(fontSize: 9, color: Colors.grey),
                ),
                const SizedBox(height: 3),
                Container(
                  width: data.length > 8 ? 10 : 18,
                  height: barHeight,
                  decoration: BoxDecoration(
                    color: km > 0 ? widget.accentColor : Colors.grey.withOpacity(0.25),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                const SizedBox(height: 5),
                Text(d['label'], style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.grey)),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _sumBox(Color bg, String val, String lbl) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
        child: Column(
          children: [
            Text(val, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: widget.accentColor)),
            const SizedBox(height: 2),
            Text(lbl, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}

Widget _build3DPin({required Color topColor, required Color bottomColor, required IconData icon, required String label}) {
  return Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(6)),
        child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
      ),
      const SizedBox(height: 2),
      Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [topColor, bottomColor]),
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.4), blurRadius: 6, offset: const Offset(0, 4))],
        ),
        child: Icon(icon, color: Colors.white, size: 18),
      ),
    ],
  );
}

Widget _buildStopDot(String timeLabel) {
  return Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(color: Colors.orange.shade900, borderRadius: BorderRadius.circular(5)),
        child: Text(timeLabel, style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.bold)),
      ),
      const SizedBox(height: 2),
      Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: Colors.orange,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.35), blurRadius: 4)],
        ),
      ),
    ],
  );
}

double _calcBearing(LatLng start, LatLng end) {
  final lat1 = start.latitude * math.pi / 180;
  final lon1 = start.longitude * math.pi / 180;
  final lat2 = end.latitude * math.pi / 180;
  final lon2 = end.longitude * math.pi / 180;
  final dLon = lon2 - lon1;
  final y = math.sin(dLon) * math.cos(lat2);
  final x = math.cos(lat1) * math.sin(lat2) - math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
  return math.atan2(y, x);
}

// Live Map Preview Screen (Opened from Eye Button)
class LiveMapScreen extends StatelessWidget {
  final ValueNotifier<TripData> liveNotifier;
  final String title;
  final Color accentColor;

  const LiveMapScreen({
    super.key,
    required this.liveNotifier,
    required this.title,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ValueListenableBuilder<TripData>(
        valueListenable: liveNotifier,
        builder: (context, data, _) {
          final List rawRoute = (data['route'] as List?) ?? [];
          final List rawStops = (data['stops'] as List?) ?? [];
          final List rawParks = (data['parkings'] as List?) ?? [];
          final double km = (data['distanceKm'] as num?)?.toDouble() ?? 0.0;
          final int sec = (data['durationSec'] as int?) ?? 0;

          final List<LatLng> points = rawRoute
              .map((p) => LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()))
              .toList();

          if (points.isEmpty) {
            return const Center(
              child: Text('Start your journey to see live route on map.', style: TextStyle(color: Colors.grey)),
            );
          }

          final List<Marker> markers = [];
          for (final s in rawStops) {
            markers.add(
              Marker(
                point: LatLng((s['lat'] as num).toDouble(), (s['lng'] as num).toDouble()),
                width: 64,
                height: 36,
                child: _buildStopDot(s['time'] ?? 'STOP'),
              ),
            );
          }
          for (final pk in rawParks) {
            markers.add(
              Marker(
                point: LatLng((pk['lat'] as num).toDouble(), (pk['lng'] as num).toDouble()),
                width: 60,
                height: 58,
                child: _build3DPin(
                  topColor: const Color(0xFF6366F1),
                  bottomColor: const Color(0xFF312E81),
                  icon: getParkingIcon(pk['type']),
                  label: pk['time'] ?? 'PARK',
                ),
              ),
            );
          }

          markers.add(
            Marker(
              point: points.first,
              width: 60,
              height: 58,
              child: _build3DPin(
                topColor: const Color(0xFF4ADE80),
                bottomColor: const Color(0xFF15803D),
                icon: Icons.play_arrow_rounded,
                label: 'START',
              ),
            ),
          );

          final double angle = points.length >= 2 ? _calcBearing(points[points.length - 2], points.last) : 0.0;
          markers.add(
            Marker(
              point: points.last,
              width: 40,
              height: 40,
              child: Transform.rotate(
                angle: angle,
                child: const Icon(Icons.navigation, color: Color(0xFFDC2626), size: 34),
              ),
            ),
          );

          final h = (sec ~/ 3600).toString().padLeft(2, '0');
          final m = ((sec % 3600) ~/ 60).toString().padLeft(2, '0');
          final s = (sec % 60).toString().padLeft(2, '0');

          return Column(
            children: [
              Expanded(
                child: FlutterMap(
                  options: MapOptions(initialCenter: points.last, initialZoom: 16.0),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}',
                      userAgentPackageName: 'com.rijude.journey_tracker',
                    ),
                    PolylineLayer(
                      polylines: [
                        Polyline(points: points, color: const Color(0xFF0284C7), strokeWidth: 5.5),
                      ],
                    ),
                    MarkerLayer(markers: markers),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(14),
                color: Theme.of(context).cardColor,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Text('${km.toStringAsFixed(2)} km', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: accentColor)),
                    Text('$h:$m:$s', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: accentColor)),
                    const Text('LIVE', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.red)),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// Saved Route Map Screen with Moving Arrow Preview Animation
class RouteMapScreen extends StatefulWidget {
  final TripData trip;
  final String title;
  final String noRouteMsg;
  final Color accentColor;
  final String durationText;

  const RouteMapScreen({
    super.key,
    required this.trip,
    required this.title,
    required this.noRouteMsg,
    required this.accentColor,
    required this.durationText,
  });

  @override
  State<RouteMapScreen> createState() => _RouteMapScreenState();
}

class _RouteMapScreenState extends State<RouteMapScreen> {
  final MapController _mapCtrl = MapController();
  late List<LatLng> _allPoints;
  late List _rawStops;
  late List _rawParks;

  Timer? _animTimer;
  bool _isPlaying = false;
  int _animIndex = 0;

  @override
  void initState() {
    super.initState();
    final List rawRoute = (widget.trip['route'] as List?) ?? [];
    _rawStops = (widget.trip['stops'] as List?) ?? [];
    _rawParks = (widget.trip['parkings'] as List?) ?? [];
    _allPoints = rawRoute
        .map((p) => LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()))
        .toList();
    _animIndex = _allPoints.isNotEmpty ? _allPoints.length - 1 : 0;
  }

  @override
  void dispose() {
    _animTimer?.cancel();
    super.dispose();
  }

  void _togglePreview() {
    if (_allPoints.length < 2) return;
    if (_isPlaying) {
      _animTimer?.cancel();
      setState(() => _isPlaying = false);
      return;
    }

    setState(() {
      _isPlaying = true;
      if (_animIndex >= _allPoints.length - 1) _animIndex = 0;
    });

    final int stepMs = math.max(60, math.min(350, (8000 / _allPoints.length).round()));
    _animTimer = Timer.periodic(Duration(milliseconds: stepMs), (timer) {
      if (_animIndex < _allPoints.length - 1) {
        setState(() => _animIndex++);
        _mapCtrl.move(_allPoints[_animIndex], _mapCtrl.camera.zoom);
      } else {
        timer.cancel();
        setState(() => _isPlaying = false);
      }
    });
  }

  void _showNavigateDialog(BuildContext context, LatLng startPt, LatLng endPt) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Navigate in Google Maps'),
        content: const Text('Where do you want to navigate from your current location?'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              openGoogleMapsNav(startPt.latitude, startPt.longitude);
            },
            child: const Text('Start Location'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              openGoogleMapsNav(endPt.latitude, endPt.longitude);
            },
            child: const Text('Destination (Finish)'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visiblePoints = _allPoints.isEmpty ? <LatLng>[] : _allPoints.sublist(0, _animIndex + 1);
    final List<Marker> markers = [];

    if (visiblePoints.isNotEmpty) {
      for (final s in _rawStops) {
        markers.add(
          Marker(
            point: LatLng((s['lat'] as num).toDouble(), (s['lng'] as num).toDouble()),
            width: 64,
            height: 36,
            child: _buildStopDot(s['time'] ?? 'STOP'),
          ),
        );
      }

      for (final pk in _rawParks) {
        markers.add(
          Marker(
            point: LatLng((pk['lat'] as num).toDouble(), (pk['lng'] as num).toDouble()),
            width: 60,
            height: 58,
            child: _build3DPin(
              topColor: const Color(0xFF6366F1),
              bottomColor: const Color(0xFF312E81),
              icon: getParkingIcon(pk['type']),
              label: pk['time'] ?? 'PARK',
            ),
          ),
        );
      }

      markers.add(
        Marker(
          point: _allPoints.first,
          width: 60,
          height: 58,
          child: _build3DPin(
            topColor: const Color(0xFF4ADE80),
            bottomColor: const Color(0xFF15803D),
            icon: Icons.play_arrow_rounded,
            label: 'START',
          ),
        ),
      );

      if (_animIndex == _allPoints.length - 1 && !_isPlaying) {
        markers.add(
          Marker(
            point: _allPoints.last,
            width: 60,
            height: 58,
            child: _build3DPin(
              topColor: const Color(0xFFF87171),
              bottomColor: const Color(0xFFB91C1C),
              icon: Icons.flag_rounded,
              label: 'FINISH',
            ),
          ),
        );
      } else {
        // Moving Red Arrow during Preview Animation
        final double angle = visiblePoints.length >= 2
            ? _calcBearing(visiblePoints[visiblePoints.length - 2], visiblePoints.last)
            : 0.0;
        markers.add(
          Marker(
            point: visiblePoints.last,
            width: 44,
            height: 44,
            child: Transform.rotate(
              angle: angle,
              child: const Icon(Icons.navigation, color: Color(0xFFDC2626), size: 36),
            ),
          ),
        );
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (_allPoints.isNotEmpty)
            TextButton.icon(
              onPressed: () => _showNavigateDialog(context, _allPoints.first, _allPoints.last),
              icon: const Icon(Icons.navigation_rounded),
              label: const Text('Navigate'),
            ),
        ],
      ),
      floatingActionButton: _allPoints.length >= 2
          ? Padding(
              padding: const EdgeInsets.only(bottom: 72),
              child: FloatingActionButton.extended(
                onPressed: _togglePreview,
                backgroundColor: _isPlaying ? Colors.red : widget.accentColor,
                foregroundColor: Colors.white,
                icon: Icon(_isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                label: Text(_isPlaying ? 'Pause' : 'Preview'),
              ),
            )
          : null,
      body: Column(
        children: [
          Expanded(
            child: _allPoints.isEmpty
                ? Center(child: Text(widget.noRouteMsg, style: const TextStyle(color: Colors.grey)))
                : FlutterMap(
                    mapController: _mapCtrl,
                    options: MapOptions(
                      initialCenter: _allPoints[_allPoints.length ~/ 2],
                      initialZoom: 15.5,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}',
                        userAgentPackageName: 'com.rijude.journey_tracker',
                      ),
                      PolylineLayer(
                        polylines: [
                          Polyline(points: visiblePoints, color: const Color(0xFF0284C7), strokeWidth: 5.5),
                        ],
                      ),
                      MarkerLayer(markers: markers),
                    ],
                  ),
          ),
          Container(
            padding: const EdgeInsets.all(16),
            color: Theme.of(context).cardColor,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Column(
                  children: [
                    Text('${widget.trip['distanceKm']} km', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: widget.accentColor)),
                    const Text('Distance', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  ],
                ),
                Column(
                  children: [
                    Text(widget.durationText, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: widget.accentColor)),
                    const Text('Duration', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  ],
                ),
                Column(
                  children: [
                    Text('${_rawStops.length}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.orange)),
                    const Text('Stops', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
