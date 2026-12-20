import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:permission_handler/permission_handler.dart' hide ServiceStatus;
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

typedef TripData = Map<String, dynamic>;
typedef ChartBar = Map<String, dynamic>;

const String kCurrentVersion = '2.3.4';
const String kAppVersion = 'App Version $kCurrentVersion';
const String kVersionJsonUrl =
    'https://raw.githubusercontent.com/BakerBalok/journey-tracker-apk/main/version.json';
const String kDirectApkDownloadUrl =
    'https://github.com/BakerBalok/journey-tracker-apk/releases/latest/download/Journey-Tracker.apk';
const String kUpiId = 'Journeytraker@ptyes';
const String kBackupFilePath =
    '/storage/emulated/0/Download/journey_tracker_backup.json';

// ---------------------------------------------------------------------
// LIVE LOCATION SHARING (see LIVE_SHARE_SETUP.md)
// Backend = free Supabase project (database + 3 small SQL functions).
// 1) Paste your Supabase Project URL and Publishable key below
//    (the publishable key is meant to be public, it is safe in the app).
// 2) Put track.html on GitHub Pages and check the page URL below.
// Leave them empty and the app still works - only the
// "Share live location" option asks you to finish the setup first.
// ---------------------------------------------------------------------
const String kLiveSupabaseUrl = 'https://fevujqwhnpidmfvveayq.supabase.co'; // e.g. https://abcdxyz.supabase.co
const String kLiveSupabaseKey = 'sb_publishable_RqLylZdfMgpVm-7z1aUEWQ_5wN-Yk9a'; // e.g. sb_publishable_xxxxxxxx
const String kLiveTrackPageUrl =
    'https://bakerbalok.github.io/journey-tracker-apk/track.html';

class _LiveShareDuration {
  final String label;
  final int minutes; // 0 = until the rider stops it
  const _LiveShareDuration(this.label, this.minutes);
}

const List<_LiveShareDuration> kLiveShareDurations = [
  _LiveShareDuration('15 minutes', 15),
  _LiveShareDuration('1 hour', 60),
  _LiveShareDuration('5 hours', 300),
  _LiveShareDuration('Until I turn it off', 0),
];

// Official Journey Tracker Brand Palette
const Color kBrandMidnightNavy = Color(0xFF061638);
const Color kBrandDeepRoyalBlue = Color(0xFF09275C);
const Color kBrandGoldenYellow = Color(0xFFFFD21F);
const Color kBrandMidGold = Color(0xFFFFB000);
const Color kBrandVibrantOrange = Color(0xFFFF9700);
const Color kBrandPureWhite = Color(0xFFFFFFFF);
const Color kBrandIceBlue = Color(0xFFDCE6F7);
const Color kBrandNavBlue = Color(0xFF123B75);
const Color kBrandInactiveNav = Color(0xFF8BA4CC);

const MethodChannel _bubbleChannel =
    MethodChannel('com.rijude.journey_tracker/bubble');

const List<String> kVehicleOptions = [
  'Bike',
  'Ev-Bike',
  'Cycle',
  'Ev-Cycle',
  'Car',
  'Ev-Car',
  'Toto',
  'Auto',
  'Truck',
  'Tuk-Tuk',
  'Walk',
  'Bus',
  'Others',
];

bool isElectricVehicle(String type) {
  return type == 'Ev-Bike' ||
      type == 'Ev-Cycle' ||
      type == 'Ev-Car' ||
      type == 'Toto';
}

bool isNonFuelCycle(String type) {
  // Human-powered / public transport: no fuel or charging cost
  return type == 'Cycle' || type == 'Walk' || type == 'Bus';
}

// Google Maps URL travel mode for the rider's selected vehicle
String getGoogleTravelMode(String vehicleType) {
  switch (vehicleType) {
    case 'Cycle':
    case 'Ev-Cycle':
      return 'bicycling';
    case 'Bike':
    case 'Ev-Bike':
      return 'two-wheeler';
    case 'Walk':
      return 'walking';
    case 'Bus':
      return 'transit';
    default:
      return 'driving';
  }
}

// OSRM routing profile (used for live distance-to-home)
String getRoutingProfile(String vehicleType) {
  switch (vehicleType) {
    case 'Cycle':
    case 'Ev-Cycle':
      return 'bike';
    case 'Walk':
      return 'foot';
    default:
      return 'car';
  }
}

// Always holds the vehicle currently selected in the rider profile so every
// "Go / Navigate" button can pick the matching route type automatically.
String gActiveVehicleType = 'Bike';

String currentTravelMode() => getGoogleTravelMode(gActiveVehicleType);

double _haversineM(double lat1, double lon1, double lat2, double lon2) {
  const double r = 6371000.0;
  final double p1 = lat1 * math.pi / 180.0;
  final double p2 = lat2 * math.pi / 180.0;
  final double dp = (lat2 - lat1) * math.pi / 180.0;
  final double dl = (lon2 - lon1) * math.pi / 180.0;
  final double a = math.sin(dp / 2) * math.sin(dp / 2) +
      math.cos(p1) * math.cos(p2) * math.sin(dl / 2) * math.sin(dl / 2);
  return 2 * r * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}

class _RouteSnap {
  final double remainingM;
  final double offRouteM;
  final int segIndex;
  const _RouteSnap(this.remainingM, this.offRouteM, this.segIndex);
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));
  runApp(const JourneyTrackerApp());
}

Future<void> openGoogleMapsNav(double lat, double lng,
    {String? travelMode}) async {
  final String mode = travelMode ?? currentTravelMode();
  final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=$mode');
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
}

Future<void> openGoogleMapsRoute(
    double sLat, double sLng, double eLat, double eLng,
    {String? travelMode}) async {
  final String mode = travelMode ?? currentTravelMode();
  final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&origin=$sLat,$sLng&destination=$eLat,$eLng&travelmode=$mode');
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
}

Future<void> openNearestPlaceSearch(
    String query, double lat, double lng) async {
  final encoded = Uri.encodeComponent(query);
  final uri =
      Uri.parse('https://www.google.com/maps/search/$encoded/@$lat,$lng,15z');
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
}

Future<void> makePhoneCall(String number) async {
  final uri = Uri.parse('tel:$number');
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
}

Future<void> sendEmergencySms(String message) async {
  final uri = Uri.parse('sms:?body=${Uri.encodeComponent(message)}');
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
}

// Opens the system share sheet: WhatsApp, WhatsApp Business, Telegram,
// SMS, e-mail ... whatever the rider has installed.
Future<void> shareTextMessage(String text, {String? subject}) async {
  try {
    await Share.share(text, subject: subject);
  } catch (_) {}
}

Future<void> openExternalLink(String url) async {
  final uri = Uri.parse(url);
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
}

Future<void> openUpiDonate(String amount) async {
  final cleanAmount = amount.trim();
  final uri = Uri.parse(
    'upi://pay?pa=$kUpiId&pn=Journey%20Tracker&am=$cleanAmount&cu=INR&tn=Support%20Journey%20Tracker',
  );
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

IconData getVehicleIcon(String type) {
  switch (type) {
    case 'Walk':
      return Icons.directions_walk_rounded;
    case 'Bus':
      return Icons.directions_bus_rounded;
    case 'Cycle':
    case 'Ev-Cycle':
      return Icons.pedal_bike_rounded;
    case 'Car':
    case 'Ev-Car':
      return Icons.directions_car_rounded;
    case 'Toto':
    case 'Auto':
    case 'Tuk-Tuk':
      return Icons.electric_rickshaw_rounded;
    case 'Truck':
      return Icons.local_shipping_rounded;
    case 'Others':
      return Icons.commute_rounded;
    default:
      return Icons.two_wheeler_rounded;
  }
}

const Map<String, Map<String, String>> kTranslations = {
  'en': {
    'name': 'English',
    'title': 'Journey Tracker',
    'dist': 'Total Distance',
    'dur': 'Duration',
    'start_time': 'Start Time',
    'start_btn': 'Start Journey',
    'finish_btn': 'Finish Journey',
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
    'clear_confirm': 'Delete ALL saved trip history from app & device backup?',
    'cancel': 'Cancel',
    'confirm': 'Clear',
    'view_map': 'Tap to view route & preview',
    'route_map': 'Journey Route Map',
    'live_map': 'Live Travel Preview',
    'no_route': 'No GPS route points saved yet.',
    'mark_park': 'Mark Parking',
    'go_park': 'Go to Park',
    'park_hist': 'Parking History',
    'pin_cust': 'Pin Customer',
    'nav_home': 'Home',
    'nav_nearby': 'Nearby',
    'nav_profile': 'Profile',
    'nav_settings': 'Settings',
    'nearby_title': 'Nearby Utilities',
    'profile_title': 'Rider Profile',
    'settings_title': 'App Settings',
    'cashbook_title': 'Today Cashbook & Profit',
    'add_earning': 'Add Earning',
    'cod_cash': 'COD Cash',
    'online_pay': 'Online Pay',
    'net_profit': 'Net Profit',
    'share_report': 'Share Report',
    'share_live': 'Share Live Location',
    'appearance_voice': 'Appearance, Bubble, Speed & Language',
    'floating_bubble': 'Floating Mini Bubble',
    'voice_alerts': 'Voice Milestone Alerts',
    'voice_interval': 'Voice Alert Interval',
    'voice_select': 'Google Voice Style',
    'theme_title': 'Brand Navy / Light Theme',
    'accent_color': 'Accent Color Palette',
    'app_lang': 'App & Map Language',
    'data_updates': 'Data & App Updates',
    'check_update': 'Check for New Update',
    'search_hint': 'Search place on map (e.g. Tea, Puncture)...',
    'all_in_maps': 'All in Maps',
    'away_home': 'Away from Home',
    'go_home': 'Go Home',
    'share_app_title': 'Share This App',
    'copy_link': 'Copy Link',
    'share_via': 'Share App',
  },
  'bn': {
    'name': 'বাংলা',
    'title': 'জার্নি ট্র্যাকার',
    'dist': 'মোট দূরত্ব',
    'dur': 'মোট সময়',
    'start_time': 'শুরুর সময়',
    'start_btn': 'যাত্রা শুরু',
    'finish_btn': 'যাত্রা শেষ',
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
    'clear_confirm': 'অ্যাপ ও ডিভাইস ব্যাকআপ থেকে সব ডেটা মুছে ফেলতে চান?',
    'cancel': 'বাতিল',
    'confirm': 'মুছুন',
    'view_map': 'ম্যাপ ও প্রিভিউ দেখতে ট্যাপ করুন',
    'route_map': 'জার্নি রুট ম্যাপ',
    'live_map': 'লাইভ ট্রাভেল প্রিভিউ',
    'no_route': 'এখনো কোনো ম্যাপ পয়েন্ট সেভ হয়নি।',
    'mark_park': 'পার্কিং মার্ক',
    'go_park': 'পার্কিং-এ যান',
    'park_hist': 'পার্কিং হিস্ট্রি',
    'pin_cust': 'কাস্টমার পিন',
    'nav_home': 'হোম',
    'nav_nearby': 'নিয়ারবাই',
    'nav_profile': 'প্রোফাইল',
    'nav_settings': 'সেটিংস',
    'nearby_title': 'কাছাকাছি পরিষেবা',
    'profile_title': 'রাইডার প্রোফাইল',
    'settings_title': 'অ্যাপ সেটিংস',
    'cashbook_title': 'আজকের ক্যাশবুক ও লাভ',
    'add_earning': 'আয় যোগ করুন',
    'cod_cash': 'ক্যাশ (COD)',
    'online_pay': 'অনলাইন আয়',
    'net_profit': 'আসল লাভ',
    'share_report': 'রিপোর্ট শেয়ার',
    'share_live': 'লাইভ লোকেশন শেয়ার',
    'appearance_voice': 'থিম, বাবেল, স্পিড ও ভাষা',
    'floating_bubble': 'ফ্লোটিং মিনি বাবেল (X-এ টানলে হাইড)',
    'voice_alerts': 'ভয়েস মাইলস্টোন অ্যালার্ট',
    'voice_interval': 'কত কিমি পর ভয়েস বলবে',
    'voice_select': 'গুগল ভয়েস পরিবর্তন',
    'theme_title': 'ব্র্যান্ড নেভি / লাইট থিম',
    'accent_color': 'অ্যাকসেন্ট কালার প্যালেট',
    'app_lang': 'অ্যাপ ও ম্যাপের ভাষা',
    'data_updates': 'ডেটা ও অ্যাপ আপডেট',
    'check_update': 'নতুন আপডেট চেক করুন',
    'search_hint': 'ম্যাপে খুঁজুন (যেমন: চা, পাংচার, স্টেশন)...',
    'all_in_maps': 'সব ম্যাপে দেখুন',
    'away_home': 'বাড়ি থেকে দূরত্ব',
    'go_home': 'বাড়ি ফিরুন',
    'share_app_title': 'অ্যাপটি শেয়ার করুন',
    'copy_link': 'লিংক কপি',
    'share_via': 'শেয়ার করুন',
  },
  'hi': {
    'name': 'हिन्दी',
    'title': 'जर्नी ट्रैकर',
    'dist': 'कुल दूरी',
    'dur': 'अवधि',
    'start_time': 'शुरू समय',
    'start_btn': 'यात्रा शुरू करें',
    'finish_btn': 'यात्रा समाप्त',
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
    'clear_confirm':
        'क्या आप ऐप और डिवाइस बैकअप से सभी डेटा हटाना चाहते हैं?',
    'cancel': 'रद्द करें',
    'confirm': 'हटाएं',
    'view_map': 'मैप और प्रीव्यू देखने के लिए टैप करें',
    'route_map': 'यात्रा रूट मैप',
    'live_map': 'लाइव ट्रैवल प्रीव्यू',
    'no_route': 'अभी कोई रूट पॉइंट नहीं है।',
    'mark_park': 'पार्किंग मार्क',
    'go_park': 'पार्किंग जाएं',
    'park_hist': 'पार्किंग हिस्ट्री',
    'pin_cust': 'कस्टमर पिन',
    'nav_home': 'होम',
    'nav_nearby': 'नियरबाय',
    'nav_profile': 'प्रोफाइल',
    'nav_settings': 'सेटिंग्स',
    'nearby_title': 'नजदीकी सुविधाएं',
    'profile_title': 'राइडर प्रोफाइल',
    'settings_title': 'ऐप सेटिंग्स',
    'cashbook_title': 'आज की कैशबुक और लाभ',
    'add_earning': 'कमाई जोड़ें',
    'cod_cash': 'COD कैश',
    'online_pay': 'ऑनलाइन पेमेंट',
    'net_profit': 'शुद्ध लाभ',
    'share_report': 'रिपोर्ट शेयर',
    'share_live': 'लाइव लोकेशन शेयर करें',
    'appearance_voice': 'थीम, बबल, स्पीड और भाषा',
    'floating_bubble': 'फ्लोटिंग मिनी बबल',
    'voice_alerts': 'वॉइस माइलस्टोन अलर्ट',
    'voice_interval': 'वॉइस अलर्ट दूरी',
    'voice_select': 'गूगल वॉइस चुनें',
    'theme_title': 'ब्रांड नेवी / लाइट थीम',
    'accent_color': 'एक्सेंट कलर पैलेट',
    'app_lang': 'ऐप और मैप की भाषा',
    'data_updates': 'डेटा और ऐप अपडेट',
    'check_update': 'नया अपडेट चेक करें',
    'search_hint': 'मैप पर खोजें (जैसे: चाय, पंक्चर, स्टेशन)...',
    'all_in_maps': 'सभी मैप में देखें',
    'away_home': 'घर से दूरी',
    'go_home': 'घर जाएं',
    'share_app_title': 'ऐप शेयर करें',
    'copy_link': 'लिंक कॉपी',
    'share_via': 'शेयर करें',
  },
  'mr': {'name': 'मराठी'},
  'te': {'name': 'తెలుగు'},
  'ta': {'name': 'தமிழ்'},
  'gu': {'name': 'ગુજરાતી'},
  'kn': {'name': 'ಕನ್ನಡ'},
  'ml': {'name': 'മലയാളം'},
  'pa': {'name': 'ਪੰਜਾਬੀ'},
};

const List<Color> kAccentColors = [
  Color(0xFFFFD21F), // 0: Official Brand Golden Yellow (Default)
  Color(0xFFFF9700), // 1: Vibrant Orange
  Color(0xFF0284C7), // 2: Ocean Sky Blue
  Color(0xFF0D9488), // 3: Emerald Teal
  Color(0xFF16A34A), // 4: Forest Green
  Color(0xFFE11D48), // 5: Crimson Rose
  Color(0xFF7C3AED), // 6: Royal Amethyst
  Color(0xFF38BDF8), // 7: Electric Cyan
];

class JourneyTrackerApp extends StatefulWidget {
  const JourneyTrackerApp({super.key});

  @override
  State<JourneyTrackerApp> createState() => _JourneyTrackerAppState();
}

class _JourneyTrackerAppState extends State<JourneyTrackerApp> {
  ThemeMode _themeMode = ThemeMode.dark;
  int _colorIndex = 0;
  String _lang = 'en';
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTheme = prefs.getString('theme_mode_v2') ?? 'dark';
    int idx = prefs.getInt('accent_idx_v2') ?? 0;
    if (idx < 0 || idx >= kAccentColors.length) idx = 0;
    final hasActiveRide = prefs.getString('active_session_v2') != null;
if (hasActiveRide) _showSplash = false;
    setState(() {
      _themeMode = savedTheme == 'light' ? ThemeMode.light : ThemeMode.dark;
      _colorIndex = idx;
      _lang = prefs.getString('app_lang') ?? 'en';
    });
  }

  Future<void> _toggleTheme(Brightness currentBrightness) async {
    final prefs = await SharedPreferences.getInstance();
    final nextIsDark = currentBrightness == Brightness.light;
    setState(() => _themeMode = nextIsDark ? ThemeMode.dark : ThemeMode.light);
    await prefs.setString('theme_mode_v2', nextIsDark ? 'dark' : 'light');
  }

  Future<void> _setColor(int idx) async {
    final prefs = await SharedPreferences.getInstance();
    setState(() => _colorIndex = idx);
    await prefs.setInt('accent_idx_v2', idx);
  }

  Future<void> _resetToOfficialBrandTheme() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _themeMode = ThemeMode.dark;
      _colorIndex = 0;
    });
    await prefs.setString('theme_mode_v2', 'dark');
    await prefs.setInt('accent_idx_v2', 0);
  }

  Future<void> _setLang(String code) async {
    final prefs = await SharedPreferences.getInstance();
    setState(() => _lang = code);
    await prefs.setString('app_lang', code);
  }

  @override
  Widget build(BuildContext context) {
    final accent = kAccentColors[_colorIndex];
    final Color onAccent = accent.computeLuminance() > 0.45
        ? kBrandMidnightNavy
        : kBrandPureWhite;

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Journey Tracker',
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(
          seedColor: accent,
          primary: accent,
          onPrimary: onAccent,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF1F5F9),
        cardColor: Colors.white,
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.dark(
          primary: accent,
          onPrimary: onAccent,
          secondary: accent,
          surface: kBrandDeepRoyalBlue,
          onSurface: kBrandPureWhite,
          outline: kBrandNavBlue,
        ),
        scaffoldBackgroundColor: kBrandMidnightNavy,
        cardColor: kBrandDeepRoyalBlue,
        dividerColor: kBrandNavBlue,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          foregroundColor: kBrandPureWhite,
          elevation: 0,
        ),
      ),
      home: _showSplash
          ? AnimatedSplashScreen(
              accentColor: accent,
              onFinished: () {
                if (mounted) setState(() => _showSplash = false);
              },
            )
          : MainShell(
              accentColor: accent,
              colorIndex: _colorIndex,
              lang: _lang,
              themeMode: _themeMode,
              onToggleTheme: _toggleTheme,
              onSelectColor: _setColor,
              onResetBrandTheme: _resetToOfficialBrandTheme,
              onSelectLang: _setLang,
            ),
    );
  }
}

class AnimatedSplashScreen extends StatefulWidget {
  final Color accentColor;
  final VoidCallback onFinished;

  const AnimatedSplashScreen({
    super.key,
    required this.accentColor,
    required this.onFinished,
  });

  @override
  State<AnimatedSplashScreen> createState() => _AnimatedSplashScreenState();
}

class _AnimatedSplashScreenState extends State<AnimatedSplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _entryCtrl;
  late AnimationController _pulseCtrl;
  late Animation<double> _scaleAnim;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;
  Timer? _doneTimer;

  @override
  void initState() {
    super.initState();
    _entryCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);

    _scaleAnim = CurvedAnimation(
      parent: _entryCtrl,
      curve: Curves.easeOutBack,
    );
    _fadeAnim = CurvedAnimation(
      parent: _entryCtrl,
      curve: Curves.easeIn,
    );
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _entryCtrl,
      curve: Curves.easeOutCubic,
    ));

    _entryCtrl.forward();

    _doneTimer = Timer(const Duration(milliseconds: 6500), () {
      if (mounted) widget.onFinished();
    });
  }

  @override
  void dispose() {
    _doneTimer?.cancel();
    _entryCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBrandMidnightNavy,
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.15),
            radius: 1.15,
            colors: [
              kBrandDeepRoyalBlue,
              kBrandMidnightNavy,
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Spacer(flex: 3),
              AnimatedBuilder(
                animation: _pulseCtrl,
                builder: (_, child) {
                  final glowSpread = 8.0 + (_pulseCtrl.value * 16.0);
                  return ScaleTransition(
                    scale: _scaleAnim,
                    child: Container(
                      width: 156,
                      height: 156,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: kBrandMidnightNavy,
                        border: Border.all(
                          color: widget.accentColor,
                          width: 3,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: widget.accentColor.withOpacity(0.35),
                            blurRadius: 26 + glowSpread,
                            spreadRadius: glowSpread * 0.35,
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          'app_icon.png',
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Icon(
                            Icons.navigation_rounded,
                            size: 76,
                            color: widget.accentColor,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 28),

              FadeTransition(
                opacity: _fadeAnim,
                child: SlideTransition(
                  position: _slideAnim,
                  child: Column(
                    children: [
                      const Text(
                        'Journey',
                        style: TextStyle(
                          fontSize: 36,
                          fontWeight: FontWeight.w900,
                          color: kBrandPureWhite,
                          letterSpacing: 1.2,
                          height: 1.05,
                        ),
                      ),
                      ShaderMask(
                        shaderCallback: (bounds) => const LinearGradient(
                          colors: [
                            kBrandGoldenYellow,
                            kBrandMidGold,
                            kBrandVibrantOrange,
                          ],
                        ).createShader(bounds),
                        child: const Text(
                          'Tracker',
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            color: kBrandPureWhite,
                            letterSpacing: 1.8,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'SMART RIDER GPS & ROUTE ANALYTICS',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: kBrandIceBlue,
                          letterSpacing: 1.6,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(flex: 2),

              FadeTransition(
                opacity: _fadeAnim,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 64),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      backgroundColor: kBrandNavBlue,
                      valueColor:
                          AlwaysStoppedAnimation<Color>(widget.accentColor),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                kAppVersion,
                style: TextStyle(
                  fontSize: 11.5,
                  color: kBrandInactiveNav,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 24),
              const SizedBox(height: 6),
const Text(
  'Developed by Riju De',
  style: TextStyle(
    fontSize: 12,
    color: kBrandGoldenYellow,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.8,
  ),
),
            ],
          ),
        ),
      ),
    );
  }
}

class MainShell extends StatefulWidget {
  final Color accentColor;
  final int colorIndex;
  final String lang;
  final ThemeMode themeMode;
  final Function(Brightness) onToggleTheme;
  final Function(int) onSelectColor;
  final VoidCallback onResetBrandTheme;
  final Function(String) onSelectLang;

  const MainShell({
    super.key,
    required this.accentColor,
    required this.colorIndex,
    required this.lang,
    required this.themeMode,
    required this.onToggleTheme,
    required this.onSelectColor,
    required this.onResetBrandTheme,
    required this.onSelectLang,
  });

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  static const String _dbKey = 'trips_db_v3';
  static const String _activeKey = 'active_session_v2';
  static const String _parkingKey = 'parking_db_v1';
  static const String _profileKey = 'rider_profile_v4';
  static const String _earningsKey = 'rider_earnings_v1';

  int _navIndex = 0;

  List<TripData> _trips = [];
  List<TripData> _parkingSpots = [];
  List<TripData> _earnings = [];
  TripData _profile = {
    'name': '',
    'phone': '',
    'vehicleType': 'Bike',
    'vehicleNo': '',
    'bloodGroup': 'O+',
    'emergencyPhone': '',
    'dailyGoalKm': 50.0,
    'mileageKm': 45.0,
    'fuelOrChargeCost': 105.0,
    'serviceIntervalKm': 2000.0,
    'lastServiceKm': 0.0,
    'speedLimitKmh': 60.0,
    'homeLat': null,
    'homeLng': null,
    'homeLabel': '',
    'photoBase64': '',
  };

  bool _isEditingProfile = true;
  bool _bubbleEnabled = true;
  bool _voiceAlertsEnabled = true;
  double _voiceIntervalKm = 1.0;
  double _lastSpokenMilestoneKm = 0.0;
  String _selectedVoiceName = '';
  List<TripData> _availableVoices = [];

  // Battery Saver GPS Mode
  final Battery _battery = Battery();
  bool _batterySaverMode = false;
  bool _batteryPromptShown = false;

  // Customer Delivery Stop Pins during ride
  List _customerStops = [];

  double _currentSpeedKmh = 0.0;
  double _maxSpeedKmh = 0.0;
  DateTime? _lastOverspeedAlert;

  String _weatherText = '';
  String _weatherLocationName = '';
  int _rainProbPct = 0;
  bool _weatherLoading = false;

  double? _awayFromHomeRoadKm;
  DateTime? _lastHomeDistCalc;
  bool _goingHomeLoading = false;

  // ---- Real-time distance-to-home engine (route snapping) ----
  List<LatLng> _homeRoutePts = [];
  List<double> _homeRouteCum = [];
  double _homeRouteTotalM = 0.0;
  double _homeRouteDurationS = 0.0;
  int _homeRouteSeg = 0;
  String _homeRouteProfile = '';
  double _homeRouteHomeLat = 0.0;
  double _homeRouteHomeLng = 0.0;
  bool _homeRouteFetching = false;
  DateTime? _homeRouteFetchedAt;
  int _homeOffRouteHits = 0;
  double _homeRoadFactor = 1.3; // typical road / straight-line ratio until the real route arrives
  bool _homeDistIsEstimate = true; // true = straight-line estimate, false = real road route
  int? _homeEtaMin;
  double? _homeLastFixLat;
  double? _homeLastFixLng;
  bool _appInForeground = true;
  DateTime? _lastRealFixAt;
  StreamSubscription<Position>? _homeWatchSub;
  double? _prevHomeRoadM;

  // ---- Live location sharing (link based, any app) ----
  static const String _liveShareKey = 'live_share_v1';
  String? _liveShareId;
  DateTime? _liveShareUntil;
  bool _liveShareAlways = false;
  Timer? _liveShareTimer;
  DateTime? _liveShareLastPushAt;
  double? _liveShareLastLat;
  double? _liveShareLastLng;
  bool _liveSharePushing = false;

  String _filter = 'daily';

  bool _isTracking = false;
  bool _isMarkingParking = false;
  DateTime? _startTime;
  double _totalKm = 0.0;
  double? _lastLat;
  double? _lastLng;
  DateTime? _lastMoveTime;
  DateTime? _lastGpsPing;
  bool _stopRecordedAtLast = false;
  List _routePoints = [];
  List _stops = [];
  List _tripParkings = [];
  int _elapsedSec = 0;
  String _statusMsg = '';
  bool _gpsDialogOpen = false;

  final ValueNotifier<TripData> _liveNotifier = ValueNotifier<TripData>({});
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  final FlutterTts _tts = FlutterTts();

  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _vehicleNoCtrl = TextEditingController();
  final TextEditingController _emergencyCtrl = TextEditingController();
  final TextEditingController _goalKmCtrl = TextEditingController(text: '50');
  final TextEditingController _mileageCtrl = TextEditingController(text: '45');
  final TextEditingController _fuelCostCtrl =
      TextEditingController(text: '105');
  final TextEditingController _serviceKmCtrl =
      TextEditingController(text: '2000');
  final TextEditingController _speedLimitCtrl =
      TextEditingController(text: '60');
  final TextEditingController _homeLabelCtrl =
      TextEditingController(text: 'My Room / Home');

  StreamSubscription<Position>? _posSub;
  StreamSubscription<ServiceStatus>? _gpsSub;
  Timer? _timer;

  String t(String key) =>
      kTranslations[widget.lang]?[key] ?? kTranslations['en']![key] ?? key;

  Color _btnFg(Color bg) =>
      bg.computeLuminance() > 0.45 ? kBrandMidnightNavy : kBrandPureWhite;

  Color get _effectiveBubbleBg => kBrandDeepRoyalBlue;
  Color get _effectiveBubbleAccent => widget.accentColor;

  double get _calculatedCostPerKm {
    final String vType = (_profile['vehicleType'] ?? 'Bike').toString();
    if (isNonFuelCycle(vType)) return 0.0;
    final double mileage =
        (_profile['mileageKm'] as num?)?.toDouble() ?? 45.0;
    final double cost =
        (_profile['fuelOrChargeCost'] as num?)?.toDouble() ?? 105.0;
    if (mileage <= 0) return 0.0;
    return cost / mileage;
  }

  double get _speedLimitKmh =>
      (_profile['speedLimitKmh'] as num?)?.toDouble() ?? 60.0;

  double get _avgSpeedKmh {
    if (_elapsedSec <= 0 || _totalKm <= 0) return 0.0;
    return _totalKm / (_elapsedSec / 3600.0);
  }

  bool get _hasSavedHome =>
      _profile['homeLat'] != null && _profile['homeLng'] != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initNotificationsAndTts();
    _loadAllDataWithBackupRestore();
    _listenToGpsStatus();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _checkAndResumeActiveSession();
      await _checkGpsEnabledPrompt();
      _resumeLiveShareIfAny();
      _refreshWeatherAndHomeDistance(forceNewGps: true);
      _startHomeWatch();
      _checkForAppUpdate();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _posSub?.cancel();
    _gpsSub?.cancel();
    _homeWatchSub?.cancel();
    _liveShareTimer?.cancel();
    _timer?.cancel();
    _liveNotifier.dispose();
    _tts.stop();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _vehicleNoCtrl.dispose();
    _emergencyCtrl.dispose();
    _goalKmCtrl.dispose();
    _mileageCtrl.dispose();
    _fuelCostCtrl.dispose();
    _serviceKmCtrl.dispose();
    _speedLimitCtrl.dispose();
    _homeLabelCtrl.dispose();
    super.dispose();
  }

  String _colorToHex(Color c) {
    return '#${c.value.toRadixString(16).substring(2).toUpperCase()}';
  }

  Future<void> _showOrUpdateFloatingBubble() async {
    // Bubble stays on screen for the whole ride (also while this app is open)
    // until the rider drags it to the X, or the ride is finished.
    if (!_bubbleEnabled || !_isTracking) return;
    try {
      final bool hasPerm =
          await _bubbleChannel.invokeMethod('hasOverlayPermission') ?? false;
      if (hasPerm) {
        final String homeStr = _hasSavedHome
            ? 'Home: ${_awayFromHomeRoadKm != null ? _fmtHomeDist(_awayFromHomeRoadKm!, upper: true, approx: _homeDistIsEstimate) : '...'}'
            : 'Active Ride';
        await _bubbleChannel.invokeMethod('showBubble', {
          'homeText': homeStr,
          'kmVal': _totalKm.toStringAsFixed(2),
          'speedText': '${_currentSpeedKmh.round()} km/h',
          'bgColor': _colorToHex(_effectiveBubbleBg),
          'accentColor': _colorToHex(_effectiveBubbleAccent),
        });
      }
    } catch (_) {}
  }

  Future<void> _hideFloatingBubble() async {
    try {
      await _bubbleChannel.invokeMethod('hideBubble');
    } catch (_) {}
  }

  Future<void> _resetBubbleDismissState() async {
    try {
      await _bubbleChannel.invokeMethod('resetBubbleDismiss');
    } catch (_) {}
  }

  Future<void> _ensureOverlayPermissionPrompt() async {
    if (!_bubbleEnabled || !mounted) return;
    try {
      final bool hasPerm =
          await _bubbleChannel.invokeMethod('hasOverlayPermission') ?? false;
      if (!hasPerm && mounted) {
        final ask = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Floating Mini Bubble'),
            content: const Text(
                'Enable "Display over other apps" to see a floating round KM, Home distance & Speed bubble when minimized (drag to X to hide anytime).'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Skip')),
              ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Enable Bubble')),
            ],
          ),
        );
        if (ask == true) {
          await _bubbleChannel.invokeMethod('requestOverlayPermission');
        }
      }
    } catch (_) {}
  }

  // Check Battery Level (< 20%) and show smart Battery Saver popup with drawbacks
  Future<void> _checkBatteryLevelForSaver() async {
    if (!_isTracking || _batterySaverMode || _batteryPromptShown) return;
    try {
      final int level = await _battery.batteryLevel;
      if (level <= 20 && mounted) {
        _batteryPromptShown = true;
        final bool? enableSaver = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.battery_alert_rounded,
                    color: Colors.redAccent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Low Battery ($level%)',
                      style: const TextStyle(fontSize: 17)),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Your battery is below 20%. Would you like to enable Battery Saver GPS Mode?',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.orange.withOpacity(0.4)),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('What changes if you turn it ON:',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: kBrandVibrantOrange)),
                      SizedBox(height: 6),
                      Text('• GPS updates every 10s instead of 2s (saves ~40% battery).',
                          style: TextStyle(fontSize: 11.5)),
                      SizedBox(height: 3),
                      Text('• Sharp street turns may look slightly straighter on map.',
                          style: TextStyle(fontSize: 11.5)),
                      SizedBox(height: 3),
                      Text('• All trips, earnings & pins will still save normally.',
                          style: TextStyle(fontSize: 11.5)),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Keep Normal'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: widget.accentColor,
                  foregroundColor: _btnFg(widget.accentColor),
                ),
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.battery_saver_rounded, size: 18),
                label: const Text('Turn On Saver',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        );

        if (enableSaver == true) {
          setState(() {
            _batterySaverMode = true;
            _statusMsg = 'Battery Saver GPS Mode Active';
          });
          await _restartPositionStreamWithCurrentMode();
        }
      }
    } catch (_) {}
  }

  Future<void> _refreshWeatherAndHomeDistance(
      {bool forceNewGps = false}) async {
    if (mounted) setState(() => _weatherLoading = true);

    double? lat;
    double? lng;
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 7),
        ),
      );
      lat = pos.latitude;
      lng = pos.longitude;
    } catch (_) {
      lat = _lastLat;
      lng = _lastLng;
    }

    if (lat == null || lng == null) {
      if (mounted) setState(() => _weatherLoading = false);
      return;
    }

    await Future.wait([
      _fetchWeatherData(lat, lng),
      _fetchWeatherPlaceName(lat, lng),
    ]);

    if (mounted) setState(() => _weatherLoading = false);

    if (_hasSavedHome) {
      await _updateShortestRoadDistanceToHome(lat, lng, forceFetch: true);
    }
  }

  Future<void> _fetchWeatherData(double lat, double lng) async {
    try {
      final uri = Uri.parse(
          'https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lng&current=temperature_2m,weather_code&hourly=precipitation_probability&forecast_days=1');
      final client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 6);
      final req = await client.getUrl(uri);
      final res = await req.close().timeout(const Duration(seconds: 7));
      if (res.statusCode == 200) {
        final body = await res.transform(utf8.decoder).join();
        final TripData data = jsonDecode(body);
        final current = (data['current'] as TripData?) ?? {};
        final double temp =
            (current['temperature_2m'] as num?)?.toDouble() ?? 0.0;
        final int wCode = (current['weather_code'] as num?)?.toInt() ?? 0;

        int maxRainNextHours = 0;
        final hourly = (data['hourly'] as TripData?) ?? {};
        if (hourly['precipitation_probability'] is List) {
          final List probs = hourly['precipitation_probability'] as List;
          final int curHour = DateTime.now().hour;
          for (int h = curHour; h < math.min(probs.length, curHour + 5); h++) {
            final int p = (probs[h] as num?)?.toInt() ?? 0;
            if (p > maxRainNextHours) maxRainNextHours = p;
          }
        }

        final String desc = _weatherCodeToLabel(wCode);
        if (mounted) {
          setState(() {
            _weatherText = '${temp.round()}°C • $desc';
            _rainProbPct = maxRainNextHours;
          });
        }
      }
      client.close();
    } catch (_) {}
  }

  Future<void> _fetchWeatherPlaceName(double lat, double lng) async {
    try {
      final uri = Uri.parse(
          'https://nominatim.openstreetmap.org/reverse?format=json&lat=$lat&lon=$lng&zoom=14');
      final client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 6);
      final req = await client.getUrl(uri);
      req.headers.set('User-Agent', 'JourneyTrackerApp/$kCurrentVersion');
      final res = await req.close().timeout(const Duration(seconds: 7));
      if (res.statusCode == 200) {
        final body = await res.transform(utf8.decoder).join();
        final TripData data = jsonDecode(body);
        final addr = (data['address'] as TripData?) ?? {};
        final area = addr['suburb'] ??
            addr['neighbourhood'] ??
            addr['village'] ??
            addr['town'] ??
            addr['city_district'] ??
            '';
        final city =
            addr['city'] ?? addr['state_district'] ?? addr['county'] ?? '';
        final parts = [area, city]
            .where((e) => e.toString().trim().isNotEmpty)
            .toSet()
            .toList();
        if (mounted && parts.isNotEmpty) {
          setState(() => _weatherLocationName = parts.join(', '));
        }
      }
      client.close();
    } catch (_) {}
  }

  String _weatherCodeToLabel(int code) {
    if (code == 0) return 'Clear Sky';
    if (code <= 3) return 'Partly Cloudy';
    if (code == 45 || code == 48) return 'Foggy';
    if (code >= 51 && code <= 67) return 'Rain / Drizzle';
    if (code >= 71 && code <= 77) return 'Snow';
    if (code >= 80 && code <= 82) return 'Rain Showers';
    if (code >= 95) return 'Thunderstorm';
    return 'Fair Weather';
  }

  // ======================================================================
  //  REAL-TIME DISTANCE TO HOME
  //  1) One OSRM route (vehicle-aware: car / bike / foot) is downloaded.
  //  2) On EVERY GPS fix the rider's position is snapped onto that route and
  //     the remaining distance along the road is recalculated instantly
  //     (no network needed).  Home card + floating bubble update together.
  //  3) If the rider leaves the route a fresh route is fetched automatically.
  // ======================================================================
  // Distance to Home is ALWAYS calculated like a two-wheeler trip (car roads
  // are the closest free routing data for a bike), whatever vehicle is chosen
  // in the profile - the same way the Go Home button opens Google Maps.
  String _currentRoutingProfile() => 'car';

  // approx = true -> "~" in front (still a straight-line estimate, route not loaded yet)
  String _fmtHomeDist(double km, {bool upper = false, bool approx = false}) {
    final String p = approx ? '~' : '';
    if (km < 1.0) return '$p${(km * 1000).round()} m';
    return '$p${km.toStringAsFixed(2)} ${upper ? 'KM' : 'km'}';
  }

  String _fmtEta(int min) {
    if (min >= 60) return '${min ~/ 60}h ${min % 60}m';
    return '$min min';
  }

  void _invalidateHomeRoute() {
    _homeRoutePts = [];
    _homeRouteCum = [];
    _homeRouteTotalM = 0.0;
    _homeRouteDurationS = 0.0;
    _homeRouteSeg = 0;
    _homeOffRouteHits = 0;
  }

  // Vehicle changed in the profile -> drop the old route (car / bike / foot)
  // and recalculate the distance to home for the new vehicle right away.
  void _onVehicleChanged() {
    if (_homeRoutePts.isNotEmpty &&
        _homeRouteProfile == _currentRoutingProfile()) {
      return;
    }
    _invalidateHomeRoute();
    _homeRouteFetchedAt = null;
    final double? la = _homeLastFixLat ?? _lastLat;
    final double? ln = _homeLastFixLng ?? _lastLng;
    if (la != null && ln != null) {
      _updateHomeDistanceLive(la, ln);
    } else {
      _refreshHomeDistanceOnce();
    }
  }

  Future<TripData?> _httpGetJson(String url, {int timeoutSec = 8}) async {
    final client = HttpClient();
    try {
      client.connectionTimeout = Duration(seconds: timeoutSec);
      final req = await client.getUrl(Uri.parse(url));
      req.headers.set('User-Agent', 'JourneyTrackerApp/$kCurrentVersion');
      final res = await req.close().timeout(Duration(seconds: timeoutSec));
      if (res.statusCode != 200) return null;
      final body = await res
          .transform(utf8.decoder)
          .join()
          .timeout(Duration(seconds: timeoutSec));
      final dynamic decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
      return null;
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  _RouteSnap _snapToHomeRoute(double lat, double lng) {
    final List<LatLng> pts = _homeRoutePts;
    final int n = pts.length;
    const double mPerDegLat = 111320.0;
    final double mPerDegLng = 111320.0 * math.cos(lat * math.pi / 180.0);

    double bestOff = double.infinity;
    int bestSeg = 0;
    double bestT = 0.0;

    void scan(int from, int to) {
      for (int i = from; i < to; i++) {
        final double ax = (pts[i].longitude - lng) * mPerDegLng;
        final double ay = (pts[i].latitude - lat) * mPerDegLat;
        final double bx = (pts[i + 1].longitude - lng) * mPerDegLng;
        final double by = (pts[i + 1].latitude - lat) * mPerDegLat;
        final double dx = bx - ax;
        final double dy = by - ay;
        final double len2 = dx * dx + dy * dy;
        double t = 0.0;
        if (len2 > 0.0) {
          t = -(ax * dx + ay * dy) / len2;
          if (t < 0.0) t = 0.0;
          if (t > 1.0) t = 1.0;
        }
        final double px = ax + dx * t;
        final double py = ay + dy * t;
        final double d = math.sqrt(px * px + py * py);
        if (d < bestOff) {
          bestOff = d;
          bestSeg = i;
          bestT = t;
        }
      }
    }

    // Cheap search around the last known position, full scan only if lost
    final int winFrom = math.max(0, _homeRouteSeg - 20);
    final int winTo = math.min(n - 1, _homeRouteSeg + 150);
    scan(winFrom, winTo);
    if (bestOff > 60.0) scan(0, n - 1);

    final double segLen = _homeRouteCum[bestSeg + 1] - _homeRouteCum[bestSeg];
    final double along = _homeRouteCum[bestSeg] + bestT * segLen;
    final double remaining = math.max(0.0, _homeRouteTotalM - along);
    _homeRouteSeg = bestSeg;
    return _RouteSnap(remaining, bestOff, bestSeg);
  }

  // Instant, offline. Call on every GPS fix.
  void _updateHomeDistanceLive(double curLat, double curLng) {
    if (!_hasSavedHome) return;
    _homeLastFixLat = curLat;
    _homeLastFixLng = curLng;

    final double hLat = (_profile['homeLat'] as num).toDouble();
    final double hLng = (_profile['homeLng'] as num).toDouble();
    final double straightM = _haversineM(curLat, curLng, hLat, hLng);
    final String profile = _currentRoutingProfile();

    // Route belongs to another home pin or another vehicle -> drop it
    if (_homeRoutePts.isNotEmpty &&
        (profile != _homeRouteProfile ||
            (hLat - _homeRouteHomeLat).abs() > 0.000001 ||
            (hLng - _homeRouteHomeLng).abs() > 0.000001)) {
      _invalidateHomeRoute();
    }

    double roadM;
    int? etaMin;
    bool needFetch = false;
    bool estimate = false;

    if (_homeRoutePts.length >= 2) {
      final _RouteSnap snap = _snapToHomeRoute(curLat, curLng);
      if (snap.offRouteM <= 70.0) {
        _homeOffRouteHits = 0;
        roadM = snap.remainingM + snap.offRouteM;
      } else {
        _homeOffRouteHits++;
        if (_homeOffRouteHits >= 2) needFetch = true;
        if (snap.offRouteM <= 250.0) {
          roadM = snap.remainingM + snap.offRouteM;
        } else {
          roadM = straightM * _homeRoadFactor;
          estimate = true;
        }
      }
      if (_homeRouteTotalM > 0.0 && _homeRouteDurationS > 0.0) {
        final double frac =
            (roadM / _homeRouteTotalM).clamp(0.0, 1.5).toDouble();
        etaMin = ((_homeRouteDurationS * frac) / 60.0).ceil();
      }
    } else {
      roadM = straightM * _homeRoadFactor;
      needFetch = true;
      estimate = true;
    }

    // Voice alert once when the rider gets within 150 m of home
    if (_isTracking &&
        _prevHomeRoadM != null &&
        _prevHomeRoadM! > 150.0 &&
        roadM <= 150.0) {
      _speakVoice(_voicePhraseNearHome());
    }
    _prevHomeRoadM = roadM;

    if (needFetch) _fetchHomeRoute(curLat, curLng);

    final double newKm = roadM / 1000.0;
    final bool changed = _awayFromHomeRoadKm == null ||
        (_awayFromHomeRoadKm! - newKm).abs() >= 0.003 ||
        etaMin != _homeEtaMin ||
        estimate != _homeDistIsEstimate;
    if (!changed) return;

    _awayFromHomeRoadKm = newKm;
    _homeDistIsEstimate = estimate;
    _homeEtaMin = etaMin;
    _lastHomeDistCalc = DateTime.now();
    if (mounted) setState(() {});
    _showOrUpdateFloatingBubble();
  }

  Future<void> _fetchHomeRoute(double curLat, double curLng) async {
    if (!_hasSavedHome || _homeRouteFetching) return;
    final DateTime nowF = DateTime.now();
    if (_homeRouteFetchedAt != null &&
        nowF.difference(_homeRouteFetchedAt!).inSeconds < 5) {
      return;
    }
    _homeRouteFetching = true;
    _homeRouteFetchedAt = nowF;

    final double hLat = (_profile['homeLat'] as num).toDouble();
    final double hLng = (_profile['homeLng'] as num).toDouble();
    final String profile = _currentRoutingProfile();
    final String coords = '$curLng,$curLat;$hLng,$hLat';
    const String qs =
        'overview=full&geometries=geojson&alternatives=false&steps=false';

    try {
      // FOSSGIS runs separate car / bike / foot engines (the plain
      // router.project-osrm.org demo only knows "car" and silently answers
      // bike/foot requests with car routes).
      TripData? data = await _httpGetJson(
          'https://routing.openstreetmap.de/routed-$profile/route/v1/driving/$coords?$qs',
          timeoutSec: 9);
      List routes = (data?['routes'] as List?) ?? [];
      if (routes.isEmpty && profile == 'car') {
        data = await _httpGetJson(
            'https://router.project-osrm.org/route/v1/driving/$coords?$qs',
            timeoutSec: 9);
        routes = (data?['routes'] as List?) ?? [];
      }
      if (routes.isEmpty) return;

      // The recommended (primary) route - the same kind of route Google Maps
      // suggests. (Picking the "shortest" alternative gave numbers far below
      // what Google Maps shows for a two-wheeler.)
      final dynamic best = routes.first;

      final List coordList = best['geometry']['coordinates'] as List;
      final List<LatLng> pts = [];
      for (final c in coordList) {
        pts.add(LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()));
      }
      if (pts.length < 2) return;

      final List<double> cum = <double>[0.0];
      for (int i = 1; i < pts.length; i++) {
        cum.add(cum[i - 1] +
            _haversineM(pts[i - 1].latitude, pts[i - 1].longitude,
                pts[i].latitude, pts[i].longitude));
      }

      final double straight0 = _haversineM(curLat, curLng, hLat, hLng);
      _homeRoutePts = pts;
      _homeRouteCum = cum;
      _homeRouteTotalM = cum.last;
      _homeRouteDurationS = (best['duration'] as num?)?.toDouble() ?? 0.0;
      _homeRouteSeg = 0;
      _homeRouteProfile = profile;
      _homeRouteHomeLat = hLat;
      _homeRouteHomeLng = hLng;
      _homeOffRouteHits = 0;
      if (straight0 > 50.0) {
        _homeRoadFactor = (cum.last / straight0).clamp(1.0, 3.0).toDouble();
      }

      _updateHomeDistanceLive(
          _homeLastFixLat ?? curLat, _homeLastFixLng ?? curLng);
    } catch (_) {
    } finally {
      _homeRouteFetching = false;
    }
  }

  // Kept for existing callers (weather refresh, Go Home button)
  Future<void> _updateShortestRoadDistanceToHome(double curLat, double curLng,
      {bool forceFetch = false}) async {
    if (!_hasSavedHome) return;
    if (forceFetch) {
      _homeRouteFetchedAt = null;
      await _fetchHomeRoute(curLat, curLng);
    }
    _updateHomeDistanceLive(curLat, curLng);
  }

  // Light GPS watcher: keeps the Home card live while the app is open and no
  // journey is running (the journey stream feeds the engine otherwise).
  Future<void> _startHomeWatch() async {
    if (_isTracking || !_hasSavedHome || _homeWatchSub != null) return;
    try {
      final LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return;
      }
      if (!await Geolocator.isLocationServiceEnabled()) return;
      if (_homeWatchSub != null || _isTracking) return;
      _homeWatchSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 12,
        ),
      ).listen((Position p) {
        if (_isTracking || p.accuracy > 60.0) return;
        _updateHomeDistanceLive(p.latitude, p.longitude);
      }, onError: (_) {});
      _refreshHomeDistanceOnce();
    } catch (_) {}
  }

  Future<void> _stopHomeWatch() async {
    final sub = _homeWatchSub;
    _homeWatchSub = null;
    await sub?.cancel();
  }

  Future<void> _refreshHomeDistanceOnce() async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      if (!_isTracking) _updateHomeDistanceLive(pos.latitude, pos.longitude);
    } catch (_) {}
  }

  // Go Home button: always locks fresh current GPS location as origin
  Future<void> _navigateToSavedHome() async {
    if (!_hasSavedHome) return;
    setState(() => _goingHomeLoading = true);

    double? curLat;
    double? curLng;
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 6),
        ),
      );
      curLat = pos.latitude;
      curLng = pos.longitude;
    } catch (_) {
      curLat = _homeLastFixLat ?? _lastLat;
      curLng = _homeLastFixLng ?? _lastLng;
    }

    if (mounted) setState(() => _goingHomeLoading = false);

    final double hLat = (_profile['homeLat'] as num).toDouble();
    final double hLng = (_profile['homeLng'] as num).toDouble();
    // Home is always opened as a two-wheeler trip. If a rider needs another
    // mode he simply changes it inside Google Maps.
    const String mode = 'two-wheeler';

    if (curLat != null && curLng != null) {
      await _updateShortestRoadDistanceToHome(curLat, curLng);
      await openGoogleMapsRoute(curLat, curLng, hLat, hLng, travelMode: mode);
    } else {
      await openGoogleMapsNav(hLat, hLng, travelMode: mode);
    }
  }

  Future<void> _openInteractiveHomePicker() async {
    if (!await _requestAllPermissions()) return;

    double initLat = (_profile['homeLat'] as num?)?.toDouble() ??
        _lastLat ??
        22.5726;
    double initLng = (_profile['homeLng'] as num?)?.toDouble() ??
        _lastLng ??
        88.3639;

    if (_profile['homeLat'] == null) {
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 6),
          ),
        );
        initLat = pos.latitude;
        initLng = pos.longitude;
      } catch (_) {}
    }

    if (!mounted) return;
    final LatLng? picked = await Navigator.push<LatLng>(
      context,
      MaterialPageRoute(
        builder: (_) => _HomeMapPickerScreen(
          initialPos: LatLng(initLat, initLng),
          accentColor: widget.accentColor,
          langCode: widget.lang,
        ),
      ),
    );

    if (picked != null) {
      setState(() {
        _profile['homeLat'] = picked.latitude;
        _profile['homeLng'] = picked.longitude;
        _profile['homeLabel'] = _homeLabelCtrl.text.trim().isEmpty
            ? 'My Room / Home'
            : _homeLabelCtrl.text.trim();
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_profileKey, jsonEncode(_profile));
      await _writeDeviceBackup();
      _invalidateHomeRoute();
      await _refreshWeatherAndHomeDistance(forceNewGps: true);
      _startHomeWatch();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Home / Room pin location saved successfully!')),
        );
      }
    }
  }

  Future<void> _initNotificationsAndTts() async {
    const AndroidInitializationSettings androidInit =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const InitializationSettings initSettings =
        InitializationSettings(android: androidInit);
    await _notifications.initialize(initSettings);

    final prefs = await SharedPreferences.getInstance();
    _voiceAlertsEnabled = prefs.getBool('voice_alerts') ?? true;
    _voiceIntervalKm = prefs.getDouble('voice_interval_km') ?? 1.0;
    _selectedVoiceName = prefs.getString('voice_name') ?? '';
    _bubbleEnabled = prefs.getBool('bubble_enabled') ?? true;

    await _configureTtsForLanguage(widget.lang);

    await _updateTopStatusNotification(
      title: 'Journey Tracker Ready',
      body: 'Tap Start when you begin your ride',
      lockedOngoing: false,
    );
  }

  String _ttsLocaleForLang(String code) {
    switch (code) {
      case 'bn':
        return 'bn-IN';
      case 'hi':
        return 'hi-IN';
      case 'mr':
        return 'mr-IN';
      case 'te':
        return 'te-IN';
      case 'ta':
        return 'ta-IN';
      case 'gu':
        return 'gu-IN';
      case 'kn':
        return 'kn-IN';
      case 'ml':
        return 'ml-IN';
      case 'pa':
        return 'pa-IN';
      default:
        return 'en-IN';
    }
  }

  Future<void> _configureTtsForLanguage(String langCode) async {
    try {
      await _tts.setEngine('com.google.android.tts');
      final String targetLocale = _ttsLocaleForLang(langCode);
      await _tts.setLanguage(targetLocale);
      await _tts.setSpeechRate(0.52);
      await _tts.setPitch(1.0);
      await _tts.setVolume(1.0);

      final rawVoices = await _tts.getVoices;
      if (rawVoices is List) {
        final filtered = <TripData>[];
        for (final v in rawVoices) {
          if (v is Map) {
            final loc = (v['locale'] ?? '').toString().toLowerCase();
            final name = (v['name'] ?? '').toString();
            if ((loc.contains('in') ||
                    loc.contains('bn') ||
                    loc.contains('hi') ||
                    loc.contains('en-us') ||
                    loc.contains('en-gb')) &&
                !name.contains('network')) {
              filtered.add({
                'name': name,
                'locale': (v['locale'] ?? '').toString(),
              });
            }
          }
        }
        if (mounted) {
          setState(() => _availableVoices = filtered.take(15).toList());
        }

        final langPrefix = targetLocale.split('-').first.toLowerCase();
        final matchingLangVoices = _availableVoices
            .where((v) =>
                v['locale'].toString().toLowerCase().startsWith(langPrefix))
            .toList();

        if (matchingLangVoices.isNotEmpty) {
          await _tts.setVoice({
            'name': matchingLangVoices.first['name'],
            'locale': matchingLangVoices.first['locale'],
          });
          if (mounted) {
            setState(() =>
                _selectedVoiceName = matchingLangVoices.first['name'].toString());
          }
        } else if (_selectedVoiceName.isNotEmpty) {
          final match = _availableVoices
              .where((e) => e['name'] == _selectedVoiceName)
              .toList();
          if (match.isNotEmpty) {
            await _tts.setVoice({
              'name': match.first['name'],
              'locale': match.first['locale'],
            });
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _updateTopStatusNotification({
    required String title,
    required String body,
    required bool lockedOngoing,
  }) async {
    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'journey_status_channel',
      'App Running Status',
      channelDescription: 'Status notification for Journey Tracker',
      importance: Importance.low,
      priority: Priority.low,
      ongoing: lockedOngoing,
      autoCancel: !lockedOngoing,
      showWhen: false,
    );
    final NotificationDetails details =
        NotificationDetails(android: androidDetails);
    try {
      await _notifications.show(101, title, body, details);
    } catch (_) {}
  }

  Future<void> _speakVoice(String text) async {
    if (!_voiceAlertsEnabled) return;
    try {
      await _tts.stop();
      await _tts.setLanguage(_ttsLocaleForLang(widget.lang));
      await _tts.setSpeechRate(0.52);
      await _tts.setPitch(1.0);
      await _tts.speak(text);
    } catch (_) {}
  }

  String _voicePhraseStart() {
    if (widget.lang == 'bn') return 'যাত্রা শুরু হয়েছে। সাবধানে গাড়ি চালান।';
    if (widget.lang == 'hi') return 'यात्रा शुरू हो गई है। सुरक्षित ड्राइव करें।';
    return 'Journey started. Drive safely.';
  }

  String _voicePhraseMilestone(String kmStr) {
    if (widget.lang == 'bn') return '$kmStr কিলোমিটার দূরত্ব সম্পূর্ণ হয়েছে।';
    if (widget.lang == 'hi') return '$kmStr किलोमीटर की दूरी पूरी हो गई है।';
    return 'Distance covered: $kmStr kilometers.';
  }

  String _voicePhraseOverspeed(int spd) {
    if (widget.lang == 'bn') {
      return 'ওভার স্পিড সতর্কতা! আপনার গতি ঘণ্টায় $spd কিলোমিটার।';
    }
    if (widget.lang == 'hi') {
      return 'ओवर स्पीड चेतावनी! आपकी गति $spd किलोमीटर प्रति घंटा है।';
    }
    return 'Over speed warning! You are riding at $spd kilometers per hour.';
  }

  String _voicePhraseNearHome() {
    if (widget.lang == 'bn') return 'আপনি বাড়ির কাছে পৌঁছে গেছেন।';
    if (widget.lang == 'hi') return 'आप घर के पास पहुँच गए हैं।';
    return 'You are almost home.';
  }

  String _voicePhraseParking() {
    if (widget.lang == 'bn') return 'পার্কিং লোকেশন সেভ করা হয়েছে।';
    if (widget.lang == 'hi') return 'पार्किंग लोकेशन सेव हो गई है।';
    return 'Parking location saved.';
  }

  String _voicePhraseCustomerPin() {
    if (widget.lang == 'bn') return 'কাস্টমার স্টপ পিন সেভ হয়েছে।';
    if (widget.lang == 'hi') return 'कस्टमर स्टॉप पिन सेव हो गई है।';
    return 'Customer delivery stop pinned.';
  }

  String _voicePhraseFinish(double km) {
    if (widget.lang == 'bn') {
      return 'যাত্রা শেষ হয়েছে। মোট দূরত্ব $km কিলোমিটার।';
    }
    if (widget.lang == 'hi') {
      return 'यात्रा समाप्त हो गई है। कुल दूरी $km किलोमीटर।';
    }
    return 'Journey completed. Total distance $km kilometers.';
  }

  void _syncProfileControllers() {
    _nameCtrl.text = (_profile['name'] ?? '').toString();
    _phoneCtrl.text = (_profile['phone'] ?? '').toString();
    _vehicleNoCtrl.text = (_profile['vehicleNo'] ?? '').toString();
    _emergencyCtrl.text = (_profile['emergencyPhone'] ?? '').toString();
    _goalKmCtrl.text = (_profile['dailyGoalKm'] ?? 50.0).toString();
    _mileageCtrl.text = (_profile['mileageKm'] ?? 45.0).toString();
    _fuelCostCtrl.text = (_profile['fuelOrChargeCost'] ?? 105.0).toString();
    _serviceKmCtrl.text = (_profile['serviceIntervalKm'] ?? 2000.0).toString();
    _speedLimitCtrl.text = (_profile['speedLimitKmh'] ?? 60.0).toString();
    _homeLabelCtrl.text =
        (_profile['homeLabel'] ?? 'My Room / Home').toString();
    if (!kVehicleOptions.contains(_profile['vehicleType'])) {
      _profile['vehicleType'] = 'Bike';
    }
    gActiveVehicleType = (_profile['vehicleType'] ?? 'Bike').toString();
    _isEditingProfile = (_profile['name'] ?? '').toString().trim().isEmpty;
  }

  bool _isNewerVersion(String latest, String current) {
    final lParts = latest.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final cParts = current.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    for (int i = 0; i < math.max(lParts.length, cParts.length); i++) {
      final l = i < lParts.length ? lParts[i] : 0;
      final c = i < cParts.length ? cParts[i] : 0;
      if (l > c) return true;
      if (l < c) return false;
    }
    return false;
  }

  Future<void> _checkForAppUpdate({bool manual = false}) async {
    try {
      final client = HttpClient();
      final req = await client.getUrl(Uri.parse(
          '$kVersionJsonUrl?t=${DateTime.now().millisecondsSinceEpoch}'));
      final res = await req.close();
      if (res.statusCode == 200) {
        final body = await res.transform(utf8.decoder).join();
        final TripData data = jsonDecode(body);
        final String latestVer =
            (data['latest_version'] ?? kCurrentVersion).toString();
        final String apkUrl = (data['apk_url'] ?? '').toString();
        final List features = (data['features'] as List?) ?? [];

        if (_isNewerVersion(latestVer, kCurrentVersion) && mounted) {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Row(
                children: [
                  Icon(Icons.system_update_rounded, color: widget.accentColor),
                  const SizedBox(width: 8),
                  Text('New Update v$latestVer'),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'A new version of Journey Tracker is available! What\'s new:',
                    style: TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 10),
                  ...features.map((f) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('• ',
                                style: TextStyle(fontWeight: FontWeight.bold)),
                            Expanded(
                                child: Text(f.toString(),
                                    style: const TextStyle(fontSize: 13))),
                          ],
                        ),
                      )),
                ],
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Later')),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: widget.accentColor,
                      foregroundColor: _btnFg(widget.accentColor)),
                  onPressed: () {
                    Navigator.pop(ctx);
                    if (apkUrl.isNotEmpty) openExternalLink(apkUrl);
                  },
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: const Text('Update Now'),
                ),
              ],
            ),
          );
        } else if (manual && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('You are already on the latest version!')),
          );
        }
      }
      client.close();
    } catch (_) {
      if (manual && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Could not check for updates. Check internet.')),
        );
      }
    }
  }

  Future<void> _writeDeviceBackup() async {
    try {
      final file = File(kBackupFilePath);
      final payload = jsonEncode({
        'trips': _trips,
        'parkings': _parkingSpots,
        'profile': _profile,
        'earnings': _earnings,
      });
      await file.writeAsString(payload);
    } catch (_) {}
  }

  Future<void> _deleteDeviceBackup() async {
    try {
      final file = File(kBackupFilePath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  Future<void> _loadAllDataWithBackupRestore() async {
    final prefs = await SharedPreferences.getInstance();
    final rawTrips = prefs.getString(_dbKey);
    final rawParks = prefs.getString(_parkingKey);
    final rawProf = prefs.getString(_profileKey);
    final rawEarn = prefs.getString(_earningsKey);

    if (rawTrips != null) {
      final List decoded = jsonDecode(rawTrips);
      _trips = decoded.map((e) => TripData.from(e)).toList();
    }
    if (rawParks != null) {
      final List decoded = jsonDecode(rawParks);
      _parkingSpots = decoded.map((e) => TripData.from(e)).toList();
    }
    if (rawProf != null) {
      _profile = TripData.from(jsonDecode(rawProf));
    }
    if (rawEarn != null) {
      final List decoded = jsonDecode(rawEarn);
      _earnings = decoded.map((e) => TripData.from(e)).toList();
    }

    if (_trips.isEmpty && _parkingSpots.isEmpty) {
      try {
        final file = File(kBackupFilePath);
        if (await file.exists()) {
          final content = await file.readAsString();
          final TripData backup = jsonDecode(content);
          if (backup['trips'] is List) {
            _trips = (backup['trips'] as List)
                .map((e) => TripData.from(e))
                .toList();
            await prefs.setString(_dbKey, jsonEncode(_trips));
          }
          if (backup['parkings'] is List) {
            _parkingSpots = (backup['parkings'] as List)
                .map((e) => TripData.from(e))
                .toList();
            await prefs.setString(_parkingKey, jsonEncode(_parkingSpots));
          }
          if (backup['profile'] is Map) {
            _profile = TripData.from(backup['profile']);
            await prefs.setString(_profileKey, jsonEncode(_profile));
          }
          if (backup['earnings'] is List) {
            _earnings = (backup['earnings'] as List)
                .map((e) => TripData.from(e))
                .toList();
            await prefs.setString(_earningsKey, jsonEncode(_earnings));
          }
        }
      } catch (_) {}
    }

    _syncProfileControllers();
    if (mounted) setState(() {});
    _startHomeWatch();
  }

  Future<void> _saveTrips() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dbKey, jsonEncode(_trips));
    await _writeDeviceBackup();
  }

  Future<void> _saveParkingSpots() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_parkingKey, jsonEncode(_parkingSpots));
    await _writeDeviceBackup();
  }

  Future<void> _saveEarnings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_earningsKey, jsonEncode(_earnings));
    await _writeDeviceBackup();
  }

  Future<void> _pickAndCropRiderPhoto(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final XFile? picked = await picker.pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 90,
      );
      if (picked == null || !mounted) return;
      final Uint8List rawBytes = await picked.readAsBytes();

      final Uint8List? croppedBytes = await showDialog<Uint8List>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _ImageCropDialog(
          imageBytes: rawBytes,
          accentColor: widget.accentColor,
        ),
      );

      if (croppedBytes != null) {
        setState(() {
          _profile['photoBase64'] = base64Encode(croppedBytes);
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not crop photo. Try again.')),
        );
      }
    }
  }

  Future<void> _saveProfile() async {
    final String name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your Rider Name first.')),
      );
      return;
    }

    final bool hasCustomPhoto =
        (_profile['photoBase64'] ?? '').toString().isNotEmpty;

    setState(() {
      _profile['name'] = name;
      _profile['phone'] = _phoneCtrl.text.trim();
      _profile['vehicleNo'] = _vehicleNoCtrl.text.trim().toUpperCase();
      _profile['emergencyPhone'] = _emergencyCtrl.text.trim();
      _profile['dailyGoalKm'] =
          double.tryParse(_goalKmCtrl.text.trim()) ?? 50.0;
      _profile['mileageKm'] =
          double.tryParse(_mileageCtrl.text.trim()) ?? 45.0;
      _profile['fuelOrChargeCost'] =
          double.tryParse(_fuelCostCtrl.text.trim()) ?? 105.0;
      _profile['serviceIntervalKm'] =
          double.tryParse(_serviceKmCtrl.text.trim()) ?? 2000.0;
      _profile['speedLimitKmh'] =
          double.tryParse(_speedLimitCtrl.text.trim()) ?? 60.0;
      _profile['homeLabel'] = _homeLabelCtrl.text.trim().isEmpty
          ? 'My Room / Home'
          : _homeLabelCtrl.text.trim();
      _isEditingProfile = false;
      gActiveVehicleType = (_profile['vehicleType'] ?? 'Bike').toString();
    });
    _onVehicleChanged();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_profileKey, jsonEncode(_profile));
    await _writeDeviceBackup();

    if (mounted) {
      FocusScope.of(context).unfocus();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(hasCustomPhoto
              ? 'Rider Profile saved!'
              : 'Profile saved with Default Rider Photo!'),
        ),
      );
    }
  }

  void _broadcastLive() {
    _liveNotifier.value = {
      'isTracking': _isTracking,
      'distanceKm': double.parse(_totalKm.toStringAsFixed(2)),
      'durationSec': _elapsedSec,
      'speedKmh': _currentSpeedKmh,
      'maxSpeedKmh': _maxSpeedKmh,
      'route': List.from(_routePoints),
      'stops': List.from(_stops),
      'parkings': List.from(_tripParkings),
      'customerStops': List.from(_customerStops),
    };
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _appInForeground = false;
      _stopHomeWatch();
      if (_isTracking && _bubbleEnabled) {
        _showOrUpdateFloatingBubble();
      }
    } else if (state == AppLifecycleState.resumed) {
      _appInForeground = true;
      // NOTE: the bubble is NOT hidden / reset here any more - it keeps
      // showing until the rider dismisses it or finishes the ride.
      _checkGpsEnabledPrompt();
      if (_isTracking) {
        _pollBackgroundPositionFallback();
        _showOrUpdateFloatingBubble();
      } else {
        _startHomeWatch();
      }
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
        content: const Text(
            'Please turn ON your phone Location (GPS) to track your journey accurately.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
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

  // Zero-Drift GPS Handler: Strictly ignores indoor cell/Wi-Fi drift when stationary
  void _handleIncomingPosition(Position pos) {
    if (!_isTracking) return;
    // Reject low-accuracy indoor/tower readings (> 25m) so sitting still never adds false KM.
    // Such a fix is never used for distance, but it can still tell us we have STOPPED.
    if (pos.accuracy > 25.0) {
      if (pos.speed < 0.5 && _currentSpeedKmh != 0.0) {
        setState(() => _currentSpeedKmh = 0.0);
        _showOrUpdateFloatingBubble();
      }
      return;
    }

    final now = DateTime.now();
    _lastGpsPing = now;
    _lastRealFixAt = now;

    // Walking is slower than the riding noise filter, so relax it for 'Walk'
    final bool isWalking = (_profile['vehicleType'] ?? '').toString() == 'Walk';
    final double minSpeedMs = isWalking ? 0.5 : 1.1;
    final double minStepM = isWalking ? 6.0 : 14.0;

    // Distance to Home is refreshed on EVERY accepted fix (even when standing)
    _updateHomeDistanceLive(pos.latitude, pos.longitude);

    // Speed filter: ignore noise below the minimum speed when stationary
    final double speedKmh = pos.speed >= minSpeedMs ? (pos.speed * 3.6) : 0.0;
    if (speedKmh != _currentSpeedKmh || speedKmh > _maxSpeedKmh) {
      setState(() {
        _currentSpeedKmh = speedKmh;
        if (speedKmh > _maxSpeedKmh) {
          _maxSpeedKmh = speedKmh;
        }
      });
      _showOrUpdateFloatingBubble();
    }

    if (speedKmh > _speedLimitKmh && _speedLimitKmh > 0) {
      if (_lastOverspeedAlert == null ||
          now.difference(_lastOverspeedAlert!).inSeconds >= 20) {
        _lastOverspeedAlert = now;
        _speakVoice(_voicePhraseOverspeed(speedKmh.round()));
      }
    }

    if (_lastLat != null && _lastLng != null) {
      final distMeters = Geolocator.distanceBetween(
        _lastLat!,
        _lastLng!,
        pos.latitude,
        pos.longitude,
      );

      if (distMeters > 5000) return;

      // Require BOTH genuine physical displacement (> accuracy radius + 14m) AND real movement speed
      final double driftBuffer = math.max(18.0, pos.accuracy * 1.2);
      final bool isGenuineMove =
          (pos.speed >= minSpeedMs && distMeters >= minStepM) ||
          (distMeters >= driftBuffer && pos.accuracy <= 15.0);

      if (isGenuineMove) {
        setState(() {
          _totalKm += (distMeters / 1000.0);
          _lastLat = pos.latitude;
          _lastLng = pos.longitude;
          _lastMoveTime = now;
          _stopRecordedAtLast = false;
          _routePoints.add([
            pos.latitude,
            pos.longitude,
            now.millisecondsSinceEpoch,
          ]);
          _statusMsg = 'GPS Locked (${pos.accuracy.round()}m)';
        });

        _showOrUpdateFloatingBubble();

        if (_totalKm >= _lastSpokenMilestoneKm + _voiceIntervalKm) {
          final int steps = (_totalKm / _voiceIntervalKm).floor();
          _lastSpokenMilestoneKm = steps * _voiceIntervalKm;
          final String distLabel = _lastSpokenMilestoneKm % 1 == 0
              ? _lastSpokenMilestoneKm.toInt().toString()
              : _lastSpokenMilestoneKm.toStringAsFixed(1);
          _speakVoice(_voicePhraseMilestone(distLabel));
        }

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
    } else if (pos.accuracy <= 20.0) {
      setState(() {
        _lastLat = pos.latitude;
        _lastLng = pos.longitude;
        _lastMoveTime = now;
        _routePoints.add([
          pos.latitude,
          pos.longitude,
          now.millisecondsSinceEpoch,
        ]);
        _statusMsg = 'GPS Locked (${pos.accuracy.round()}m)';
      });
      _saveActiveSession();
      _broadcastLive();
    }
  }

  Future<void> _pollBackgroundPositionFallback() async {
    if (!_isTracking) return;
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 6),
        ),
      );
      _onStreamPosition(pos);
    } catch (_) {}
  }

  // 1-Tap Customer Delivery Stop Pin Dialog
  Future<void> _showPinCustomerStopDialog() async {
    if (!await _requestAllPermissions()) return;
    final custNameCtrl = TextEditingController();
    final flatCtrl = TextEditingController();

    if (!mounted) return;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.person_pin_circle_rounded, color: widget.accentColor),
            const SizedBox(width: 8),
            const Text('Pin Customer Stop', style: TextStyle(fontSize: 16)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: custNameCtrl,
              decoration: const InputDecoration(
                labelText: 'Customer Name *',
                prefixIcon: Icon(Icons.person_outline_rounded),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: flatCtrl,
              decoration: const InputDecoration(
                labelText: 'Flat / House No. / Note',
                prefixIcon: Icon(Icons.apartment_rounded),
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: widget.accentColor,
              foregroundColor: _btnFg(widget.accentColor),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.pin_drop_rounded, size: 18),
            label: const Text('Save Pin',
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    final String cName = custNameCtrl.text.trim().isEmpty
        ? 'Customer Drop'
        : custNameCtrl.text.trim();
    final String flatNo = flatCtrl.text.trim();

    setState(() => _statusMsg = 'Locking GPS for customer pin...');
    try {
      final pos = await _getAccurateParkingPosition();
      final now = DateTime.now();
      final pinData = {
        'id': now.millisecondsSinceEpoch,
        'name': cName,
        'flat': flatNo,
        'lat': pos.latitude,
        'lng': pos.longitude,
        'time': DateFormat('hh:mm a').format(now),
      };
      setState(() {
        _customerStops.add(pinData);
        _statusMsg = 'Customer "$cName" pinned!';
      });
      await _saveActiveSession();
      _broadcastLive();
      _speakVoice(_voicePhraseCustomerPin());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  'Pinned: $cName${flatNo.isNotEmpty ? ' ($flatNo)' : ''}')),
        );
      }
    } catch (_) {
      setState(() => _statusMsg = 'Could not lock GPS for customer pin.');
    }
  }

  // ======================================================================
  //  SHARE LOCATION  (like WhatsApp: "current location" or "live location")
  //  Everything goes through the system share sheet, so it can be sent to
  //  WhatsApp, WhatsApp Business, Telegram, SMS, e-mail ... any app.
  //
  //  Live location = a private random link. The phone keeps uploading the
  //  position to your Supabase project and the link opens track.html
  //  (live map) in any browser. See LIVE_SHARE_SETUP.md.
  // ======================================================================
  bool get _liveShareActive => _liveShareId != null;

  String get _sbUrl => kLiveSupabaseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  bool get _liveShareConfigured =>
      _sbUrl.isNotEmpty && kLiveSupabaseKey.trim().isNotEmpty;

  // Entry point used by the share buttons (home screen + live map screen)
  Future<void> _shareLiveLocationNow() => _showShareLocationSheet();

  String _riderLine() {
    final String rName = (_profile['name'] ?? '').toString();
    if (rName.isEmpty) return '';
    final String vType = (_profile['vehicleType'] ?? 'Bike').toString();
    final String vNo = (_profile['vehicleNo'] ?? '').toString();
    return '👤 Rider: $rName ($vType${vNo.isNotEmpty ? ' • $vNo' : ''})\n';
  }

  Future<Position?> _quickPosition({int seconds = 8}) async {
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: seconds),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  String _liveShareRemainingText() {
    if (_liveShareAlways || _liveShareUntil == null) return 'until you stop it';
    final Duration left = _liveShareUntil!.difference(DateTime.now());
    if (left.inSeconds <= 0) return 'ending...';
    if (left.inMinutes >= 60) {
      return '${left.inHours}h ${left.inMinutes % 60}m left';
    }
    return '${math.max(1, left.inMinutes)} min left';
  }

  Future<void> _showShareLocationSheet() async {
    if (!mounted) return;
    bool pickingDuration = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final List<Widget> items = <Widget>[];

          if (pickingDuration) {
            items.add(ListTile(
              leading: const Icon(Icons.arrow_back_rounded),
              title: const Text('Share live location for...',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              onTap: () => setSheet(() => pickingDuration = false),
            ));
            for (final _LiveShareDuration d in kLiveShareDurations) {
              items.add(ListTile(
                leading: CircleAvatar(
                  backgroundColor: widget.accentColor.withOpacity(0.18),
                  child: Icon(
                      d.minutes == 0
                          ? Icons.all_inclusive_rounded
                          : Icons.timer_rounded,
                      color: widget.accentColor),
                ),
                title: Text(d.label,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                onTap: () {
                  Navigator.pop(ctx);
                  _startLiveShare(d.minutes);
                },
              ));
            }
          } else {
            if (_liveShareActive) {
              items.add(Container(
                margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.green.withOpacity(0.5)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.sensors_rounded,
                            color: Colors.green, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                              'Live location is ON • ${_liveShareRemainingText()}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    TextButton.icon(
                      onPressed: _openLiveLinkInBrowser,
                      icon: const Icon(Icons.open_in_new_rounded, size: 15),
                      label: const Text('Open tracking page (test)'),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _shareLiveLink();
                            },
                            icon: const Icon(Icons.share_rounded, size: 16),
                            label: const Text('Share link again'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red,
                                foregroundColor: Colors.white),
                            onPressed: () {
                              Navigator.pop(ctx);
                              _stopLiveShare();
                            },
                            icon: const Icon(Icons.stop_circle_rounded,
                                size: 16),
                            label: const Text('Stop'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ));
            }
            items.add(ListTile(
              leading: CircleAvatar(
                backgroundColor: widget.accentColor.withOpacity(0.18),
                child: Icon(Icons.my_location_rounded,
                    color: widget.accentColor),
              ),
              title: const Text('Share current location',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Send where you are right now (one time)'),
              onTap: () {
                Navigator.pop(ctx);
                _shareCurrentLocationOnly();
              },
            ));
            items.add(ListTile(
              leading: CircleAvatar(
                backgroundColor: widget.accentColor.withOpacity(0.18),
                child: Icon(Icons.share_location_rounded,
                    color: widget.accentColor),
              ),
              title: const Text('Share live location',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Others follow you on a live map link'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => setSheet(() => pickingDuration = true),
            ));
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 14, 8, 12),
              child: Column(mainAxisSize: MainAxisSize.min, children: items),
            ),
          );
        },
      ),
    );
  }

  // One-time snapshot: plain Google Maps link through the share sheet
  Future<void> _shareCurrentLocationOnly() async {
    if (!await _requestAllPermissions()) return;
    if (mounted) setState(() => _statusMsg = 'Getting current location...');
    final Position? pos = await _quickPosition();
    final double? lat = pos?.latitude ?? _homeLastFixLat ?? _lastLat;
    final double? lng = pos?.longitude ?? _homeLastFixLng ?? _lastLng;
    if (mounted) {
      setState(() => _statusMsg = lat == null
          ? 'Could not lock GPS location.'
          : (_isTracking ? t('tracking') : t('ready')));
    }
    if (lat == null || lng == null) return;

    final String link = 'https://www.google.com/maps?q=$lat,$lng';
    await shareTextMessage(
      '📍 My current location - Journey Tracker\n'
      '${_riderLine()}'
      '🗺 Open in maps: $link',
      subject: 'My current location',
    );
  }

  Future<void> _showLiveShareNotConfigured() async {
    if (!mounted) return;
    final bool? shareNow = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Live sharing not set up yet'),
        content: const Text(
            'Live location needs a free Supabase project and the track.html page. Follow LIVE_SHARE_SETUP.md (about 5 minutes) and paste your Project URL and Publishable key in kLiveSupabaseUrl / kLiveSupabaseKey.\n\nUntil then you can still share your current location.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Close')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Share current')),
        ],
      ),
    );
    if (shareNow == true) await _shareCurrentLocationOnly();
  }

  String _newLiveShareId() {
    const String chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final math.Random r = math.Random.secure();
    return List<String>.generate(16, (_) => chars[r.nextInt(chars.length)])
        .join();
  }

  // Calls one of the SQL functions (live_upsert / live_delete) on Supabase
  Future<bool> _supabaseRpc(String fn, Map<String, dynamic> body) async {
    final String base = _sbUrl;
    final String key = kLiveSupabaseKey.trim();
    if (base.isEmpty || key.isEmpty) return false;
    final client = HttpClient();
    try {
      client.connectionTimeout = const Duration(seconds: 8);
      final req = await client.postUrl(Uri.parse('$base/rest/v1/rpc/$fn'));
      req.headers.set('Content-Type', 'application/json');
      req.headers.set('apikey', key);
      // New sb_publishable_ keys go ONLY in the apikey header; old anon keys
      // are JWTs (start with eyJ) and also go in Authorization.
      if (key.startsWith('eyJ')) {
        req.headers.set('Authorization', 'Bearer $key');
      }
      final List<int> bytes = utf8.encode(jsonEncode(body));
      req.headers.contentLength = bytes.length;
      req.add(bytes);
      final res = await req.close().timeout(const Duration(seconds: 10));
      await res.drain<void>().timeout(const Duration(seconds: 10));
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }

  Future<bool> _pushLiveShare(double lat, double lng,
      {double speedKmh = 0.0, double heading = 0.0, double acc = 0.0}) async {
    final String? id = _liveShareId;
    if (id == null || _liveSharePushing) return false;
    _liveSharePushing = true;
    _liveShareLastPushAt = DateTime.now();
    _liveShareLastLat = lat;
    _liveShareLastLng = lng;
    try {
      final Map<String, dynamic> body = <String, dynamic>{
        'id': id,
        'lat': double.parse(lat.toStringAsFixed(6)),
        'lng': double.parse(lng.toStringAsFixed(6)),
        'spd': double.parse(speedKmh.toStringAsFixed(1)),
        'hdg': (heading.isNaN || heading < 0) ? 0 : heading.round(),
        'acc': acc.round(),
        't': DateTime.now().millisecondsSinceEpoch,
        'until': _liveShareUntil?.millisecondsSinceEpoch ?? 0,
        'name': (_profile['name'] ?? '').toString(),
        'veh': (_profile['vehicleType'] ?? 'Bike').toString(),
        'vno': (_profile['vehicleNo'] ?? '').toString(),
        'ride': _isTracking,
        'km': _isTracking ? double.parse(_totalKm.toStringAsFixed(2)) : null,
      };
      return await _supabaseRpc('live_upsert', <String, dynamic>{'p': body});
    } finally {
      _liveSharePushing = false;
    }
  }

  // Called for every GPS fix while a live session is running
  void _pushLiveSharePosition(Position pos) {
    if (!_liveShareActive || pos.accuracy > 80.0) return;
    _liveShareLastLat = pos.latitude;
    _liveShareLastLng = pos.longitude;
    final DateTime now = DateTime.now();
    final DateTime? last = _liveShareLastPushAt;
    if (last != null && now.difference(last).inMilliseconds < 4000) return;
    final double spd = pos.speed >= 1.1 ? pos.speed * 3.6 : 0.0;
    _pushLiveShare(pos.latitude, pos.longitude,
        speedKmh: spd, heading: pos.heading, acc: pos.accuracy);
  }

  void _startLiveShareTimer() {
    _liveShareTimer?.cancel();
    _liveShareTimer =
        Timer.periodic(const Duration(seconds: 15), (_) => _liveShareTick());
  }

  // Every 15 s: stop when time is over, and send a heartbeat while standing
  void _liveShareTick() {
    if (!_liveShareActive) {
      _liveShareTimer?.cancel();
      return;
    }
    final DateTime now = DateTime.now();
    if (!_liveShareAlways &&
        _liveShareUntil != null &&
        now.isAfter(_liveShareUntil!)) {
      _stopLiveShare(auto: true);
      return;
    }
    final DateTime? last = _liveShareLastPushAt;
    if (_liveShareLastLat != null &&
        _liveShareLastLng != null &&
        (last == null || now.difference(last).inSeconds >= 15)) {
      _pushLiveShare(_liveShareLastLat!, _liveShareLastLng!);
    }
  }

  Future<void> _startLiveShare(int minutes) async {
    if (!_liveShareConfigured) {
      await _showLiveShareNotConfigured();
      return;
    }
    if (!await _requestAllPermissions()) return;
    if (mounted) setState(() => _statusMsg = 'Starting live location...');

    final Position? pos = await _quickPosition();
    final double? lat = pos?.latitude ?? _homeLastFixLat ?? _lastLat;
    final double? lng = pos?.longitude ?? _homeLastFixLng ?? _lastLng;
    if (lat == null || lng == null) {
      if (mounted) setState(() => _statusMsg = 'Could not lock GPS location.');
      return;
    }

    if (_liveShareActive) await _stopLiveShare(silent: true);

    final DateTime now = DateTime.now();
    _liveShareId = _newLiveShareId();
    _liveShareAlways = minutes == 0;
    _liveShareUntil =
        minutes == 0 ? null : now.add(Duration(minutes: minutes));
    _liveShareLastPushAt = null;

    final bool ok = await _pushLiveShare(lat, lng,
        heading: pos?.heading ?? 0.0, acc: pos?.accuracy ?? 0.0);
    if (!ok) {
      _liveShareId = null;
      _liveShareUntil = null;
      _liveShareAlways = false;
      if (mounted) {
        setState(() => _statusMsg = _isTracking ? t('tracking') : t('ready'));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  'Could not reach the live-share server. Check internet, and that supabase_live_share.sql was run in Supabase.')),
        );
      }
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _liveShareKey,
        jsonEncode({
          'id': _liveShareId,
          'until': _liveShareUntil?.millisecondsSinceEpoch ?? 0,
        }));

    _startLiveShareTimer();
    if (!_isTracking) await _restartPositionStreamWithCurrentMode();
    if (mounted) setState(() => _statusMsg = 'Live location sharing ON');
    await _shareLiveLink();
  }

  // Opens the same tracking page the receiver sees (handy to test the setup)
  Future<void> _openLiveLinkInBrowser() async {
    final String? id = _liveShareId;
    if (id == null) return;
    try {
      await launchUrl(
        Uri.parse('$kLiveTrackPageUrl?id=$id&v=$kCurrentVersion'),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
  }

  Future<void> _shareLiveLink() async {
    final String? id = _liveShareId;
    if (id == null) return;
    final String link = '$kLiveTrackPageUrl?id=$id&v=$kCurrentVersion';
    final String until = (_liveShareAlways || _liveShareUntil == null)
        ? 'until I turn it off'
        : 'until ${DateFormat('hh:mm a').format(_liveShareUntil!)}';
    await shareTextMessage(
      '📍 Live Location - Journey Tracker\n'
      '${_riderLine()}'
      '⏱ Sharing $until\n'
      '🗺 Follow me live: $link\n'
      '➡️ Tap "Follow & Route" on the page to see the way to me.',
      subject: 'My live location',
    );
  }

  Future<void> _stopLiveShare({bool silent = false, bool auto = false}) async {
    final String? id = _liveShareId;
    if (id == null) return;
    _liveShareTimer?.cancel();
    _liveShareTimer = null;
    _liveShareId = null;
    _liveShareUntil = null;
    _liveShareAlways = false;
    _liveShareLastLat = null;
    _liveShareLastLng = null;

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_liveShareKey);

    if (!_isTracking) {
      await _posSub?.cancel();
      _posSub = null;
    }
    if (mounted) {
      setState(() {
        if (!silent) {
          _statusMsg = auto
              ? 'Live location sharing ended'
              : 'Live location sharing stopped';
        }
      });
    }

    // let an in-flight upload finish so it cannot re-create the data
    for (int i = 0; i < 10 && _liveSharePushing; i++) {
      await Future.delayed(const Duration(milliseconds: 200));
    }
    await _supabaseRpc('live_delete', <String, dynamic>{'p_id': id});

    if (!silent && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(auto
                ? 'Live location sharing time is over.'
                : 'Live location sharing stopped.')),
      );
    }
  }

  // After an app restart: continue a running live session (or clean it up)
  Future<void> _resumeLiveShareIfAny() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_liveShareKey);
      if (raw == null) return;
      final TripData d = jsonDecode(raw);
      final String id = (d['id'] ?? '').toString();
      final int untilMs = (d['until'] as num?)?.toInt() ?? 0;
      if (id.isEmpty) {
        await prefs.remove(_liveShareKey);
        return;
      }
      if (untilMs != 0 && DateTime.now().millisecondsSinceEpoch >= untilMs) {
        await prefs.remove(_liveShareKey);
        await _supabaseRpc('live_delete', <String, dynamic>{'p_id': id});
        return;
      }
      _liveShareId = id;
      _liveShareAlways = untilMs == 0;
      _liveShareUntil =
          untilMs == 0 ? null : DateTime.fromMillisecondsSinceEpoch(untilMs);
      _startLiveShareTimer();
      if (!_isTracking) await _restartPositionStreamWithCurrentMode();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _showSosBottomSheet() async {
    if (!await _requestAllPermissions()) return;
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _SosSheetContent(
        lastLat: _lastLat,
        lastLng: _lastLng,
        profile: _profile,
        accentColor: widget.accentColor,
      ),
    );
  }

  Future<Position> _getAccurateParkingPosition() async {
    final settings = AndroidSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      timeLimit: const Duration(seconds: 8),
    );
    Position best =
        await Geolocator.getCurrentPosition(locationSettings: settings);
    if (best.accuracy > 20) {
      await Future.delayed(const Duration(milliseconds: 1200));
      try {
        final second =
            await Geolocator.getCurrentPosition(locationSettings: settings);
        if (second.accuracy < best.accuracy) best = second;
      } catch (_) {}
    }
    return best;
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

    setState(() {
      _isMarkingParking = true;
      _statusMsg = 'Locking exact GPS for parking...';
    });
    try {
      final pos = await _getAccurateParkingPosition();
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
        _statusMsg = 'Parking marked (${pos.accuracy.round()}m accuracy)';
      });
      await _saveParkingSpots();
      _speakVoice(_voicePhraseParking());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  'Parking #${_parkingSpots.length} saved (${pos.accuracy.round()}m)!')),
        );
      }
    } catch (_) {
      setState(() => _statusMsg = 'Could not get GPS for parking.');
    } finally {
      setState(() => _isMarkingParking = false);
    }
  }

  Widget _parkTypeBtn(
      BuildContext ctx, String val, IconData icon, String lbl) {
    return GestureDetector(
      onTap: () => Navigator.pop(ctx, val),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
              radius: 22,
              backgroundColor: widget.accentColor,
              child: Icon(icon, color: _btnFg(widget.accentColor))),
          const SizedBox(height: 4),
          Text(lbl,
              style:
                  const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  // Customer pins of the running ride: show on map / go there / delete
  void _showCustomerListSheet() {
    showCustomerStopsSheet(
      context,
      stops: _customerStops,
      accent: widget.accentColor,
      onPreview: (Map cs) {
        final double? myLat = _homeLastFixLat ?? _lastLat;
        final double? myLng = _homeLastFixLng ?? _lastLng;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CustomerPinPreviewScreen(
              name: (cs['name'] ?? 'Customer').toString(),
              flat: (cs['flat'] ?? '').toString(),
              time: (cs['time'] ?? '').toString(),
              point: LatLng(
                  (cs['lat'] as num).toDouble(), (cs['lng'] as num).toDouble()),
              myPoint: (myLat != null && myLng != null)
                  ? LatLng(myLat, myLng)
                  : null,
              accentColor: widget.accentColor,
              langCode: widget.lang,
            ),
          ),
        );
      },
      onDelete: (Map cs) async {
        setState(() => _customerStops.remove(cs));
        await _saveActiveSession();
        _broadcastLive();
      },
    );
  }

  void _showParkingHistorySheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(t('park_hist'),
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                if (_parkingSpots.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text('No parking spots saved yet.',
                        style: TextStyle(color: Colors.grey)),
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
                              backgroundColor: widget.accentColor,
                              child: Icon(getParkingIcon(spot['type']),
                                  color: _btnFg(widget.accentColor), size: 20),
                            ),
                            title: Text('Parking #$parkNumber (${spot['time']})',
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.bold)),
                            subtitle: Text('${spot['date']}',
                                style: const TextStyle(fontSize: 12)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.directions,
                                      color: Colors.green),
                                  onPressed: () => openGoogleMapsNav(
                                    (spot['lat'] as num).toDouble(),
                                    (spot['lng'] as num).toDouble(),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline,
                                      color: Colors.red),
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

  void _showAddOrEditEarningDialog({TripData? existing}) {
    final codCtrl = TextEditingController(
        text: existing != null ? existing['cod'].toString() : '');
    final onlineCtrl = TextEditingController(
        text: existing != null ? existing['online'].toString() : '');
    final noteCtrl = TextEditingController(
        text: existing != null ? (existing['note'] ?? '').toString() : '');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.account_balance_wallet_rounded,
                color: widget.accentColor),
            const SizedBox(width: 8),
            Text(existing == null ? 'Add Earning' : 'Edit Earning'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: codCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                prefixText: '₹ ',
                labelText: 'COD Cash Collected (in hand)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: onlineCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                prefixText: '₹ ',
                labelText: 'Online / UPI Earning',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Order / Shift Note (Optional)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: widget.accentColor,
                foregroundColor: _btnFg(widget.accentColor)),
            onPressed: () async {
              final double cod = double.tryParse(codCtrl.text.trim()) ?? 0.0;
              final double onl =
                  double.tryParse(onlineCtrl.text.trim()) ?? 0.0;
              final String note = noteCtrl.text.trim();
              if (cod > 0 || onl > 0) {
                setState(() {
                  if (existing != null) {
                    existing['cod'] = cod;
                    existing['online'] = onl;
                    existing['note'] = note;
                  } else {
                    _earnings.insert(0, {
                      'id': DateTime.now().millisecondsSinceEpoch,
                      'dateISO': DateTime.now().toIso8601String(),
                      'cod': cod,
                      'online': onl,
                      'note': note,
                    });
                  }
                });
                await _saveEarnings();
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save',
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _openCashbookPage() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StatefulBuilder(
          builder: (ctx, setPageState) {
            return _CashbookScreen(
              earnings: _earnings,
              trips: _trips,
              activeKm: _isTracking ? _totalKm : 0.0,
              costPerKm: _calculatedCostPerKm,
              accentColor: widget.accentColor,
              onAdd: () {
                _showAddOrEditEarningDialog();
                setPageState(() {});
              },
              onEdit: (item) {
                _showAddOrEditEarningDialog(existing: item);
                setPageState(() {});
              },
              onDelete: (id) async {
                setState(() => _earnings.removeWhere((e) => e['id'] == id));
                setPageState(() {});
                await _saveEarnings();
              },
            );
          },
        ),
      ),
    ).then((_) => setState(() {}));
  }

  void _showShareReportOptions() {
    final now = DateTime.now();
    final double costPerKm = _calculatedCostPerKm;
    final String rName = (_profile['name'] ?? 'Rider').toString();

    TripData calcPeriod(String period) {
      double km = 0.0;
      int sec = 0;
      int count = 0;
      double earn = 0.0;

      bool match(DateTime d) {
        if (period == 'Daily') {
          return d.year == now.year && d.month == now.month && d.day == now.day;
        } else if (period == 'Weekly') {
          return now.difference(d).inDays < 7;
        } else if (period == 'Monthly') {
          return d.year == now.year && d.month == now.month;
        } else {
          return d.year == now.year;
        }
      }

      for (final item in _trips) {
        final d = DateTime.parse(item['dateISO']);
        if (match(d)) {
          km += (item['distanceKm'] as num).toDouble();
          sec += (item['durationSec'] as int);
          count++;
        }
      }
      if (_isTracking) {
        km += _totalKm;
        sec += _elapsedSec;
      }
      for (final e in _earnings) {
        final d = DateTime.parse(e['dateISO']);
        if (match(d)) {
          earn +=
              (e['cod'] as num).toDouble() + (e['online'] as num).toDouble();
        }
      }
      final double fuel = km * costPerKm;
      return {
        'km': km,
        'sec': sec,
        'count': count,
        'earn': earn,
        'profit': earn - fuel,
      };
    }

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Share Shift Report via WhatsApp',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            ...['Daily', 'Weekly', 'Monthly', 'Yearly'].map((period) {
              final stats = calcPeriod(period);
              final double km = stats['km'] as double;
              final int sec = stats['sec'] as int;
              final int cnt = stats['count'] as int;
              final double earn = stats['earn'] as double;
              final double prof = stats['profit'] as double;

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: widget.accentColor.withOpacity(0.18),
                    child: Icon(Icons.share_rounded, color: widget.accentColor),
                  ),
                  title: Text('$period Report',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(
                      '${km.toStringAsFixed(2)} km • ${_fmtHMSText(sec)} • $cnt Trips'),
                  trailing: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      shareTextMessage(
                        '🚴 *Journey Tracker - $period Report*\n'
                        '👤 Rider: ${rName.isEmpty ? 'Rider' : rName}\n'
                        '📍 Distance: ${km.toStringAsFixed(2)} km\n'
                        '⏱ Duration: ${_fmtHMSText(sec)}\n'
                        '📦 Trips: $cnt\n'
                        '💰 Total Earning: ₹${earn.toStringAsFixed(0)}\n'
                        '📈 Net Profit: ₹${prof.toStringAsFixed(0)}',
                      );
                    },
                    child: const Text('Share'),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  void _showDonateDialog() {
    final TextEditingController amountCtrl = TextEditingController(text: '10');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.coffee_rounded, color: widget.accentColor),
            const SizedBox(width: 8),
            const Text('Support Developer'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
                'Enter any amount to support via UPI (PhonePe / GPay / Paytm):',
                style: TextStyle(fontSize: 13)),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                prefixText: '₹ ',
                labelText: 'Amount',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: ['10', '20', '50', '100'].map((amt) {
                return ActionChip(
                  label: Text('₹$amt'),
                  onPressed: () => amountCtrl.text = amt,
                );
              }).toList(),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
                backgroundColor: widget.accentColor,
                foregroundColor: _btnFg(widget.accentColor)),
            onPressed: () {
              final amt = amountCtrl.text.trim();
              if (amt.isNotEmpty) {
                Navigator.pop(ctx);
                openUpiDonate(amt);
              }
            },
            icon: const Icon(Icons.currency_rupee, size: 18),
            label: const Text('Donate Now',
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _roundSocialButton(
      {required IconData icon,
      required Color color,
      required String label,
      required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: color.withOpacity(0.16),
              shape: BoxShape.circle,
              border: Border.all(color: color, width: 1.8),
            ),
            child: Icon(icon, color: color, size: 25),
          ),
          const SizedBox(height: 6),
          Text(label,
              style:
                  const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
        ],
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
      'customerStops': _customerStops,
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
        final TripData data = jsonDecode(raw);
        _startTime = DateTime.parse(data['startTimeISO']);
        _totalKm = (data['totalKm'] as num).toDouble();
        _lastSpokenMilestoneKm =
            (_totalKm / _voiceIntervalKm).floor() * _voiceIntervalKm;
        _lastLat = (data['lastLat'] as num?)?.toDouble();
        _lastLng = (data['lastLng'] as num?)?.toDouble();
        _routePoints = List.from(data['route'] ?? []);
        _stops = List.from(data['stops'] ?? []);
        _tripParkings = List.from(data['parkings'] ?? []);
        _customerStops = List.from(data['customerStops'] ?? []);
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
          content: const Text(
              'Select "Allow all the time" so tracking never stops when minimized.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Later')),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Allow All The Time')),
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

  Future<void> _restartPositionStreamWithCurrentMode() async {
    final LocationSettings settings = AndroidSettings(
      accuracy: _batterySaverMode
          ? LocationAccuracy.medium
          : LocationAccuracy.bestForNavigation,
      distanceFilter: _batterySaverMode ? 20 : 0,
      forceLocationManager: false,
      intervalDuration: Duration(seconds: _batterySaverMode ? 10 : 2),
      foregroundNotificationConfig: ForegroundNotificationConfig(
        notificationTitle:
            _isTracking ? 'Journey Tracker Active' : 'Sharing live location',
        notificationText: _isTracking
            ? (_liveShareActive
                ? 'Tracking route & sharing live location'
                : 'Tracking distance & route in background')
            : 'Journey Tracker is sharing your live location',
        enableWakeLock: true,
        enableWifiLock: true,
        setOngoing: true,
      ),
    );

    await _posSub?.cancel();
    _posSub = Geolocator.getPositionStream(locationSettings: settings)
        .listen(_onStreamPosition, onError: (_) {});
  }

  // One GPS stream feeds both the ride tracker and the live-share session
  void _onStreamPosition(Position pos) {
    if (_liveShareActive) _pushLiveSharePosition(pos);
    if (_isTracking) _handleIncomingPosition(pos);
  }

  Future<void> _startJourney({bool isResume = false}) async {
    if (!isResume) {
      if (!await _requestAllPermissions()) return;
      await _ensureOverlayPermissionPrompt();
      await _resetBubbleDismissState();
      _startTime = DateTime.now();
      _totalKm = 0.0;
      _currentSpeedKmh = 0.0;
      _maxSpeedKmh = 0.0;
      _lastSpokenMilestoneKm = 0.0;
      _lastLat = null;
      _lastLng = null;
      _routePoints = [];
      _stops = [];
      _tripParkings = [];
      _customerStops = [];
      _elapsedSec = 0;
      _batterySaverMode = false;
      _batteryPromptShown = false;
      _speakVoice(_voicePhraseStart());
    }

    setState(() {
      _isTracking = true;
      _lastMoveTime = DateTime.now();
      _lastGpsPing = DateTime.now();
      _stopRecordedAtLast = false;
      _statusMsg = isResume ? 'Resumed active journey...' : t('tracking');
    });

    await _saveActiveSession();
    _broadcastLive();

    await _updateTopStatusNotification(
      title: 'Journey Tracker Active • ${_totalKm.toStringAsFixed(2)} km',
      body: 'Tracking in background • Cannot close until finished',
      lockedOngoing: true,
    );

    _stopHomeWatch();
    _showOrUpdateFloatingBubble();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_startTime != null) {
        setState(
            () => _elapsedSec = DateTime.now().difference(_startTime!).inSeconds);
        _broadcastLive();

        // Speed must fall to 0 right away at a signal: GPS fixes arrive every
        // ~2 s, so 5 s without any fix means we are standing / signal lost.
        final DateTime nowT = DateTime.now();
        if (_currentSpeedKmh > 0 &&
            _lastRealFixAt != null &&
            nowT.difference(_lastRealFixAt!).inSeconds >=
                (_batterySaverMode ? 12 : 5)) {
          setState(() => _currentSpeedKmh = 0.0);
          _showOrUpdateFloatingBubble();
        }
        // keep the bubble fresh (and bring it back if the system removed it)
        if (_elapsedSec % 3 == 0) _showOrUpdateFloatingBubble();

        if (_elapsedSec % 5 == 0) {
          _updateTopStatusNotification(
            title:
                'Journey Tracker Active • ${_totalKm.toStringAsFixed(2)} km',
            body: 'Duration: ${_fmtHMS(_elapsedSec)} • Tracking active',
            lockedOngoing: true,
          );
        }

        if (_elapsedSec % 30 == 0) {
          _checkBatteryLevelForSaver();
        }

        if (_lastGpsPing != null &&
            DateTime.now().difference(_lastGpsPing!).inSeconds >= 15) {
          _lastGpsPing = DateTime.now();
          _pollBackgroundPositionFallback();
        }
      }
    });

    await _restartPositionStreamWithCurrentMode();
    _checkBatteryLevelForSaver();
  }

  Future<void> _finishJourney() async {
    await _posSub?.cancel();
    _timer?.cancel();
    await _clearActiveSession();
    await _hideFloatingBubble();

    final endTime = DateTime.now();
    final durSec = _startTime != null
        ? endTime.difference(_startTime!).inSeconds
        : _elapsedSec;
    final savedKm = double.parse(_totalKm.toStringAsFixed(2));

    final TripData trip = {
      'id': DateTime.now().millisecondsSinceEpoch,
      'dateISO': (_startTime ?? endTime).toIso8601String(),
      'startStr': DateFormat('hh:mm:ss a').format(_startTime ?? endTime),
      'endStr': DateFormat('hh:mm:ss a').format(endTime),
      'durationSec': durSec,
      'distanceKm': savedKm,
      'maxSpeedKmh': double.parse(_maxSpeedKmh.toStringAsFixed(1)),
      'route': List.from(_routePoints),
      'stops': List.from(_stops),
      'parkings': List.from(_tripParkings),
      'customerStops': List.from(_customerStops),
    };

    setState(() {
      _isTracking = false;
      _batterySaverMode = false;
      _trips.insert(0, trip);
      _totalKm = 0.0;
      _currentSpeedKmh = 0.0;
      _maxSpeedKmh = 0.0;
      _elapsedSec = 0;
      _startTime = null;
      _lastLat = null;
      _lastLng = null;
      _routePoints = [];
      _stops = [];
      _tripParkings = [];
      _customerStops = [];
      _statusMsg = '${t('saved')} ($savedKm km)';
    });
    _broadcastLive();
    await _saveTrips();
    if (_liveShareActive) await _restartPositionStreamWithCurrentMode();
    if (_appInForeground) _startHomeWatch();

    _speakVoice(_voicePhraseFinish(savedKm));

    await _updateTopStatusNotification(
      title: 'Journey Completed ($savedKm km)',
      body: 'Trip saved • Swipe to clear notification',
      lockedOngoing: false,
    );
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
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('confirm')),
          ),
        ],
      ),
    );
    if (ok == true) {
      setState(() {
        _trips.clear();
        _parkingSpots.clear();
        _earnings.clear();
        if (!_isTracking) {
          _totalKm = 0.0;
          _elapsedSec = 0;
          _startTime = null;
        }
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_dbKey);
      await prefs.remove(_parkingKey);
      await prefs.remove(_earningsKey);
      await _deleteDeviceBackup();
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

  double get _todayTotalKm {
    final now = DateTime.now();
    double km = 0.0;
    for (final item in _trips) {
      final d = DateTime.parse(item['dateISO']);
      if (d.year == now.year && d.month == now.month && d.day == now.day) {
        km += (item['distanceKm'] as num).toDouble();
      }
    }
    if (_isTracking) km += _totalKm;
    return km;
  }

  double get _lifetimeTotalKm {
    double km = 0.0;
    for (final item in _trips) {
      km += (item['distanceKm'] as num).toDouble();
    }
    if (_isTracking) km += _totalKm;
    return km;
  }

  double get _todayCodCash {
    final now = DateTime.now();
    double cash = 0.0;
    for (final e in _earnings) {
      final d = DateTime.parse(e['dateISO']);
      if (d.year == now.year && d.month == now.month && d.day == now.day) {
        cash += (e['cod'] as num).toDouble();
      }
    }
    return cash;
  }

  double get _todayOnlineEarning {
    final now = DateTime.now();
    double onl = 0.0;
    for (final e in _earnings) {
      final d = DateTime.parse(e['dateISO']);
      if (d.year == now.year && d.month == now.month && d.day == now.day) {
        onl += (e['online'] as num).toDouble();
      }
    }
    return onl;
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
      const months = [
        'J',
        'F',
        'M',
        'A',
        'M',
        'J',
        'J',
        'A',
        'S',
        'O',
        'N',
        'D'
      ];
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

  Widget _buildRiderAvatarWidget({double radius = 34}) {
    final String b64 = (_profile['photoBase64'] ?? '').toString();
    if (b64.isNotEmpty) {
      try {
        return CircleAvatar(
          radius: radius,
          backgroundImage: MemoryImage(base64Decode(b64)),
        );
      } catch (_) {}
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: widget.accentColor.withOpacity(0.18),
      child: Icon(Icons.sports_motorsports_rounded,
          size: radius * 1.15, color: widget.accentColor),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? kBrandDeepRoyalBlue : Colors.white;
    final innerColor =
        isDark ? kBrandMidnightNavy : const Color(0xFFF8FAFC);

    final String appBarTitle = _navIndex == 0
        ? t('title')
        : _navIndex == 1
            ? t('nearby_title')
            : _navIndex == 2
                ? t('profile_title')
                : t('settings_title');

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'app_icon.png',
                width: 28,
                height: 28,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Icon(
                  Icons.navigation_rounded,
                  color: widget.accentColor,
                  size: 24,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                appBarTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isDark ? kBrandPureWhite : widget.accentColor),
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade600,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(44, 32),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20)),
                elevation: 2,
              ),
              onPressed: _showSosBottomSheet,
              child: const Icon(Icons.sos_rounded, size: 22),
            ),
          ),
          IconButton(
            icon: Icon(isDark ? Icons.light_mode : Icons.dark_mode),
            onPressed: () => widget.onToggleTheme(Theme.of(context).brightness),
          ),
        ],
      ),
      body: IndexedStack(
        index: _navIndex,
        children: [
          _buildHomeTab(isDark, cardColor, innerColor),
          _NearbyTabView(
            accentColor: widget.accentColor,
            isDark: isDark,
            langCode: widget.lang,
            initialLat: _lastLat,
            initialLng: _lastLng,
            searchHint: t('search_hint'),
            allInMapsLabel: t('all_in_maps'),
          ),
          _buildProfileTab(cardColor, innerColor),
          _buildSettingsTab(isDark, cardColor, innerColor),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: isDark ? kBrandDeepRoyalBlue : Colors.white,
        selectedIndex: _navIndex,
        indicatorColor: widget.accentColor.withOpacity(0.22),
        onDestinationSelected: (idx) => setState(() => _navIndex = idx),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined, color: kBrandInactiveNav),
            selectedIcon: Icon(Icons.home_rounded, color: widget.accentColor),
            label: t('nav_home'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.explore_outlined, color: kBrandInactiveNav),
            selectedIcon:
                Icon(Icons.explore_rounded, color: widget.accentColor),
            label: t('nav_nearby'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline_rounded,
                color: kBrandInactiveNav),
            selectedIcon: Icon(Icons.person_rounded, color: widget.accentColor),
            label: t('nav_profile'),
          ),
          NavigationDestination(
            icon:
                const Icon(Icons.settings_outlined, color: kBrandInactiveNav),
            selectedIcon:
                Icon(Icons.settings_rounded, color: widget.accentColor),
            label: t('nav_settings'),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeTab(bool isDark, Color cardColor, Color innerColor) {
    final filtered = _filteredTrips;
    final sumKm = filtered.fold<double>(
            0.0, (p, e) => p + (e['distanceKm'] as num).toDouble()) +
        (_isTracking ? _totalKm : 0.0);
    final sumSec =
        filtered.fold<int>(0, (p, e) => p + (e['durationSec'] as int)) +
            (_isTracking ? _elapsedSec : 0);
    final chartData = _buildChartData();

    final double costPerKm = _calculatedCostPerKm;
    final double todayFuelCost = _todayTotalKm * costPerKm;
    final double todayCod = _todayCodCash;
    final double todayOnline = _todayOnlineEarning;
    final double netProfit = (todayCod + todayOnline) - todayFuelCost;

    final bool isOverSpeed =
        _isTracking && _currentSpeedKmh > _speedLimitKmh && _speedLimitKmh > 0;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: Column(
        children: [
          // Weather Card & Away From Home Card
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(16),
              border: isDark
                  ? Border.all(color: kBrandNavBlue, width: 1)
                  : null,
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withOpacity(0.12), blurRadius: 8)
              ],
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(
                            _rainProbPct >= 40
                                ? Icons.thunderstorm_rounded
                                : Icons.wb_sunny_rounded,
                            color: _rainProbPct >= 40
                                ? Colors.lightBlueAccent
                                : widget.accentColor,
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _weatherText.isNotEmpty
                                      ? _weatherText
                                      : (_weatherLoading
                                          ? 'Loading GPS weather...'
                                          : 'Weather unavailable'),
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold),
                                ),
                                if (_weatherLocationName.isNotEmpty)
                                  Text(
                                    '📍 $_weatherLocationName',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: isDark
                                            ? kBrandIceBlue
                                            : Colors.grey),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_weatherText.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: _rainProbPct >= 40
                              ? Colors.blue.withOpacity(0.2)
                              : widget.accentColor.withOpacity(0.16),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Rain: $_rainProbPct%',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: _rainProbPct >= 40
                                ? Colors.lightBlueAccent
                                : widget.accentColor,
                          ),
                        ),
                      ),
                    const SizedBox(width: 4),
                    SizedBox(
                      width: 32,
                      height: 32,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        tooltip: 'Refresh GPS Weather',
                        onPressed: _weatherLoading
                            ? null
                            : () => _refreshWeatherAndHomeDistance(
                                forceNewGps: true),
                        icon: _weatherLoading
                            ? SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: widget.accentColor),
                              )
                            : Icon(Icons.refresh_rounded,
                                size: 19, color: widget.accentColor),
                      ),
                    ),
                  ],
                ),
                if (_hasSavedHome) ...[
                  const Divider(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(Icons.home_rounded,
                                color: widget.accentColor, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${t('away_home')}: ${_awayFromHomeRoadKm != null ? _fmtHomeDist(_awayFromHomeRoadKm!, approx: _homeDistIsEstimate) : '...'}${_homeEtaMin != null ? '  •  ~${_fmtEta(_homeEtaMin!)}' : ''}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold),
                                  ),
                                  Text(
                                    (_profile['homeLabel'] ??
                                            'My Room / Home')
                                        .toString(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: isDark
                                            ? kBrandIceBlue
                                            : Colors.grey),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: widget.accentColor,
                          foregroundColor: _btnFg(widget.accentColor),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          minimumSize: const Size(0, 32),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed:
                            _goingHomeLoading ? null : _navigateToSavedHome,
                        icon: const Icon(Icons.two_wheeler_rounded, size: 15),
                        label: Text(
                            _goingHomeLoading ? '...' : t('go_home'),
                            style: const TextStyle(
                                fontSize: 11.5, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          // Live Tracking + Speedometer Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(18),
              border: isOverSpeed
                  ? Border.all(color: Colors.red, width: 2.5)
                  : (isDark
                      ? Border.all(color: kBrandNavBlue, width: 1)
                      : null),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.14), blurRadius: 10)
              ],
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                            color: innerColor,
                            borderRadius: BorderRadius.circular(12)),
                        child: Column(
                          children: [
                            Text(t('dist'),
                                style: TextStyle(
                                    fontSize: 12,
                                    color:
                                        isDark ? kBrandIceBlue : Colors.grey)),
                            const SizedBox(height: 4),
                            Text(
                              '${_totalKm.toStringAsFixed(2)} km',
                              style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: widget.colorIndex == 0
                                      ? kBrandVibrantOrange
                                      : widget.accentColor),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                            color: innerColor,
                            borderRadius: BorderRadius.circular(12)),
                        child: Column(
                          children: [
                            Text(t('dur'),
                                style: TextStyle(
                                    fontSize: 12,
                                    color:
                                        isDark ? kBrandIceBlue : Colors.grey)),
                            const SizedBox(height: 4),
                            Text(
                              _fmtHMS(_elapsedSec),
                              style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: widget.accentColor),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                Container(
                  padding:
                      const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                  decoration: BoxDecoration(
                    color: isOverSpeed
                        ? Colors.red.withOpacity(0.18)
                        : innerColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _miniSpeedItem(
                        '${_currentSpeedKmh.toStringAsFixed(0)} km/h',
                        isOverSpeed ? 'OVER SPEED!' : 'Live Speed',
                        isOverSpeed ? Colors.red : widget.accentColor,
                      ),
                      _miniSpeedItem(
                        '${_maxSpeedKmh.toStringAsFixed(0)} km/h',
                        'Max Speed',
                        widget.colorIndex == 0
                            ? kBrandVibrantOrange
                            : widget.accentColor,
                      ),
                      _miniSpeedItem(
                        '${_avgSpeedKmh.toStringAsFixed(1)} km/h',
                        'Avg Speed',
                        Colors.tealAccent.shade400,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 8),
                Text(
                  '${t('start_time')}: ${_startTime != null ? DateFormat('hh:mm:ss a').format(_startTime!) : '--:--:--'}',
                  style: TextStyle(
                      fontSize: 12.5,
                      color: isDark ? kBrandIceBlue : Colors.grey),
                ),
                const SizedBox(height: 12),

                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                                _isTracking ? Colors.red : widget.accentColor,
                            foregroundColor: _isTracking
                                ? Colors.white
                                : _btnFg(widget.accentColor),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: _isTracking
                              ? _finishJourney
                              : () => _startJourney(),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _isTracking
                                      ? Icons.stop_circle_rounded
                                      : Icons.play_arrow_rounded,
                                  size: 20,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _isTracking
                                      ? t('finish_btn')
                                      : t('start_btn'),
                                  maxLines: 1,
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 50,
                      width: 50,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: innerColor,
                          foregroundColor: widget.accentColor,
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                                color: widget.accentColor, width: 1.5),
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
                                langCode: widget.lang,
                                onShareLive: _shareLiveLocationNow,
                              ),
                            ),
                          );
                        },
                        child: const Icon(Icons.visibility_rounded, size: 23),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 50,
                      width: 50,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: widget.accentColor.withOpacity(0.16),
                          foregroundColor: widget.accentColor,
                          padding: EdgeInsets.zero,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                                color: widget.accentColor, width: 1.5),
                          ),
                        ),
                        onPressed: _shareLiveLocationNow,
                        child: Badge(
                          isLabelVisible: _liveShareActive,
                          smallSize: 9,
                          backgroundColor: Colors.greenAccent,
                          child: const Icon(Icons.share_location_rounded,
                              size: 23),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_batterySaverMode)
                      const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Icon(Icons.battery_saver_rounded,
                            size: 15, color: Colors.greenAccent),
                      ),
                    Flexible(
                      child: Text(
                        _statusMsg.isEmpty ? t('ready') : _statusMsg,
                        style:
                            TextStyle(fontSize: 12, color: widget.accentColor),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Parking + 1-Tap Customer Delivery Stop Pin Row
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(16),
              border: isDark
                  ? Border.all(color: kBrandNavBlue, width: 1)
                  : null,
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 8)
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kBrandNavBlue,
                      foregroundColor: kBrandPureWhite,
                      padding: const EdgeInsets.symmetric(
                          vertical: 10, horizontal: 6),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _isMarkingParking ? null : _markParking,
                    icon: Icon(Icons.local_parking,
                        size: 16, color: widget.accentColor),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(_isMarkingParking ? '...' : t('mark_park'),
                          style: const TextStyle(fontSize: 11.5)),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          vertical: 10, horizontal: 6),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _parkingSpots.isEmpty
                        ? null
                        : () => openGoogleMapsNav(
                              (_parkingSpots.first['lat'] as num).toDouble(),
                              (_parkingSpots.first['lng'] as num).toDouble(),
                            ),
                    icon: const Icon(Icons.directions_bike, size: 16),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(t('go_park'),
                          style: const TextStyle(fontSize: 11.5)),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: widget.accentColor,
                      foregroundColor: _btnFg(widget.accentColor),
                      padding: const EdgeInsets.symmetric(
                          vertical: 10, horizontal: 6),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _showPinCustomerStopDialog,
                    icon: const Icon(Icons.person_pin_circle_rounded, size: 16),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(t('pin_cust'),
                          style: const TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                  tooltip: t('park_hist'),
                  icon: Icon(Icons.history, color: widget.accentColor, size: 21),
                  onPressed: _showParkingHistorySheet,
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 38, minHeight: 34),
                  tooltip: 'Customer list',
                  icon: Badge(
                    isLabelVisible: _customerStops.isNotEmpty,
                    label: Text('${_customerStops.length}',
                        style: const TextStyle(fontSize: 9)),
                    child: Icon(Icons.people_alt_rounded,
                        color: widget.accentColor, size: 21),
                  ),
                  onPressed: _showCustomerListSheet,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          GestureDetector(
            onTap: _openCashbookPage,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(16),
                border: isDark
                    ? Border.all(color: kBrandNavBlue, width: 1)
                    : null,
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.1), blurRadius: 8)
                ],
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.currency_rupee_rounded,
                              color: widget.accentColor, size: 18),
                          const SizedBox(width: 4),
                          Text(t('cashbook_title'),
                              style: const TextStyle(
                                  fontSize: 13.5, fontWeight: FontWeight.bold)),
                          const SizedBox(width: 4),
                          Icon(Icons.chevron_right_rounded,
                              size: 18,
                              color: isDark ? kBrandIceBlue : Colors.grey),
                        ],
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: widget.accentColor,
                          foregroundColor: _btnFg(widget.accentColor),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          minimumSize: const Size(0, 30),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () => _showAddOrEditEarningDialog(),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: Text(t('add_earning'),
                            style: const TextStyle(
                                fontSize: 11.5, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _sumBox(innerColor, '₹${todayCod.toStringAsFixed(0)}',
                          t('cod_cash')),
                      const SizedBox(width: 6),
                      _sumBox(innerColor, '₹${todayOnline.toStringAsFixed(0)}',
                          t('online_pay')),
                      const SizedBox(width: 6),
                      _sumBox(innerColor, '₹${netProfit.toStringAsFixed(0)}',
                          t('net_profit')),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(18),
              border: isDark
                  ? Border.all(color: kBrandNavBlue, width: 1)
                  : null,
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 10)
              ],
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
                              color: active
                                  ? _btnFg(widget.accentColor)
                                  : (isDark ? kBrandIceBlue : Colors.grey),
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
                    _sumBox(
                        innerColor, sumKm.toStringAsFixed(2), t('total_km')),
                    const SizedBox(width: 8),
                    _sumBox(innerColor, _fmtHMSText(sumSec), t('total_time')),
                    const SizedBox(width: 8),
                    _sumBox(innerColor, '${filtered.length}', t('trips')),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _showShareReportOptions,
                    icon: const Icon(Icons.share_rounded, size: 16),
                    label: Text(t('share_report'),
                        style: const TextStyle(fontSize: 12)),
                  ),
                ),
                if (_filter != 'daily' && chartData.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _buildBarChart(chartData, innerColor),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(18),
              border: isDark
                  ? Border.all(color: kBrandNavBlue, width: 1)
                  : null,
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 10)
              ],
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(t('history'),
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold)),
                    TextButton(
                      onPressed: _trips.isEmpty && _parkingSpots.isEmpty
                          ? null
                          : _clearAllData,
                      child: Text(t('clear_all'),
                          style: const TextStyle(
                              color: Colors.redAccent, fontSize: 12)),
                    ),
                  ],
                ),
                if (filtered.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(t('no_trips'),
                        style: TextStyle(
                            color: isDark ? kBrandIceBlue : Colors.grey)),
                  )
                else
                  ...filtered.map((item) {
                    final dateStr = DateFormat('dd MMM yyyy')
                        .format(DateTime.parse(item['dateISO']));
                    final Color distCol = widget.colorIndex == 0
                        ? kBrandVibrantOrange
                        : widget.accentColor;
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
                              langCode: widget.lang,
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
                          border: Border(
                              left: BorderSide(color: distCol, width: 4)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(dateStr,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13)),
                                Text('${item['startStr']} - ${item['endStr']}',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: isDark
                                            ? kBrandIceBlue
                                            : Colors.grey)),
                                Text(_fmtHMSText(item['durationSec']),
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: isDark
                                            ? kBrandIceBlue
                                            : Colors.grey)),
                                const SizedBox(height: 3),
                                Row(
                                  children: [
                                    Icon(Icons.play_circle_outline,
                                        size: 14, color: widget.accentColor),
                                    const SizedBox(width: 4),
                                    Text(t('view_map'),
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: widget.accentColor)),
                                  ],
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text('${item['distanceKm']} km',
                                    style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: distCol)),
                                const SizedBox(height: 6),
                                GestureDetector(
                                  onTap: () => _deleteTrip(item['id']),
                                  child: Text(t('delete'),
                                      style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.redAccent)),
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
        ],
      ),
    );
  }

  Widget _miniSpeedItem(String val, String lbl, Color col) {
    return Column(
      children: [
        Text(val,
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.bold, color: col)),
        Text(lbl, style: const TextStyle(fontSize: 10, color: kBrandIceBlue)),
      ],
    );
  }

  Widget _buildProfileTab(Color cardColor, Color innerColor) {
    final String riderName = (_profile['name'] ?? '').toString();
    final String phone = (_profile['phone'] ?? '').toString();
    final String vehicleType = (_profile['vehicleType'] ?? 'Bike').toString();
    final String vehicleNo = (_profile['vehicleNo'] ?? '').toString();
    final String bloodGroup = (_profile['bloodGroup'] ?? 'O+').toString();
    final String emergPhone = (_profile['emergencyPhone'] ?? '').toString();
    final double goalKm =
        (_profile['dailyGoalKm'] as num?)?.toDouble() ?? 50.0;
    final double mileage =
        (_profile['mileageKm'] as num?)?.toDouble() ?? 45.0;
    final double fuelCost =
        (_profile['fuelOrChargeCost'] as num?)?.toDouble() ?? 105.0;
    final double costPerKm = _calculatedCostPerKm;
    final double serviceInterval =
        (_profile['serviceIntervalKm'] as num?)?.toDouble() ?? 2000.0;
    final double lastServiceKm =
        (_profile['lastServiceKm'] as num?)?.toDouble() ?? 0.0;

    final double todayKm = _todayTotalKm;
    final double goalPct =
        goalKm > 0 ? (todayKm / goalKm).clamp(0.0, 1.0) : 0.0;
    final double estFuelCost = todayKm * costPerKm;

    final double kmSinceService =
        (_lifetimeTotalKm - lastServiceKm).clamp(0.0, 999999.0);
    final double servicePct = serviceInterval > 0
        ? (kmSinceService / serviceInterval).clamp(0.0, 1.0)
        : 0.0;

    final bool isEv = isElectricVehicle(vehicleType);
    final bool isCycle = isNonFuelCycle(vehicleType);

    if (!_isEditingProfile && riderName.isNotEmpty) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: kBrandNavBlue, width: 1),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.12), blurRadius: 10)
                ],
              ),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border:
                              Border.all(color: widget.accentColor, width: 2.5),
                        ),
                        child: _buildRiderAvatarWidget(radius: 36),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(riderName,
                                style: const TextStyle(
                                    fontSize: 19, fontWeight: FontWeight.bold)),
                            if (phone.isNotEmpty)
                              Text(phone,
                                  style: const TextStyle(
                                      fontSize: 13, color: kBrandIceBlue)),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                Chip(
                                  visualDensity: VisualDensity.compact,
                                  avatar: Icon(getVehicleIcon(vehicleType),
                                      size: 16, color: widget.accentColor),
                                  label: Text(
                                      '$vehicleType${vehicleNo.isNotEmpty ? ' • $vehicleNo' : ''}',
                                      style: const TextStyle(fontSize: 11)),
                                ),
                                Chip(
                                  visualDensity: VisualDensity.compact,
                                  backgroundColor:
                                      Colors.red.withOpacity(0.18),
                                  label: Text('Blood: $bloodGroup',
                                      style: const TextStyle(
                                          fontSize: 11,
                                          color: Colors.redAccent,
                                          fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton.filledTonal(
                        tooltip: 'Edit Profile',
                        onPressed: () {
                          _syncProfileControllers();
                          setState(() => _isEditingProfile = true);
                        },
                        icon: const Icon(Icons.edit_rounded, size: 20),
                      ),
                    ],
                  ),
                  if (_hasSavedHome) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: kBrandNavBlue.withOpacity(0.5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.home_rounded,
                              color: widget.accentColor, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Home/Room Set: ${_profile['homeLabel']}',
                              style: const TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (!isCycle) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: widget.accentColor.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            isEv
                                ? 'Range: ${mileage.toStringAsFixed(0)} km / Charge (₹${fuelCost.toStringAsFixed(0)})'
                                : 'Mileage: ${mileage.toStringAsFixed(1)} km/L (₹${fuelCost.toStringAsFixed(0)}/L)',
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '₹${costPerKm.toStringAsFixed(2)} / km',
                            style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: widget.accentColor),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (emergPhone.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.red.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.emergency_rounded,
                              color: Colors.redAccent, size: 18),
                          const SizedBox(width: 8),
                          Text('SOS Contact: $emergPhone',
                              style: const TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: innerColor,
                        borderRadius: BorderRadius.circular(12)),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Daily Goal: ${todayKm.toStringAsFixed(1)} / ${goalKm.toStringAsFixed(0)} km',
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                            Text(
                              isEv
                                  ? 'Charge Cost: ₹${estFuelCost.toStringAsFixed(1)}'
                                  : 'Fuel Cost: ₹${estFuelCost.toStringAsFixed(1)}',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: widget.accentColor),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: goalPct,
                            minHeight: 8,
                            backgroundColor: kBrandNavBlue,
                            color: widget.accentColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: kBrandNavBlue, width: 1),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.12), blurRadius: 10)
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.build_circle_rounded,
                              color: widget.accentColor, size: 20),
                          const SizedBox(width: 6),
                          const Text('Vehicle Service Tracker',
                              style: TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      TextButton(
                        onPressed: () async {
                          setState(() {
                            _profile['lastServiceKm'] = _lifetimeTotalKm;
                          });
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setString(
                              _profileKey, jsonEncode(_profile));
                          await _writeDeviceBackup();
                        },
                        child: const Text('Reset Service',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Ridden since last service: ${kmSinceService.toStringAsFixed(1)} / ${serviceInterval.toStringAsFixed(0)} km',
                    style: const TextStyle(fontSize: 12, color: kBrandIceBlue),
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: servicePct,
                      minHeight: 8,
                      backgroundColor: kBrandNavBlue,
                      color: servicePct >= 0.9
                          ? Colors.redAccent
                          : widget.accentColor,
                    ),
                  ),
                  if (servicePct >= 0.9)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        'Service Due Soon! Check engine oil, brakes & battery.',
                        style: TextStyle(
                            fontSize: 11.5,
                            color: Colors.redAccent,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final bool hasPhoto =
        (_profile['photoBase64'] ?? '').toString().isNotEmpty;
    final double liveMileage = double.tryParse(_mileageCtrl.text.trim()) ?? 0.0;
    final double liveCost = double.tryParse(_fuelCostCtrl.text.trim()) ?? 0.0;
    final double livePerKm =
        (!isCycle && liveMileage > 0) ? (liveCost / liveMileage) : 0.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: kBrandNavBlue, width: 1),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 10)
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Edit Rider Profile',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                if (riderName.isNotEmpty)
                  TextButton(
                    onPressed: () => setState(() => _isEditingProfile = false),
                    child: Text(t('cancel')),
                  ),
              ],
            ),
            const SizedBox(height: 12),

            Center(
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: widget.accentColor, width: 2.5),
                    ),
                    child: _buildRiderAvatarWidget(radius: 44),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    hasPhoto
                        ? 'Cropped Rider Photo Selected'
                        : 'Default Rider Photo Active (Tap below to crop & set)',
                    style:
                        const TextStyle(fontSize: 11.5, color: kBrandIceBlue),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () =>
                            _pickAndCropRiderPhoto(ImageSource.gallery),
                        icon: const Icon(Icons.crop_rounded, size: 16),
                        label: const Text('Gallery & Crop',
                            style: TextStyle(fontSize: 12)),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: () =>
                            _pickAndCropRiderPhoto(ImageSource.camera),
                        icon: const Icon(Icons.camera_alt_rounded, size: 16),
                        label: const Text('Camera & Crop',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: innerColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: widget.accentColor.withOpacity(0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Room / Home Location (Map Pin & GPS)',
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _homeLabelCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Room / Home Label (e.g. Bolpur Room)',
                      prefixIcon: Icon(Icons.home_rounded),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (_hasSavedHome) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Saved Coordinates: ${(_profile['homeLat'] as num).toStringAsFixed(5)}, ${(_profile['homeLng'] as num).toStringAsFixed(5)}',
                      style: TextStyle(
                          fontSize: 11,
                          color: widget.accentColor,
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: widget.accentColor,
                        foregroundColor: _btnFg(widget.accentColor),
                      ),
                      onPressed: _openInteractiveHomePicker,
                      icon: const Icon(Icons.edit_location_alt_rounded,
                          size: 18),
                      label: Text(
                        _hasSavedHome
                            ? 'Adjust Home/Room Pin on Map'
                            : 'Select Home/Room Location on Map',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Full Name *',
                prefixIcon: Icon(Icons.person_rounded),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Mobile Number',
                prefixIcon: Icon(Icons.phone_android_rounded),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            const Text('Select Vehicle Type',
                style: TextStyle(fontSize: 12, color: kBrandIceBlue)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 7,
              runSpacing: 4,
              children: kVehicleOptions.map((v) {
                final selected = _profile['vehicleType'] == v;
                return ChoiceChip(
                  avatar: Icon(getVehicleIcon(v),
                      size: 15,
                      color:
                          selected ? widget.accentColor : kBrandInactiveNav),
                  label: Text(v, style: const TextStyle(fontSize: 12)),
                  selected: selected,
                  selectedColor: widget.accentColor.withOpacity(0.25),
                  onSelected: (_) {
                    setState(() {
                      _profile['vehicleType'] = v;
                      gActiveVehicleType = v;
                      if (isElectricVehicle(v)) {
                        _mileageCtrl.text = '60';
                        _fuelCostCtrl.text = '30';
                      } else if (isNonFuelCycle(v)) {
                        _mileageCtrl.text = '0';
                        _fuelCostCtrl.text = '0';
                      } else {
                        _mileageCtrl.text = '45';
                        _fuelCostCtrl.text = '105';
                      }
                    });
                    _onVehicleChanged();
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _vehicleNoCtrl,
              decoration: const InputDecoration(
                labelText: 'Vehicle Number (Optional)',
                prefixIcon: Icon(Icons.confirmation_number_rounded),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),

            if (!isCycle) ...[
              Text(
                isEv
                    ? 'EV Charging & Range Calculator'
                    : 'Fuel Mileage & Price Calculator',
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _mileageCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText:
                            isEv ? 'KM per Full Charge' : 'Mileage (KM/L)',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _fuelCostCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        prefixText: '₹ ',
                        labelText:
                            isEv ? 'Full Charge Cost' : 'Fuel Price / L',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: widget.accentColor.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Auto Calculated Cost: ₹${livePerKm.toStringAsFixed(2)} per km',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: widget.accentColor),
                ),
              ),
              const SizedBox(height: 12),
            ],

            const Text('Blood Group (Used in SOS)',
                style: TextStyle(fontSize: 12, color: kBrandIceBlue)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: ['A+', 'A-', 'B+', 'B-', 'O+', 'O-', 'AB+', 'AB-']
                  .map((bg) {
                final selected = _profile['bloodGroup'] == bg;
                return ChoiceChip(
                  label: Text(bg, style: const TextStyle(fontSize: 12)),
                  selected: selected,
                  selectedColor: Colors.red.withOpacity(0.25),
                  onSelected: (_) =>
                      setState(() => _profile['bloodGroup'] = bg),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _emergencyCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Emergency Contact Number (Family/Friend)',
                prefixIcon:
                    Icon(Icons.emergency_rounded, color: Colors.redAccent),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _goalKmCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Daily Goal (KM)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _speedLimitCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Speed Limit (km/h)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _serviceKmCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Service (KM)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: widget.accentColor,
                  foregroundColor: _btnFg(widget.accentColor),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _saveProfile,
                icon: const Icon(Icons.save_rounded),
                label: const Text('Save Rider Profile',
                    style:
                        TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingsTab(bool isDark, Color cardColor, Color innerColor) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(18),
              border: isDark
                  ? Border.all(color: kBrandNavBlue, width: 1)
                  : null,
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 10)
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t('appearance_voice'),
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.bubble_chart_rounded,
                      color: widget.accentColor),
                  title: Text(t('floating_bubble')),
                  subtitle: const Text(
                      'Shows Home KM, Running KM & Live Speed • Drag to X'),
                  trailing: Switch(
                    value: _bubbleEnabled,
                    onChanged: (val) async {
                      setState(() => _bubbleEnabled = val);
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setBool('bubble_enabled', val);
                      if (val) {
                        await _ensureOverlayPermissionPrompt();
                      } else {
                        await _hideFloatingBubble();
                      }
                    },
                  ),
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.record_voice_over_rounded,
                      color: widget.accentColor),
                  title: Text(t('voice_alerts')),
                  subtitle: Text(
                      'Every ${_voiceIntervalKm % 1 == 0 ? _voiceIntervalKm.toInt() : _voiceIntervalKm} km + Over-Speed Alert'),
                  trailing: Switch(
                    value: _voiceAlertsEnabled,
                    onChanged: (val) async {
                      setState(() => _voiceAlertsEnabled = val);
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setBool('voice_alerts', val);
                      if (val) _speakVoice(_voicePhraseStart());
                    },
                  ),
                ),
                if (_voiceAlertsEnabled) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(t('voice_interval'),
                            style: const TextStyle(fontSize: 13)),
                        DropdownButton<double>(
                          value: _voiceIntervalKm,
                          underline: const SizedBox(),
                          items: [0.5, 1.0, 2.0, 5.0, 10.0]
                              .map((v) => DropdownMenuItem(
                                    value: v,
                                    child: Text(
                                        '${v % 1 == 0 ? v.toInt() : v} km'),
                                  ))
                              .toList(),
                          onChanged: (val) async {
                            if (val != null) {
                              setState(() => _voiceIntervalKm = val);
                              final prefs =
                                  await SharedPreferences.getInstance();
                              await prefs.setDouble('voice_interval_km', val);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(t('voice_select'),
                            style: const TextStyle(fontSize: 13)),
                      ),
                      if (_availableVoices.isNotEmpty)
                        DropdownButton<String>(
                          value: _availableVoices.any(
                                  (v) => v['name'] == _selectedVoiceName)
                              ? _selectedVoiceName
                              : _availableVoices.first['name'],
                          underline: const SizedBox(),
                          items: _availableVoices.map((v) {
                            final String loc = v['locale'].toString();
                            final int idx = _availableVoices.indexOf(v) + 1;
                            return DropdownMenuItem(
                              value: v['name'].toString(),
                              child: Text('Voice $idx ($loc)',
                                  style: const TextStyle(fontSize: 12)),
                            );
                          }).toList(),
                          onChanged: (val) async {
                            if (val != null) {
                              setState(() => _selectedVoiceName = val);
                              final prefs =
                                  await SharedPreferences.getInstance();
                              await prefs.setString('voice_name', val);
                              final match = _availableVoices
                                  .firstWhere((e) => e['name'] == val);
                              await _tts.setVoice({
                                'name': match['name'],
                                'locale': match['locale'],
                              });
                              _speakVoice(_voicePhraseMilestone('1'));
                            }
                          },
                        ),
                      IconButton(
                        tooltip: 'Test Voice',
                        icon: Icon(Icons.volume_up_rounded,
                            color: widget.accentColor),
                        onPressed: () =>
                            _speakVoice(_voicePhraseMilestone('1')),
                      ),
                    ],
                  ),
                ],
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(isDark ? Icons.dark_mode : Icons.light_mode,
                      color: widget.accentColor),
                  title: Text(t('theme_title')),
                  subtitle: Text(
                      isDark ? 'Midnight Navy (Brand)' : 'Light Mode Active'),
                  trailing: Switch(
                    value: isDark,
                    onChanged: (_) =>
                        widget.onToggleTheme(Theme.of(context).brightness),
                  ),
                ),
                const Divider(),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(t('accent_color'),
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600)),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        minimumSize: const Size(0, 28),
                        side: BorderSide(color: widget.accentColor),
                      ),
                      onPressed: widget.onResetBrandTheme,
                      icon: Icon(Icons.restore_rounded,
                          size: 15, color: widget.accentColor),
                      label: Text('Default',
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: widget.accentColor)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  children: List.generate(kAccentColors.length, (idx) {
                    final selected = idx == widget.colorIndex;
                    return GestureDetector(
                      onTap: () => widget.onSelectColor(idx),
                      child: Container(
                        width: selected ? 36 : 30,
                        height: selected ? 36 : 30,
                        decoration: BoxDecoration(
                          color: kAccentColors[idx],
                          shape: BoxShape.circle,
                          boxShadow: selected
                              ? [
                                  BoxShadow(
                                      color: kAccentColors[idx]
                                          .withOpacity(0.55),
                                      blurRadius: 6)
                                ]
                              : null,
                          border: selected
                              ? Border.all(
                                  color: isDark ? Colors.white : Colors.black,
                                  width: 2.5)
                              : null,
                        ),
                        child: selected
                            ? Icon(Icons.check,
                                color: _btnFg(kAccentColors[idx]), size: 16)
                            : null,
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 12),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.translate_rounded,
                      color: widget.accentColor),
                  title: Text(t('app_lang')),
                  subtitle:
                      Text(kTranslations[widget.lang]?['name'] ?? 'English'),
                  trailing: DropdownButton<String>(
                    value: widget.lang,
                    underline: const SizedBox(),
                    items: kTranslations.entries
                        .map((e) => DropdownMenuItem(
                            value: e.key, child: Text(e.value['name']!)))
                        .toList(),
                    onChanged: (val) async {
                      if (val != null) {
                        widget.onSelectLang(val);
                        await _configureTtsForLanguage(val);
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(18),
              border: isDark
                  ? Border.all(color: kBrandNavBlue, width: 1)
                  : null,
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 10)
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t('data_updates'),
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.system_update_rounded,
                      color: widget.accentColor),
                  title: Text(t('check_update')),
                  subtitle: const Text('Current: $kAppVersion'),
                  trailing: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: widget.accentColor,
                      foregroundColor: _btnFg(widget.accentColor),
                    ),
                    onPressed: () => _checkForAppUpdate(manual: true),
                    child: const Text('Check',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.delete_forever_rounded,
                      color: Colors.redAccent),
                  title: Text(t('clear_all')),
                  subtitle: const Text(
                      'Deletes all trips & parking from app and device backup'),
                  trailing: TextButton(
                    onPressed: _trips.isEmpty && _parkingSpots.isEmpty
                        ? null
                        : _clearAllData,
                    child: Text(t('confirm'),
                        style: const TextStyle(color: Colors.redAccent)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(18),
              border: isDark
                  ? Border.all(color: kBrandNavBlue, width: 1)
                  : null,
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 10)
              ],
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: widget.accentColor, width: 2.5),
                  ),
                  child: const CircleAvatar(
                    radius: 40,
                    backgroundImage: AssetImage('developer.jpg'),
                  ),
                ),
                const SizedBox(height: 10),
                const Text('Developed by Riju De',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const Text(kAppVersion,
                    style: TextStyle(fontSize: 12, color: kBrandIceBlue)),
                const SizedBox(height: 14),

                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: innerColor,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: widget.accentColor.withOpacity(0.35)),
                  ),
                  child: Column(
                    children: [
                      Text(t('share_app_title'),
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(color: widget.accentColor),
                                foregroundColor: widget.accentColor,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: () async {
                                await Clipboard.setData(const ClipboardData(
                                    text: kDirectApkDownloadUrl));
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content: Text(
                                            'App download link copied to clipboard!')),
                                  );
                                }
                              },
                              icon: const Icon(Icons.copy_rounded, size: 16),
                              label: Text(t('copy_link'),
                                  style: const TextStyle(fontSize: 12)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: widget.accentColor,
                                foregroundColor: _btnFg(widget.accentColor),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: () {
                                Share.share(
                                  '🚴 Download *Journey Tracker ($kAppVersion)* — Track your rides, distance, earnings & nearby utilities!\n\nDownload APK: $kDirectApkDownloadUrl',
                                );
                              },
                              icon: const Icon(Icons.share_rounded, size: 16),
                              label: Text(t('share_via'),
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _roundSocialButton(
                      icon: Icons.camera_alt_rounded,
                      color: const Color(0xFFE1306C),
                      label: 'Instagram',
                      onTap: () => openExternalLink(
                          'https://www.instagram.com/_riju_de/'),
                    ),
                    _roundSocialButton(
                      icon: Icons.facebook_rounded,
                      color: const Color(0xFF1877F2),
                      label: 'Facebook',
                      onTap: () => openExternalLink(
                          'https://www.facebook.com/share/1EkPYfoepD/'),
                    ),
                    _roundSocialButton(
                      icon: Icons.play_circle_fill_rounded,
                      color: const Color(0xFFFF0000),
                      label: 'YouTube',
                      onTap: () =>
                          openExternalLink('https://www.youtube.com/@riju_de'),
                    ),
                    _roundSocialButton(
                      icon: Icons.email_rounded,
                      color: const Color(0xFFEA4335),
                      label: 'Gmail',
                      onTap: () =>
                          openExternalLink('mailto:rijude2002@gmail.com'),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: widget.accentColor,
                      foregroundColor: _btnFg(widget.accentColor),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _showDonateDialog,
                    icon: const Icon(Icons.coffee_rounded),
                    label: const Text('Buy Me a Coffee / Donate (UPI)',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ],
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
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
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
                  style: const TextStyle(fontSize: 9, color: kBrandIceBlue),
                ),
                const SizedBox(height: 3),
                Container(
                  width: data.length > 8 ? 10 : 18,
                  height: barHeight,
                  decoration: BoxDecoration(
                    color: km > 0
                        ? widget.accentColor
                        : kBrandNavBlue.withOpacity(0.5),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                const SizedBox(height: 5),
                Text(d['label'],
                    style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: kBrandIceBlue)),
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
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
        child: Column(
          children: [
            Text(val,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: widget.accentColor)),
            const SizedBox(height: 2),
            Text(lbl,
                style: const TextStyle(fontSize: 11, color: kBrandIceBlue)),
          ],
        ),
      ),
    );
  }
}

class _HomeMapPickerScreen extends StatefulWidget {
  final LatLng initialPos;
  final Color accentColor;
  final String langCode;

  const _HomeMapPickerScreen({
    required this.initialPos,
    required this.accentColor,
    required this.langCode,
  });

  @override
  State<_HomeMapPickerScreen> createState() => _HomeMapPickerScreenState();
}

class _HomeMapPickerScreenState extends State<_HomeMapPickerScreen> {
  final MapController _mapCtrl = MapController();
  late LatLng _selectedCenter;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    _selectedCenter = widget.initialPos;
  }

  Future<void> _moveToCurrentGps() async {
    setState(() => _locating = true);
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          timeLimit: Duration(seconds: 7),
        ),
      );
      final target = LatLng(pos.latitude, pos.longitude);
      setState(() => _selectedCenter = target);
      _mapCtrl.move(target, 17.5);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not fetch GPS position.')),
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color fg = widget.accentColor.computeLuminance() > 0.45
        ? kBrandMidnightNavy
        : kBrandPureWhite;

    return Scaffold(
      appBar: AppBar(title: const Text('Set Home / Room Pin')),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapCtrl,
            options: MapOptions(
              initialCenter: _selectedCenter,
              initialZoom: 16.5,
              onPositionChanged: (pos, _) {
                if (pos.center != null) {
                  setState(() => _selectedCenter = pos.center!);
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate:
                    'https://mt1.google.com/vt/lyrs=m&hl=${widget.langCode}&x={x}&y={y}&z={z}',
                userAgentPackageName: 'com.rijude.journey_tracker',
              ),
            ],
          ),

          IgnorePointer(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 36),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: kBrandMidnightNavy,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: widget.accentColor),
                      ),
                      child: const Text(
                        'Move map to adjust pin',
                        style: TextStyle(
                            color: kBrandPureWhite,
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                    Icon(Icons.location_on_rounded,
                        size: 46, color: widget.accentColor),
                  ],
                ),
              ),
            ),
          ),

          Positioned(
            bottom: 16,
            left: 16,
            right: 16,
            child: Card(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18)),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Pin: ${_selectedCenter.latitude.toStringAsFixed(5)}, ${_selectedCenter.longitude.toStringAsFixed(5)}',
                      style: const TextStyle(
                          fontSize: 12, color: kBrandIceBlue),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: widget.accentColor),
                              foregroundColor: widget.accentColor,
                              padding:
                                  const EdgeInsets.symmetric(vertical: 12),
                            ),
                            onPressed: _locating ? null : _moveToCurrentGps,
                            icon: const Icon(Icons.my_location_rounded,
                                size: 18),
                            label: Text(
                              _locating ? 'Locating...' : 'Use Current GPS',
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: widget.accentColor,
                              foregroundColor: fg,
                              padding:
                                  const EdgeInsets.symmetric(vertical: 12),
                            ),
                            onPressed: () =>
                                Navigator.pop(context, _selectedCenter),
                            icon: const Icon(Icons.check_circle_rounded,
                                size: 18),
                            label: const Text(
                              'Confirm Pin',
                              style: TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ImageCropDialog extends StatefulWidget {
  final Uint8List imageBytes;
  final Color accentColor;

  const _ImageCropDialog({
    required this.imageBytes,
    required this.accentColor,
  });

  @override
  State<_ImageCropDialog> createState() => _ImageCropDialogState();
}

class _ImageCropDialogState extends State<_ImageCropDialog> {
  final GlobalKey _cropKey = GlobalKey();
  bool _saving = false;

  Future<void> _captureCropped() async {
    setState(() => _saving = true);
    try {
      final boundary =
          _cropKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary != null) {
        final ui.Image image = await boundary.toImage(pixelRatio: 2.0);
        final ByteData? byteData =
            await image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData != null && mounted) {
          Navigator.pop(context, byteData.buffer.asUint8List());
          return;
        }
      }
    } catch (_) {}
    if (mounted) Navigator.pop(context, widget.imageBytes);
  }

  @override
  Widget build(BuildContext context) {
    final Color fg = widget.accentColor.computeLuminance() > 0.45
        ? kBrandMidnightNavy
        : kBrandPureWhite;
    return AlertDialog(
      title: const Text('Crop Profile Photo', style: TextStyle(fontSize: 16)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Pinch to zoom & drag to fit your face inside the circle:',
              style: TextStyle(fontSize: 12, color: kBrandIceBlue)),
          const SizedBox(height: 14),
          ClipOval(
            child: RepaintBoundary(
              key: _cropKey,
              child: Container(
                width: 220,
                height: 220,
                color: Colors.black,
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4.5,
                  boundaryMargin: const EdgeInsets.all(60),
                  child: Image.memory(widget.imageBytes, fit: BoxFit.cover),
                ),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
              backgroundColor: widget.accentColor, foregroundColor: fg),
          onPressed: _saving ? null : _captureCropped,
          icon: const Icon(Icons.check_rounded, size: 18),
          label: Text(_saving ? 'Saving...' : 'Crop & Set',
              style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }
}

class _CashbookScreen extends StatefulWidget {
  final List<TripData> earnings;
  final List<TripData> trips;
  final double activeKm;
  final double costPerKm;
  final Color accentColor;
  final VoidCallback onAdd;
  final Function(TripData) onEdit;
  final Function(int) onDelete;

  const _CashbookScreen({
    required this.earnings,
    required this.trips,
    required this.activeKm,
    required this.costPerKm,
    required this.accentColor,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<_CashbookScreen> createState() => _CashbookScreenState();
}

class _CashbookScreenState extends State<_CashbookScreen> {
  String _period = 'daily';

  bool _matchesPeriod(DateTime d) {
    final now = DateTime.now();
    if (_period == 'daily') {
      return d.year == now.year && d.month == now.month && d.day == now.day;
    } else if (_period == 'weekly') {
      return now.difference(d).inDays < 7;
    } else if (_period == 'monthly') {
      return d.year == now.year && d.month == now.month;
    } else {
      return d.year == now.year;
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color fg = widget.accentColor.computeLuminance() > 0.45
        ? kBrandMidnightNavy
        : kBrandPureWhite;

    final filteredEarnings = widget.earnings
        .where((e) => _matchesPeriod(DateTime.parse(e['dateISO'])))
        .toList();

    double totalCod = 0.0;
    double totalOnline = 0.0;
    for (final e in filteredEarnings) {
      totalCod += (e['cod'] as num).toDouble();
      totalOnline += (e['online'] as num).toDouble();
    }

    double periodKm = widget.activeKm;
    for (final tr in widget.trips) {
      if (_matchesPeriod(DateTime.parse(tr['dateISO']))) {
        periodKm += (tr['distanceKm'] as num).toDouble();
      }
    }
    final double fuelCost = periodKm * widget.costPerKm;
    final double netProfit = (totalCod + totalOnline) - fuelCost;

    return Scaffold(
      appBar: AppBar(title: const Text('Earnings & Cashbook')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: widget.accentColor,
        foregroundColor: fg,
        onPressed: () {
          widget.onAdd();
          setState(() {});
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Earning',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: ['daily', 'weekly', 'monthly', 'yearly'].map((p) {
                final active = _period == p;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _period = p),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        color: active
                            ? widget.accentColor
                            : Theme.of(context).cardColor,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        p[0].toUpperCase() + p.substring(1),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: active ? fg : kBrandIceBlue,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Card(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _stat('₹${totalCod.toStringAsFixed(0)}', 'COD Cash',
                            widget.accentColor),
                        _stat('₹${totalOnline.toStringAsFixed(0)}',
                            'Online Pay', Colors.lightBlueAccent),
                        _stat('₹${fuelCost.toStringAsFixed(0)}', 'Fuel/Charge',
                            kBrandVibrantOrange),
                      ],
                    ),
                    const Divider(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Net Profit (After Cost):',
                            style: TextStyle(
                                fontSize: 14, fontWeight: FontWeight.bold)),
                        Text(
                          '₹${netProfit.toStringAsFixed(0)}',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: netProfit >= 0
                                  ? Colors.greenAccent
                                  : Colors.redAccent),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: filteredEarnings.isEmpty
                  ? const Center(
                      child: Text('No earnings added for this period.',
                          style: TextStyle(color: kBrandIceBlue)))
                  : ListView.builder(
                      itemCount: filteredEarnings.length,
                      itemBuilder: (_, i) {
                        final item = filteredEarnings[i];
                        final d = DateTime.parse(item['dateISO']);
                        final double cod = (item['cod'] as num).toDouble();
                        final double onl = (item['online'] as num).toDouble();
                        final String note = (item['note'] ?? '').toString();

                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor:
                                  widget.accentColor.withOpacity(0.18),
                              child: Icon(Icons.currency_rupee_rounded,
                                  color: widget.accentColor),
                            ),
                            title: Text(
                              'COD: ₹${cod.toStringAsFixed(0)}  •  Online: ₹${onl.toStringAsFixed(0)}',
                              style: const TextStyle(
                                  fontSize: 13.5, fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              '${DateFormat('dd MMM, hh:mm a').format(d)}${note.isNotEmpty ? ' • $note' : ''}',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: Icon(Icons.edit_rounded,
                                      size: 19, color: widget.accentColor),
                                  onPressed: () {
                                    widget.onEdit(item);
                                    setState(() {});
                                  },
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded,
                                      size: 20, color: Colors.redAccent),
                                  onPressed: () {
                                    widget.onDelete(item['id']);
                                    setState(() {});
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
      ),
    );
  }

  Widget _stat(String val, String lbl, Color c) {
    return Column(
      children: [
        Text(val,
            style:
                TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: c)),
        const SizedBox(height: 2),
        Text(lbl, style: const TextStyle(fontSize: 11, color: kBrandIceBlue)),
      ],
    );
  }
}

class _NearbyTabView extends StatefulWidget {
  final Color accentColor;
  final bool isDark;
  final String langCode;
  final double? initialLat;
  final double? initialLng;
  final String searchHint;
  final String allInMapsLabel;

  const _NearbyTabView({
    required this.accentColor,
    required this.isDark,
    required this.langCode,
    this.initialLat,
    this.initialLng,
    required this.searchHint,
    required this.allInMapsLabel,
  });

  @override
  State<_NearbyTabView> createState() => _NearbyTabViewState();
}

class _NearbyTabViewState extends State<_NearbyTabView> {
  final MapController _mapCtrl = MapController();
  final TextEditingController _searchCtrl = TextEditingController();

  static const List<TripData> _categories = [
    {
      'id': 'atm',
      'label': 'ATM',
      'search': 'ATM',
      'icon': Icons.atm_rounded,
      'color': Color(0xFF0284C7),
    },
    {
      'id': 'petrol',
      'label': 'Petrol Pump',
      'search': 'Petrol Pump',
      'icon': Icons.local_gas_station_rounded,
      'color': Color(0xFFFF9700),
    },
    {
      'id': 'charging',
      'label': 'EV Charging',
      'search': 'EV Charging Station',
      'icon': Icons.ev_station_rounded,
      'color': Color(0xFF16A34A),
    },
    {
      'id': 'hospital',
      'label': 'Hospital',
      'search': 'Hospital',
      'icon': Icons.local_hospital_rounded,
      'color': Color(0xFFE11D48),
    },
    {
      'id': 'medical',
      'label': 'Medical Shop',
      'search': 'Medical Shop Pharmacy',
      'icon': Icons.local_pharmacy_rounded,
      'color': Color(0xFFDC2626),
    },
    {
      'id': 'toilet',
      'label': 'Pay & Use',
      'search': 'Public Toilet Pay and Use',
      'icon': Icons.wc_rounded,
      'color': Color(0xFF7C3AED),
    },
    {
      'id': 'water',
      'label': 'Water Pump',
      'search': 'Drinking Water Tap',
      'icon': Icons.water_drop_rounded,
      'color': Color(0xFF0891B2),
    },
  ];

  final Map<String, List<TripData>> _cache = {};

  String _selectedCatId = 'atm';
  String _customSearchLabel = '';
  double? _userLat;
  double? _userLng;
  bool _loading = false;
  bool _useGoogleTiles = true;
  double _rotation = 0.0;
  List<TripData> _places = [];
  TripData? _tappedPlace;

  @override
  void initState() {
    super.initState();
    _userLat = widget.initialLat;
    _userLng = widget.initialLng;
    _initLocationAndFetch();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  TripData get _activeCat =>
      _categories.firstWhere((c) => c['id'] == _selectedCatId);

  Future<void> _initLocationAndFetch() async {
    setState(() => _loading = true);
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 6),
        ),
      );
      _userLat = pos.latitude;
      _userLng = pos.longitude;
    } catch (_) {}

    if (_userLat != null && _userLng != null) {
      await _fetchNearbyPlaces(_selectedCatId);
    } else {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _buildOverpassQuery(String catId, double lat, double lng) {
    switch (catId) {
      case 'atm':
        return '[out:json][timeout:8];(node["amenity"="atm"](around:3000,$lat,$lng);way["amenity"="atm"](around:3000,$lat,$lng);node["amenity"="bank"](around:3000,$lat,$lng););out center 25;';
      case 'petrol':
        return '[out:json][timeout:8];(node["amenity"="fuel"](around:4000,$lat,$lng);way["amenity"="fuel"](around:4000,$lat,$lng););out center 25;';
      case 'charging':
        return '[out:json][timeout:8];(node["amenity"="charging_station"](around:6000,$lat,$lng);way["amenity"="charging_station"](around:6000,$lat,$lng););out center 25;';
      case 'hospital':
        return '[out:json][timeout:8];(node["amenity"="hospital"](around:4500,$lat,$lng);way["amenity"="hospital"](around:4500,$lat,$lng);node["amenity"="clinic"](around:4500,$lat,$lng););out center 25;';
      case 'medical':
        return '[out:json][timeout:8];(node["amenity"="pharmacy"](around:3000,$lat,$lng);way["amenity"="pharmacy"](around:3000,$lat,$lng);node["shop"="chemist"](around:3000,$lat,$lng););out center 25;';
      case 'toilet':
        return '[out:json][timeout:8];(node["amenity"="toilets"](around:3500,$lat,$lng);way["amenity"="toilets"](around:3500,$lat,$lng););out center 25;';
      case 'water':
      default:
        return '[out:json][timeout:8];(node["amenity"="drinking_water"](around:3500,$lat,$lng);node["man_made"="water_tap"](around:3500,$lat,$lng);node["man_made"="water_well"](around:3500,$lat,$lng);node["amenity"="water_point"](around:3500,$lat,$lng););out center 25;';
    }
  }

  Future<List<TripData>> _queryOverpassFast(
      String endpoint, String query, TripData cat) async {
    final List<TripData> found = [];
    try {
      final client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 6);
      final req = await client.postUrl(Uri.parse(endpoint));
      req.headers.set('Content-Type', 'application/x-www-form-urlencoded');
      req.headers.set('User-Agent', 'JourneyTrackerApp/$kCurrentVersion');
      req.write('data=${Uri.encodeComponent(query)}');

      final res = await req.close().timeout(const Duration(seconds: 7));
      if (res.statusCode == 200) {
        final body = await res.transform(utf8.decoder).join();
        final TripData decoded = jsonDecode(body);
        final List elements = (decoded['elements'] as List?) ?? [];

        for (final el in elements) {
          double? pLat;
          double? pLng;
          if (el['lat'] != null && el['lon'] != null) {
            pLat = (el['lat'] as num).toDouble();
            pLng = (el['lon'] as num).toDouble();
          } else if (el['center'] != null) {
            pLat = (el['center']['lat'] as num).toDouble();
            pLng = (el['center']['lon'] as num).toDouble();
          }
          if (pLat != null && pLng != null) {
            final tags = (el['tags'] as TripData?) ?? {};
            final rawName =
                (tags['name'] ?? tags['brand'] ?? tags['operator'] ?? '')
                    .toString()
                    .trim();
            final street = (tags['addr:street'] ?? tags['addr:suburb'] ?? '')
                .toString()
                .trim();
            final straightM =
                Geolocator.distanceBetween(_userLat!, _userLng!, pLat, pLng);

            found.add({
              'name': rawName.isNotEmpty
                  ? rawName
                  : '${cat['label']}${street.isNotEmpty ? ' ($street)' : ''}',
              'lat': pLat,
              'lng': pLng,
              'straightMeters': straightM,
              'roadMeters': straightM * 1.28,
            });
          }
        }
      }
      client.close();
    } catch (_) {}
    return found;
  }

  Future<List<TripData>> _queryNominatimFast(
      String searchWord, String fallbackLabel) async {
    final List<TripData> found = [];
    try {
      const double delta = 0.045;
      final viewbox =
          '${_userLng! - delta},${_userLat! + delta},${_userLng! + delta},${_userLat! - delta}';
      final uri = Uri.parse(
          'https://nominatim.openstreetmap.org/search?format=json&q=${Uri.encodeComponent(searchWord)}&viewbox=$viewbox&bounded=1&limit=15');
      final client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 6);
      final req = await client.getUrl(uri);
      req.headers.set('User-Agent', 'JourneyTrackerApp/$kCurrentVersion');
      final res = await req.close().timeout(const Duration(seconds: 7));
      if (res.statusCode == 200) {
        final body = await res.transform(utf8.decoder).join();
        final List items = jsonDecode(body);
        for (final it in items) {
          final pLat = double.tryParse(it['lat'].toString());
          final pLng = double.tryParse(it['lon'].toString());
          if (pLat != null && pLng != null) {
            final straightM =
                Geolocator.distanceBetween(_userLat!, _userLng!, pLat, pLng);
            final disp = (it['display_name'] ?? fallbackLabel).toString();
            final shortName = disp.split(',').take(2).join(', ');
            found.add({
              'name': shortName,
              'lat': pLat,
              'lng': pLng,
              'straightMeters': straightM,
              'roadMeters': straightM * 1.28,
            });
          }
        }
      }
      client.close();
    } catch (_) {}
    return found;
  }

  Future<void> _enrichWithRealRoadDistances(List<TripData> places) async {
    if (places.isEmpty || _userLat == null || _userLng == null) return;
    try {
      final coords = <String>['$_userLng,$_userLat'];
      for (final p in places) {
        coords.add('${p['lng']},${p['lat']}');
      }
      final uri = Uri.parse(
          'https://router.project-osrm.org/table/v1/driving/${coords.join(';')}?sources=0&annotations=distance');
      final client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 5);
      final req = await client.getUrl(uri);
      final res = await req.close().timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        final body = await res.transform(utf8.decoder).join();
        final TripData data = jsonDecode(body);
        if (data['distances'] is List &&
            (data['distances'] as List).isNotEmpty) {
          final List row = (data['distances'] as List).first as List;
          for (int i = 0; i < places.length; i++) {
            if (i + 1 < row.length && row[i + 1] != null) {
              final double roadM = (row[i + 1] as num).toDouble();
              if (roadM > 0) {
                places[i]['roadMeters'] = roadM;
              }
            }
          }
        }
      }
      client.close();
    } catch (_) {}
  }

  Future<void> _fetchNearbyPlaces(String catId,
      {bool forceRefresh = false}) async {
    if (_userLat == null || _userLng == null) {
      await _initLocationAndFetch();
      return;
    }

    final cacheKey =
        '${catId}_${_userLat!.toStringAsFixed(3)}_${_userLng!.toStringAsFixed(3)}';

    if (!forceRefresh && _cache.containsKey(cacheKey)) {
      setState(() {
        _selectedCatId = catId;
        _customSearchLabel = '';
        _tappedPlace = null;
        _places = _cache[cacheKey]!;
        _loading = false;
      });
      if (_places.isNotEmpty) {
        _mapCtrl.move(
            LatLng(_places.first['lat'] as double,
                _places.first['lng'] as double),
            15.0);
      }
      return;
    }

    setState(() {
      _selectedCatId = catId;
      _customSearchLabel = '';
      _tappedPlace = null;
      _loading = true;
      _places = [];
    });

    final cat = _activeCat;
    final query = _buildOverpassQuery(catId, _userLat!, _userLng!);

    final results = await Future.wait([
      _queryOverpassFast('https://overpass-api.de/api/interpreter', query, cat),
      _queryNominatimFast(cat['search'].toString(), cat['label'].toString()),
    ]);

    final List<TripData> combined = [...results[0], ...results[1]];
    final Set<String> seenCoords = {};
    final List<TripData> unique = [];

    for (final item in combined) {
      final key =
          '${(item['lat'] as double).toStringAsFixed(4)},${(item['lng'] as double).toStringAsFixed(4)}';
      if (!seenCoords.contains(key)) {
        seenCoords.add(key);
        unique.add(item);
      }
    }

    unique.sort((a, b) => (a['straightMeters'] as double)
        .compareTo(b['straightMeters'] as double));

    final topCandidates = unique.take(12).toList();
    await _enrichWithRealRoadDistances(topCandidates);

    topCandidates.sort((a, b) =>
        (a['roadMeters'] as double).compareTo(b['roadMeters'] as double));

    _cache[cacheKey] = topCandidates;

    if (mounted) {
      setState(() {
        _places = topCandidates;
        _loading = false;
      });
      if (_places.isNotEmpty) {
        _mapCtrl.move(
            LatLng(_places.first['lat'] as double,
                _places.first['lng'] as double),
            15.0);
      } else if (_userLat != null && _userLng != null) {
        _mapCtrl.move(LatLng(_userLat!, _userLng!), 15.0);
      }
    }
  }

  Future<void> _searchCustomOnMap(String queryText) async {
    final q = queryText.trim();
    if (q.isEmpty) return;
    FocusScope.of(context).unfocus();

    if (_userLat == null || _userLng == null) {
      await _initLocationAndFetch();
      if (_userLat == null || _userLng == null) return;
    }

    setState(() {
      _customSearchLabel = q;
      _tappedPlace = null;
      _loading = true;
      _places = [];
    });

    final found = await _queryNominatimFast(q, q);
    found.sort((a, b) => (a['straightMeters'] as double)
        .compareTo(b['straightMeters'] as double));

    final topList = found.take(12).toList();
    await _enrichWithRealRoadDistances(topList);
    topList.sort((a, b) =>
        (a['roadMeters'] as double).compareTo(b['roadMeters'] as double));

    if (mounted) {
      setState(() {
        _places = topList;
        _loading = false;
      });
      if (_places.isNotEmpty) {
        _mapCtrl.move(
            LatLng(_places.first['lat'] as double,
                _places.first['lng'] as double),
            15.0);
      }
    }
  }

  String _formatDist(double meters) {
    if (meters < 1000) {
      return '${meters.round()} m';
    }
    return '${(meters / 1000.0).toStringAsFixed(1)} km';
  }

  @override
  Widget build(BuildContext context) {
    final cat = _activeCat;
    final Color catColor = _customSearchLabel.isNotEmpty
        ? widget.accentColor
        : (cat['color'] as Color);
    final IconData catIcon = _customSearchLabel.isNotEmpty
        ? Icons.place_rounded
        : (cat['icon'] as IconData);
    final cardColor = widget.isDark ? kBrandDeepRoyalBlue : Colors.white;

    final List<Marker> markers = [];
    if (_userLat != null && _userLng != null) {
      markers.add(
        Marker(
          point: LatLng(_userLat!, _userLng!),
          width: 44,
          height: 44,
          child: Container(
            decoration: BoxDecoration(
              color: widget.accentColor.withOpacity(0.28),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: widget.accentColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: kBrandMidnightNavy, width: 3),
                ),
              ),
            ),
          ),
        ),
      );
    }

    for (final p in _places) {
      final bool isSelected = _tappedPlace == p;
      markers.add(
        Marker(
          point: LatLng(p['lat'] as double, p['lng'] as double),
          width: isSelected ? 50 : 42,
          height: isSelected ? 50 : 42,
          child: GestureDetector(
            onTap: () => setState(() => _tappedPlace = p),
            child: Container(
              decoration: BoxDecoration(
                color: isSelected ? kBrandMidnightNavy : catColor,
                shape: BoxShape.circle,
                border: Border.all(
                    color: isSelected ? widget.accentColor : Colors.white,
                    width: 2.5),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.35), blurRadius: 5)
                ],
              ),
              child: Icon(catIcon, color: Colors.white, size: 20),
            ),
          ),
        ),
      );
    }

    final String googleTileUrl =
        'https://mt1.google.com/vt/lyrs=m&hl=${widget.langCode}&x={x}&y={y}&z={z}';
    const String streetTileUrl =
        'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}';

    final topList = _places.take(8).toList();
    final String activeTitle = _customSearchLabel.isNotEmpty
        ? _customSearchLabel
        : cat['label'].toString();
    final String activeQuery = _customSearchLabel.isNotEmpty
        ? _customSearchLabel
        : cat['search'].toString();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
          child: SizedBox(
            height: 40,
            child: TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              onSubmitted: _searchCustomOnMap,
              decoration: InputDecoration(
                hintText: widget.searchHint,
                hintStyle: const TextStyle(fontSize: 12),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                  onPressed: () => _searchCustomOnMap(_searchCtrl.text),
                ),
                filled: true,
                fillColor: cardColor,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        ),

        SizedBox(
          height: 44,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            scrollDirection: Axis.horizontal,
            itemCount: _categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, idx) {
              final item = _categories[idx];
              final selected = _customSearchLabel.isEmpty &&
                  item['id'] == _selectedCatId;
              final Color cColor = item['color'] as Color;
              return FilterChip(
                selected: selected,
                showCheckmark: false,
                avatar: Icon(item['icon'] as IconData,
                    size: 16, color: selected ? Colors.white : cColor),
                label: Text(
                  item['label'],
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: selected ? Colors.white : null,
                  ),
                ),
                selectedColor: cColor,
                onSelected: (_) {
                  _searchCtrl.clear();
                  _fetchNearbyPlaces(item['id']);
                },
              );
            },
          ),
        ),

        Expanded(
          flex: 5,
          child: Stack(
            children: [
              _userLat == null || _userLng == null
                  ? Center(
                      child: ElevatedButton.icon(
                        onPressed: _initLocationAndFetch,
                        icon: const Icon(Icons.my_location_rounded),
                        label: const Text('Enable GPS to Find Nearby'),
                      ),
                    )
                  : FlutterMap(
                      mapController: _mapCtrl,
                      options: MapOptions(
                        initialCenter: LatLng(_userLat!, _userLng!),
                        initialZoom: 15.0,
                        onTap: (_, __) => setState(() => _tappedPlace = null),
                        onPositionChanged: (_, __) {
                          if (_rotation != _mapCtrl.camera.rotation) {
                            setState(
                                () => _rotation = _mapCtrl.camera.rotation);
                          }
                        },
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: _useGoogleTiles
                              ? googleTileUrl
                              : streetTileUrl,
                          userAgentPackageName: 'com.rijude.journey_tracker',
                        ),
                        MarkerLayer(markers: markers),
                      ],
                    ),
              if (_loading)
                Positioned(
                  top: 12,
                  left: 12,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: widget.accentColor)),
                          const SizedBox(width: 8),
                          const Text('Finding nearest...',
                              style: TextStyle(fontSize: 12)),
                        ],
                      ),
                    ),
                  ),
                ),
              if (_tappedPlace != null)
                Positioned(
                  bottom: 10,
                  left: 12,
                  right: 12,
                  child: Card(
                    elevation: 6,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    child: ListTile(
                      dense: true,
                      leading: CircleAvatar(
                        backgroundColor: catColor,
                        child: Icon(catIcon, color: Colors.white, size: 18),
                      ),
                      title: Text(_tappedPlace!['name'],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 13)),
                      subtitle: Text(
                          'Road distance: ${_formatDist(_tappedPlace!['roadMeters'] as double)}'),
                      trailing: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                            backgroundColor: catColor,
                            foregroundColor: Colors.white),
                        onPressed: () => openGoogleMapsNav(
                            _tappedPlace!['lat'] as double,
                            _tappedPlace!['lng'] as double),
                        icon: const Icon(Icons.directions_rounded, size: 16),
                        label: const Text('Go'),
                      ),
                    ),
                  ),
                ),
              Positioned(
                top: 12,
                right: 12,
                child: Column(
                  children: [
                    _buildCompassButton(_rotation, () {
                      _mapCtrl.rotate(0.0);
                      setState(() => _rotation = 0.0);
                    }, widget.accentColor),
                    const SizedBox(height: 8),
                    FloatingActionButton.small(
                      heroTag: 'mapStyleBtn',
                      tooltip: 'Switch Google / Street Map',
                      backgroundColor: kBrandMidnightNavy,
                      foregroundColor: widget.accentColor,
                      onPressed: () =>
                          setState(() => _useGoogleTiles = !_useGoogleTiles),
                      child: Icon(_useGoogleTiles
                          ? Icons.streetview_rounded
                          : Icons.map_rounded),
                    ),
                    const SizedBox(height: 8),
                    FloatingActionButton.small(
                      heroTag: 'recenterBtn',
                      backgroundColor: kBrandMidnightNavy,
                      foregroundColor: widget.accentColor,
                      onPressed: () {
                        if (_userLat != null && _userLng != null) {
                          _mapCtrl.move(LatLng(_userLat!, _userLng!), 15.5);
                        }
                      },
                      child: const Icon(Icons.my_location_rounded),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        Expanded(
          flex: 4,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(20)),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.15), blurRadius: 8)
              ],
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(catIcon, color: catColor, size: 18),
                        const SizedBox(width: 6),
                        Text(
                          'Nearest $activeTitle (${topList.length})',
                          style: const TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    if (_userLat != null && _userLng != null)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(0, 30)),
                        onPressed: () => openNearestPlaceSearch(
                            activeQuery, _userLat!, _userLng!),
                        icon: const Icon(Icons.open_in_new, size: 14),
                        label: Text(widget.allInMapsLabel,
                            style: const TextStyle(fontSize: 11.5)),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: topList.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _loading
                                    ? 'Finding nearest $activeTitle...'
                                    : 'No $activeTitle mapped nearby.',
                                style: const TextStyle(
                                    fontSize: 12.5, color: kBrandIceBlue),
                              ),
                              if (!_loading &&
                                  _userLat != null &&
                                  _userLng != null)
                                TextButton(
                                  onPressed: () => openNearestPlaceSearch(
                                      activeQuery, _userLat!, _userLng!),
                                  child: Text(
                                      'Search $activeTitle in Google Maps'),
                                ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          itemCount: topList.length,
                          separatorBuilder: (_, __) =>
                              const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final p = topList[i];
                            return ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              onTap: () {
                                setState(() => _tappedPlace = p);
                                _mapCtrl.move(
                                    LatLng(p['lat'] as double,
                                        p['lng'] as double),
                                    16.5);
                              },
                              leading: CircleAvatar(
                                radius: 17,
                                backgroundColor: catColor.withOpacity(0.18),
                                child: Icon(catIcon, color: catColor, size: 18),
                              ),
                              title: Text(
                                p['name'],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                '${_formatDist(p['roadMeters'] as double)} road distance',
                                style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: catColor),
                              ),
                              trailing: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: catColor,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 6),
                                  minimumSize: const Size(0, 32),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10)),
                                ),
                                onPressed: () => openGoogleMapsNav(
                                    p['lat'] as double, p['lng'] as double),
                                icon: const Icon(Icons.directions_rounded,
                                    size: 16),
                                label: const Text('Go',
                                    style: TextStyle(fontSize: 12)),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SosSheetContent extends StatefulWidget {
  final double? lastLat;
  final double? lastLng;
  final TripData profile;
  final Color accentColor;

  const _SosSheetContent({
    this.lastLat,
    this.lastLng,
    required this.profile,
    required this.accentColor,
  });

  @override
  State<_SosSheetContent> createState() => _SosSheetContentState();
}

class _SosSheetContentState extends State<_SosSheetContent> {
  double? _lat;
  double? _lng;
  String _areaName = 'Detecting exact location...';
  String _countryCode = 'IN';
  String _stateName = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _lat = widget.lastLat;
    _lng = widget.lastLng;
    _detectLocationDetails();
  }

  Future<void> _detectLocationDetails() async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 7),
        ),
      );
      _lat = pos.latitude;
      _lng = pos.longitude;
    } catch (_) {}

    if (_lat != null && _lng != null) {
      try {
        final client = HttpClient();
        final uri = Uri.parse(
            'https://nominatim.openstreetmap.org/reverse?format=json&lat=$_lat&lon=$_lng&zoom=16');
        final req = await client.getUrl(uri);
        req.headers.set('User-Agent', 'JourneyTrackerApp/$kCurrentVersion');
        final res = await req.close();
        if (res.statusCode == 200) {
          final body = await res.transform(utf8.decoder).join();
          final TripData data = jsonDecode(body);
          final addr = (data['address'] as TripData?) ?? {};
          final suburb = addr['suburb'] ??
              addr['neighbourhood'] ??
              addr['village'] ??
              addr['town'] ??
              addr['city'] ??
              '';
          final city =
              addr['city'] ?? addr['state_district'] ?? addr['county'] ?? '';
          final state = addr['state'] ?? '';
          final cc = (addr['country_code'] ?? 'in').toString().toUpperCase();

          final parts = [suburb, city, state]
              .where((e) => e.toString().trim().isNotEmpty)
              .toSet()
              .toList();

          if (mounted) {
            setState(() {
              _areaName = parts.isNotEmpty
                  ? parts.join(', ')
                  : (data['display_name'] ?? 'Location Locked');
              _countryCode = cc;
              _stateName = state.toString();
            });
          }
        }
        client.close();
      } catch (_) {
        if (mounted) {
          setState(() => _areaName =
              'GPS: ${_lat!.toStringAsFixed(4)}, ${_lng!.toStringAsFixed(4)}');
        }
      }
    } else {
      if (mounted) setState(() => _areaName = 'GPS signal unavailable');
    }

    if (mounted) setState(() => _loading = false);
  }

  List<TripData> _getRegionalEmergencyContacts() {
    final List<TripData> list = [];
    final String famPhone =
        (widget.profile['emergencyPhone'] ?? '').toString().trim();
    if (famPhone.isNotEmpty) {
      list.add({
        'title': 'Saved Emergency Contact',
        'subtitle': 'Family / Personal SOS Number',
        'number': famPhone,
        'mapQuery': '',
        'icon': Icons.contact_phone_rounded,
        'color': Colors.purple.shade400,
      });
    }

    if (_countryCode == 'US' || _countryCode == 'CA') {
      list.add({
        'title': 'Emergency Police / Fire / Medical',
        'subtitle': 'National 911 Dispatch',
        'number': '911',
        'mapQuery': 'Police Station',
        'icon': Icons.local_police_rounded,
        'color': Colors.blue.shade600,
      });
      return list;
    } else if (_countryCode == 'GB') {
      list.add({
        'title': 'Emergency Services (UK)',
        'subtitle': 'Police, Ambulance & Fire',
        'number': '999',
        'mapQuery': 'Police Station',
        'icon': Icons.local_police_rounded,
        'color': Colors.blue.shade600,
      });
      return list;
    }

    final bool isWestBengal =
        _stateName.toLowerCase().contains('west bengal') ||
            _areaName.toLowerCase().contains('kolkata') ||
            _areaName.toLowerCase().contains('bolpur') ||
            _areaName.toLowerCase().contains('purulia');

    list.addAll([
      {
        'title': 'Nearest Police Station',
        'subtitle': isWestBengal
            ? 'WB / Kolkata Police Control (100)'
            : 'Local Police Control Room (100)',
        'number': '100',
        'mapQuery': 'Police Station',
        'icon': Icons.local_police_rounded,
        'color': Colors.blue.shade600,
      },
      {
        'title': 'Nearest Ambulance / Hospital',
        'subtitle': 'Medical Emergency Response (108)',
        'number': '108',
        'mapQuery': 'Emergency Hospital',
        'icon': Icons.local_hospital_rounded,
        'color': Colors.red.shade600,
      },
      {
        'title': 'Nearest Fire Brigade',
        'subtitle': 'Fire & Rescue Service (101)',
        'number': '101',
        'mapQuery': 'Fire Station',
        'icon': Icons.local_fire_department_rounded,
        'color': kBrandVibrantOrange,
      },
      {
        'title': 'National Emergency & Road Accident',
        'subtitle': isWestBengal
            ? 'All-in-One Helpline (112) / WB Disaster (1070)'
            : 'All-in-One Emergency Helpline (112)',
        'number': '112',
        'mapQuery': 'Traffic Police',
        'icon': Icons.support_agent_rounded,
        'color': Colors.teal.shade600,
      },
    ]);
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final contacts = _getRegionalEmergencyContacts();
    final String rName = (widget.profile['name'] ?? '').toString();
    final String rBlood = (widget.profile['bloodGroup'] ?? '').toString();
    final String rVeh = (widget.profile['vehicleNo'] ?? '').toString();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: kBrandInactiveNav.withOpacity(0.4),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.emergency_share_rounded,
                  color: Colors.red.shade500, size: 26),
              const SizedBox(width: 8),
              const Text('Emergency SOS Contacts',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.red.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.red.withOpacity(0.35)),
            ),
            child: Row(
              children: [
                const Icon(Icons.my_location_rounded,
                    color: Colors.redAccent, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _loading ? 'Detecting nearest services...' : _areaName,
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          ...contacts.map((c) {
            final String mQuery = (c['mapQuery'] ?? '').toString();
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: (c['color'] as Color).withOpacity(0.18),
                      child: Icon(c['icon'] as IconData,
                          color: c['color'] as Color),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(c['title'],
                              style: const TextStyle(
                                  fontSize: 13.5, fontWeight: FontWeight.bold)),
                          Text(c['subtitle'],
                              style: const TextStyle(
                                  fontSize: 11.5, color: kBrandIceBlue)),
                        ],
                      ),
                    ),
                    if (_lat != null && _lng != null && mQuery.isNotEmpty)
                      IconButton(
                        tooltip: 'Nearest on Map',
                        icon: Icon(Icons.near_me_rounded,
                            color: widget.accentColor),
                        onPressed: () =>
                            openNearestPlaceSearch(mQuery, _lat!, _lng!),
                      ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: c['color'] as Color,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => makePhoneCall(c['number']),
                      icon: const Icon(Icons.call_rounded, size: 16),
                      label: Text(c['number'],
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () {
                final locLink = (_lat != null && _lng != null)
                    ? 'https://www.google.com/maps?q=$_lat,$_lng'
                    : 'Location unavailable';
                final extra = [
                  if (rName.isNotEmpty) 'Rider: $rName',
                  if (rBlood.isNotEmpty) 'Blood: $rBlood',
                  if (rVeh.isNotEmpty) 'Vehicle: $rVeh',
                ].join(', ');
                sendEmergencySms(
                    'SOS EMERGENCY! ${extra.isNotEmpty ? '($extra) ' : ''}I need urgent help. Location: $locLink ($_areaName)');
              },
              icon: const Icon(Icons.sms_failed_rounded),
              label: const Text('Send Emergency SOS SMS with Live Location',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }
}

Widget _build3DPin(
    {required Color topColor,
    required Color bottomColor,
    required IconData icon,
    required String label,
    Color textColor = kBrandGoldenYellow}) {
  return Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
            color: kBrandMidnightNavy, borderRadius: BorderRadius.circular(6)),
        child: Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: textColor, fontSize: 9, fontWeight: FontWeight.bold)),
      ),
      const SizedBox(height: 2),
      Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [topColor, bottomColor]),
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.4),
                blurRadius: 6,
                offset: const Offset(0, 4))
          ],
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
        decoration: BoxDecoration(
            color: kBrandMidnightNavy, borderRadius: BorderRadius.circular(5)),
        child: Text(timeLabel,
            style: const TextStyle(
                color: kBrandVibrantOrange,
                fontSize: 8.5,
                fontWeight: FontWeight.bold)),
      ),
      const SizedBox(height: 2),
      Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: kBrandVibrantOrange,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.35), blurRadius: 4)
          ],
        ),
      ),
    ],
  );
}

Widget _buildCompassButton(
    double rotationDeg, VoidCallback onResetNorth, Color accentColor) {
  return GestureDetector(
    onTap: onResetNorth,
    child: Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: kBrandMidnightNavy,
        shape: BoxShape.circle,
        border: Border.all(color: accentColor, width: 1.5),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.3),
              blurRadius: 6,
              offset: const Offset(0, 2))
        ],
      ),
      child: Transform.rotate(
        angle: rotationDeg * math.pi / 180,
        child: Stack(
          alignment: Alignment.center,
          children: [
            const Icon(Icons.explore_rounded, color: kBrandPureWhite, size: 28),
            Positioned(
              top: 3,
              child: Text('N',
                  style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.w900,
                      color: accentColor)),
            ),
          ],
        ),
      ),
    ),
  );
}

// Shared customer-pin list: show on map / go there / (optional) delete
void showCustomerStopsSheet(
  BuildContext context, {
  required List stops,
  required Color accent,
  required void Function(Map stop) onPreview,
  Future<void> Function(Map stop)? onDelete,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        final int n = stops.length;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Customer Pins ($n)',
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                if (n == 0)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text('No customer pinned yet.',
                        style: TextStyle(color: Colors.grey)),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: n,
                      itemBuilder: (_, i) {
                        final Map cs = stops[n - 1 - i] as Map; // newest first
                        final String flat = (cs['flat'] ?? '').toString();
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: const CircleAvatar(
                              backgroundColor: Color(0xFF0284C7),
                              child: Icon(Icons.person_pin_circle_rounded,
                                  color: Colors.white, size: 22),
                            ),
                            title: Text((cs['name'] ?? 'Customer').toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.bold)),
                            subtitle: Text(
                                '${flat.isNotEmpty ? '$flat • ' : ''}${cs['time'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Show on map',
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(Icons.map_rounded, color: accent),
                                  onPressed: () {
                                    Navigator.pop(ctx);
                                    onPreview(cs);
                                  },
                                ),
                                IconButton(
                                  tooltip: 'Go there',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.directions,
                                      color: Colors.green),
                                  onPressed: () => openGoogleMapsNav(
                                    (cs['lat'] as num).toDouble(),
                                    (cs['lng'] as num).toDouble(),
                                  ),
                                ),
                                if (onDelete != null)
                                  IconButton(
                                    tooltip: 'Delete',
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.delete_outline,
                                        color: Colors.red),
                                    onPressed: () async {
                                      await onDelete(cs);
                                      setSheet(() {});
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
          ),
        );
      },
    ),
  );
}

// Full-screen map showing ONE customer pin (and where the rider is) + Go there
class CustomerPinPreviewScreen extends StatelessWidget {
  final String name;
  final String flat;
  final String time;
  final LatLng point;
  final LatLng? myPoint;
  final Color accentColor;
  final String langCode;

  const CustomerPinPreviewScreen({
    super.key,
    required this.name,
    required this.flat,
    required this.time,
    required this.point,
    required this.myPoint,
    required this.accentColor,
    required this.langCode,
  });

  @override
  Widget build(BuildContext context) {
    final Color fg = accentColor.computeLuminance() > 0.45
        ? kBrandMidnightNavy
        : kBrandPureWhite;
    String distText = '';
    if (myPoint != null) {
      final double d = Geolocator.distanceBetween(myPoint!.latitude,
          myPoint!.longitude, point.latitude, point.longitude);
      distText = d < 1000
          ? '${d.round()} m away (straight line)'
          : '${(d / 1000).toStringAsFixed(2)} km away (straight line)';
    }

    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: Column(
        children: [
          Expanded(
            child: FlutterMap(
              options: MapOptions(initialCenter: point, initialZoom: 17),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://mt1.google.com/vt/lyrs=m&hl=$langCode&x={x}&y={y}&z={z}',
                  userAgentPackageName: 'com.rijude.journey_tracker',
                ),
                MarkerLayer(
                  markers: [
                    if (myPoint != null)
                      Marker(
                        point: myPoint!,
                        width: 36,
                        height: 36,
                        child: const Icon(Icons.my_location_rounded,
                            color: Colors.blueAccent, size: 28),
                      ),
                    Marker(
                      point: point,
                      width: 100,
                      height: 64,
                      child: _build3DPin(
                        topColor: const Color(0xFF0284C7),
                        bottomColor: kBrandMidnightNavy,
                        icon: Icons.person_pin_circle_rounded,
                        label: name,
                        textColor: kBrandGoldenYellow,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            color: Theme.of(context).cardColor,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text(
                    '${flat.isNotEmpty ? '$flat • ' : ''}Pinned at $time',
                    style: const TextStyle(fontSize: 12.5, color: Colors.grey)),
                if (distText.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(distText,
                      style:
                          const TextStyle(fontSize: 12.5, color: Colors.grey)),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentColor,
                      foregroundColor: fg,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: () =>
                        openGoogleMapsNav(point.latitude, point.longitude),
                    icon: const Icon(Icons.directions_rounded),
                    label: const Text('Go there',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---- Speed analytics for the route history preview ----
class _KmSplit {
  final int km;
  final double distKm;
  final double avgKmh;
  final double maxKmh;
  final int seconds;
  final bool partial;
  final int pointIndex;
  final LatLng pos;
  const _KmSplit({
    required this.km,
    required this.distKm,
    required this.avgKmh,
    required this.maxKmh,
    required this.seconds,
    required this.partial,
    required this.pointIndex,
    required this.pos,
  });
}

// slow (red) -> fast (blue)
const List<Color> _kSpeedColors = [
  Color(0xFFEF4444),
  Color(0xFFF97316),
  Color(0xFFEAB308),
  Color(0xFF22C55E),
  Color(0xFF38BDF8),
];

int _speedBucket(double v) {
  if (v < 8) return 0;
  if (v < 20) return 1;
  if (v < 35) return 2;
  if (v < 50) return 3;
  return 4;
}

// Moving arrow on the live / replay map: just the arrow (no circle / ring),
// with a navy outline and a soft golden glow so it stays visible on any map.
Widget _buildNavArrow({double size = 32}) {
  return SizedBox(
    width: 48,
    height: 48,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Icon(
          Icons.navigation_rounded,
          size: size + 7,
          color: kBrandMidnightNavy,
          shadows: [
            Shadow(
                color: kBrandGoldenYellow.withOpacity(0.85), blurRadius: 16),
            Shadow(
                color: Colors.black.withOpacity(0.45),
                blurRadius: 5,
                offset: const Offset(0, 2)),
          ],
        ),
        Icon(Icons.navigation_rounded, size: size, color: kBrandGoldenYellow),
      ],
    ),
  );
}

double _calcBearing(LatLng start, LatLng end) {
  final lat1 = start.latitude * math.pi / 180;
  final lon1 = start.longitude * math.pi / 180;
  final lat2 = end.latitude * math.pi / 180;
  final lon2 = end.longitude * math.pi / 180;
  final dLon = lon2 - lon1;
  final y = math.sin(dLon) * math.cos(lat2);
  final x = math.cos(lat1) * math.sin(lat2) -
      math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
  return math.atan2(y, x);
}

class LiveMapScreen extends StatefulWidget {
  final ValueNotifier<TripData> liveNotifier;
  final String title;
  final Color accentColor;
  final String langCode;
  final VoidCallback onShareLive;

  const LiveMapScreen({
    super.key,
    required this.liveNotifier,
    required this.title,
    required this.accentColor,
    required this.langCode,
    required this.onShareLive,
  });

  @override
  State<LiveMapScreen> createState() => _LiveMapScreenState();
}

class _LiveMapScreenState extends State<LiveMapScreen> {
  final MapController _mapCtrl = MapController();
  double _rotation = 0.0;
  double _deviceHeadingDeg = 0.0;
  bool _followPhoneHeading = true;
  StreamSubscription<CompassEvent>? _compassSub;

  @override
  void initState() {
    super.initState();
    _compassSub = FlutterCompass.events?.listen((CompassEvent event) {
      if (event.heading != null && mounted) {
        setState(() => _deviceHeadingDeg = event.heading!);
        if (_followPhoneHeading) {
          try {
            _mapCtrl.rotate(-_deviceHeadingDeg);
            _rotation = -_deviceHeadingDeg;
          } catch (_) {}
        }
      }
    });
  }

  @override
  void dispose() {
    _compassSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color fg = widget.accentColor.computeLuminance() > 0.45
        ? kBrandMidnightNavy
        : kBrandPureWhite;
    // Distinct route line vs arrow colors so they never blend together
    final Color routeLineCol = widget.accentColor == kBrandGoldenYellow
        ? kBrandVibrantOrange
        : widget.accentColor;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: 'Customer list',
            icon: Icon(Icons.people_alt_rounded, color: widget.accentColor),
            onPressed: () => showCustomerStopsSheet(
              context,
              stops: (widget.liveNotifier.value['customerStops'] as List?) ??
                  <dynamic>[],
              accent: widget.accentColor,
              onPreview: (Map cs) {
                _mapCtrl.move(
                    LatLng((cs['lat'] as num).toDouble(),
                        (cs['lng'] as num).toDouble()),
                    17.5);
              },
            ),
          ),
          IconButton(
            tooltip: 'Share Location',
            icon:
                Icon(Icons.share_location_rounded, color: widget.accentColor),
            onPressed: widget.onShareLive,
          ),
        ],
      ),
      body: ValueListenableBuilder<TripData>(
        valueListenable: widget.liveNotifier,
        builder: (context, data, _) {
          final List rawRoute = (data['route'] as List?) ?? [];
          final List rawStops = (data['stops'] as List?) ?? [];
          final List rawParks = (data['parkings'] as List?) ?? [];
          final List rawCustStops = (data['customerStops'] as List?) ?? [];
          final double km = (data['distanceKm'] as num?)?.toDouble() ?? 0.0;
          final int sec = (data['durationSec'] as int?) ?? 0;

          final List<LatLng> points = rawRoute
              .map((p) =>
                  LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()))
              .toList();

          if (points.isEmpty) {
            return const Center(
              child: Text('Start your journey to see live route on map.',
                  style: TextStyle(color: kBrandIceBlue)),
            );
          }

          final List<Marker> markers = [];
          for (final s in rawStops) {
            markers.add(
              Marker(
                point: LatLng(
                    (s['lat'] as num).toDouble(), (s['lng'] as num).toDouble()),
                width: 64,
                height: 36,
                child: _buildStopDot(s['time'] ?? 'STOP'),
              ),
            );
          }
          for (final pk in rawParks) {
            markers.add(
              Marker(
                point: LatLng((pk['lat'] as num).toDouble(),
                    (pk['lng'] as num).toDouble()),
                width: 60,
                height: 58,
                child: _build3DPin(
                  topColor: kBrandNavBlue,
                  bottomColor: kBrandMidnightNavy,
                  icon: getParkingIcon(pk['type']),
                  label: pk['time'] ?? 'PARK',
                  textColor: widget.accentColor,
                ),
              ),
            );
          }
          for (final cs in rawCustStops) {
            markers.add(
              Marker(
                point: LatLng((cs['lat'] as num).toDouble(),
                    (cs['lng'] as num).toDouble()),
                width: 90,
                height: 60,
                child: _build3DPin(
                  topColor: const Color(0xFF0284C7),
                  bottomColor: kBrandMidnightNavy,
                  icon: Icons.person_pin_circle_rounded,
                  label: cs['name'] ?? 'DROP',
                  textColor: kBrandGoldenYellow,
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
                textColor: widget.accentColor,
              ),
            ),
          );

          final double arrowRad = _deviceHeadingDeg * math.pi / 180;
          markers.add(
            Marker(
              point: points.last,
              width: 48,
              height: 48,
              child: Transform.rotate(
                angle: arrowRad,
                child: _buildNavArrow(),
              ),
            ),
          );

          final h = (sec ~/ 3600).toString().padLeft(2, '0');
          final m = ((sec % 3600) ~/ 60).toString().padLeft(2, '0');
          final s = (sec % 60).toString().padLeft(2, '0');

          return Column(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    FlutterMap(
                      mapController: _mapCtrl,
                      options: MapOptions(
                        initialCenter: points.last,
                        initialZoom: 16.5,
                        onPositionChanged: (pos, hasGesture) {
                          if (hasGesture && _followPhoneHeading) {
                            setState(() => _followPhoneHeading = false);
                          }
                          if (_rotation != _mapCtrl.camera.rotation) {
                            setState(() => _rotation = _mapCtrl.camera.rotation);
                          }
                        },
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://mt1.google.com/vt/lyrs=m&hl=${widget.langCode}&x={x}&y={y}&z={z}',
                          userAgentPackageName: 'com.rijude.journey_tracker',
                        ),
                        PolylineLayer(
                          polylines: [
                            Polyline(
                                points: points,
                                color: routeLineCol,
                                strokeWidth: 5.5),
                          ],
                        ),
                        MarkerLayer(markers: markers),
                      ],
                    ),
                    Positioned(
                      top: 14,
                      right: 14,
                      child: Column(
                        children: [
                          _buildCompassButton(_rotation, () {
                            setState(() => _followPhoneHeading = false);
                            _mapCtrl.rotate(0.0);
                            setState(() => _rotation = 0.0);
                          }, widget.accentColor),
                          const SizedBox(height: 8),
                          FloatingActionButton.small(
                            heroTag: 'headingLockBtn',
                            tooltip: 'Follow Phone Direction',
                            backgroundColor: _followPhoneHeading
                                ? widget.accentColor
                                : kBrandMidnightNavy,
                            foregroundColor: _followPhoneHeading
                                ? fg
                                : kBrandPureWhite,
                            onPressed: () {
                              setState(() =>
                                  _followPhoneHeading = !_followPhoneHeading);
                              if (_followPhoneHeading) {
                                _mapCtrl.move(points.last, 16.5);
                                _mapCtrl.rotate(-_deviceHeadingDeg);
                              }
                            },
                            child: const Icon(Icons.explore_rounded),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(14),
                color: Theme.of(context).cardColor,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Text('${km.toStringAsFixed(2)} km',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: routeLineCol)),
                    Text('$h:$m:$s',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: widget.accentColor)),
                    const Text('LIVE',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.redAccent)),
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

class RouteMapScreen extends StatefulWidget {
  final TripData trip;
  final String title;
  final String noRouteMsg;
  final Color accentColor;
  final String durationText;
  final String langCode;

  const RouteMapScreen({
    super.key,
    required this.trip,
    required this.title,
    required this.noRouteMsg,
    required this.accentColor,
    required this.durationText,
    required this.langCode,
  });

  @override
  State<RouteMapScreen> createState() => _RouteMapScreenState();
}

class _RouteMapScreenState extends State<RouteMapScreen> {
  final MapController _mapCtrl = MapController();
  late List<LatLng> _allPoints;
  late List<double> _cumDistances;
  late List<DateTime> _pointTimes;
  late List _rawStops;
  late List _rawParks;
  late List _rawCustStops;

  // speed analytics (only for trips that recorded a time for every point)
  late List<double> _speedKmh;
  late List<_KmSplit> _splits;
  bool _hasRealTimes = false;
  bool _showSpeedColors = true;
  bool _showKmLabels = true;
  double _avgKmh = 0.0;
  double _maxKmh = 0.0;

  Timer? _animTimer;
  bool _isPlaying = false;
  int _animIndex = 0;
  double _rotation = 0.0;

  @override
  void initState() {
    super.initState();
    final List rawRoute = (widget.trip['route'] as List?) ?? [];
    _rawStops = (widget.trip['stops'] as List?) ?? [];
    _rawParks = (widget.trip['parkings'] as List?) ?? [];
    _rawCustStops = (widget.trip['customerStops'] as List?) ?? [];

    _allPoints = rawRoute
        .map((p) => LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()))
        .toList();

    final double totalTripKm =
        (widget.trip['distanceKm'] as num?)?.toDouble() ?? 0.0;
    final int totalDurSec = (widget.trip['durationSec'] as int?) ?? 0;
    final DateTime baseStart =
        DateTime.tryParse((widget.trip['dateISO'] ?? '').toString()) ??
            DateTime.now();

    _cumDistances = [];
    _pointTimes = [];

    if (_allPoints.isNotEmpty) {
      final List<double> rawMeters = [0.0];
      double sumMeters = 0.0;
      for (int i = 1; i < _allPoints.length; i++) {
        sumMeters += Geolocator.distanceBetween(
          _allPoints[i - 1].latitude,
          _allPoints[i - 1].longitude,
          _allPoints[i].latitude,
          _allPoints[i].longitude,
        );
        rawMeters.add(sumMeters);
      }

      for (int i = 0; i < _allPoints.length; i++) {
        final double frac = _allPoints.length > 1
            ? (sumMeters > 0
                ? rawMeters[i] / sumMeters
                : i / (_allPoints.length - 1))
            : 1.0;

        _cumDistances.add(totalTripKm * frac);

        final List ptRaw = rawRoute[i] as List;
        if (ptRaw.length >= 3 && ptRaw[2] is num) {
          _pointTimes.add(
              DateTime.fromMillisecondsSinceEpoch((ptRaw[2] as num).toInt()));
        } else {
          _pointTimes
              .add(baseStart.add(Duration(seconds: (totalDurSec * frac).round())));
        }
      }
    }

    _computeSpeedData(rawRoute, totalTripKm, totalDurSec);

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

    final int stepMs =
        math.max(60, math.min(350, (8000 / _allPoints.length).round()));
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
        content: const Text('Choose your navigation option:'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              openGoogleMapsNav(startPt.latitude, startPt.longitude);
            },
            child: const Text('Start Location'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              openGoogleMapsNav(endPt.latitude, endPt.longitude);
            },
            child: const Text('Destination (Finish)'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              openGoogleMapsRoute(startPt.latitude, startPt.longitude,
                  endPt.latitude, endPt.longitude);
            },
            child: const Text('Start to Finish'),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------
  //  SPEED ANALYTICS
  // ---------------------------------------------------------------
  void _computeSpeedData(List rawRoute, double totalTripKm, int totalDurSec) {
    final int n = _allPoints.length;
    _speedKmh = List<double>.filled(n, 0.0);
    _splits = <_KmSplit>[];
    _hasRealTimes = n >= 2 &&
        rawRoute.every((p) => p is List && p.length >= 3 && p[2] is num);
    if (!_hasRealTimes || totalTripKm <= 0) {
      _hasRealTimes = false;
      return;
    }

    // speed at every point, smoothed over >= 6 s so GPS jitter never spikes
    for (int i = 1; i < n; i++) {
      int j = i - 1;
      while (j > 0 &&
          _pointTimes[i].difference(_pointTimes[j]).inMilliseconds < 6000) {
        j--;
      }
      final double dtH =
          _pointTimes[i].difference(_pointTimes[j]).inMilliseconds / 3600000.0;
      final double dKm = _cumDistances[i] - _cumDistances[j];
      double v = dtH > 0 ? dKm / dtH : 0.0;
      if (v.isNaN || v.isInfinite || v < 0) v = 0.0;
      if (v > 160.0) v = 160.0;
      _speedKmh[i] = v;
    }
    _speedKmh[0] = _speedKmh[1];

    // overall numbers
    _avgKmh = totalDurSec > 0 ? totalTripKm / (totalDurSec / 3600.0) : 0.0;
    final double storedMax =
        (widget.trip['maxSpeedKmh'] as num?)?.toDouble() ?? 0.0;
    double calcMax = 0.0;
    for (final double v in _speedKmh) {
      if (v > calcMax) calcMax = v;
    }
    _maxKmh = storedMax > 0 ? storedMax : calcMax;

    // one row per kilometre (+ the last partial km)
    int nextKm = 1;
    DateTime segStartTime = _pointTimes.first;
    double segStartKm = 0.0;
    double segMax = 0.0;
    for (int i = 1; i < n; i++) {
      if (_speedKmh[i] > segMax) segMax = _speedKmh[i];
      while (_cumDistances[i] >= nextKm.toDouble()) {
        final double d0 = _cumDistances[i - 1];
        final double d1 = _cumDistances[i];
        double f = d1 > d0 ? (nextKm - d0) / (d1 - d0) : 1.0;
        if (f < 0.0) f = 0.0;
        if (f > 1.0) f = 1.0;
        final int t0 = _pointTimes[i - 1].millisecondsSinceEpoch;
        final int t1 = _pointTimes[i].millisecondsSinceEpoch;
        final DateTime tKm =
            DateTime.fromMillisecondsSinceEpoch(t0 + ((t1 - t0) * f).round());
        final int secs = math.max(1, tKm.difference(segStartTime).inSeconds);
        final double distKm = nextKm - segStartKm;
        final LatLng a = _allPoints[i - 1];
        final LatLng b = _allPoints[i];
        _splits.add(_KmSplit(
          km: nextKm,
          distKm: distKm,
          avgKmh: distKm / (secs / 3600.0),
          maxKmh: segMax,
          seconds: secs,
          partial: false,
          pointIndex: i,
          pos: LatLng(a.latitude + (b.latitude - a.latitude) * f,
              a.longitude + (b.longitude - a.longitude) * f),
        ));
        segStartTime = tKm;
        segStartKm = nextKm.toDouble();
        segMax = 0.0;
        nextKm++;
      }
    }
    final double remKm = totalTripKm - segStartKm;
    if (remKm >= 0.05) {
      final int secs =
          math.max(1, _pointTimes.last.difference(segStartTime).inSeconds);
      _splits.add(_KmSplit(
        km: nextKm,
        distKm: remKm,
        avgKmh: remKm / (secs / 3600.0),
        maxKmh: segMax,
        seconds: secs,
        partial: true,
        pointIndex: n - 1,
        pos: _allPoints.last,
      ));
    }
  }

  // Route line coloured by speed (consecutive same-colour pieces are merged)
  List<Polyline> _speedPolylines(List<LatLng> pts) {
    final List<Polyline> out = <Polyline>[];
    if (pts.length < 2) return out;
    int start = 0;
    int curB = _speedBucket(_speedKmh[1]);
    for (int i = 2; i < pts.length; i++) {
      final int b = _speedBucket(_speedKmh[i]);
      if (b != curB) {
        out.add(Polyline(
            points: pts.sublist(start, i),
            color: _kSpeedColors[curB],
            strokeWidth: 6.0));
        start = i - 1;
        curB = b;
      }
    }
    out.add(Polyline(
        points: pts.sublist(start),
        color: _kSpeedColors[curB],
        strokeWidth: 6.0));
    return out;
  }

  String _fmtMS(int sec) {
    final int h = sec ~/ 3600;
    final int m = (sec % 3600) ~/ 60;
    final int s = sec % 60;
    final String ss = s.toString().padLeft(2, '0');
    if (h > 0) return '${h}h ${m.toString().padLeft(2, '0')}m ${ss}s';
    return '$m:$ss';
  }

  Widget _mapChip(
      IconData icon, String label, bool active, VoidCallback onTap) {
    return Material(
      color: active
          ? widget.accentColor
          : kBrandMidnightNavy.withOpacity(0.92),
      borderRadius: BorderRadius.circular(20),
      elevation: 3,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 15,
                  color: active ? kBrandMidnightNavy : widget.accentColor),
              const SizedBox(width: 5),
              Text(label,
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: active ? kBrandMidnightNavy : Colors.white)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSpeedLegend() {
    const List<String> labels = ['<8', '8-20', '20-35', '35-50', '50+'];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: kBrandMidnightNavy.withOpacity(0.92),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < labels.length; i++) ...[
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: _kSpeedColors[i],
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 3),
            Text(labels[i],
                style: const TextStyle(fontSize: 9.5, color: Colors.white)),
            const SizedBox(width: 7),
          ],
          const Text('km/h',
              style: TextStyle(fontSize: 9.5, color: kBrandIceBlue)),
        ],
      ),
    );
  }

  Widget _buildSpeedBadge(double v) {
    final Color c = _kSpeedColors[_speedBucket(v)];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: kBrandMidnightNavy.withOpacity(0.93),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c, width: 2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${v.round()}',
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: c,
                  height: 1.0)),
          const Text('km/h',
              style: TextStyle(fontSize: 9.5, color: kBrandIceBlue)),
        ],
      ),
    );
  }

  Widget _buildKmSpeedLabel(_KmSplit sp) {
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: kBrandMidnightNavy.withOpacity(0.92),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
            color: _kSpeedColors[_speedBucket(sp.avgKmh)], width: 1.6),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${sp.km} km',
              style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  color: kBrandGoldenYellow)),
          Text('${sp.avgKmh.round()} km/h',
              style: const TextStyle(fontSize: 9, color: Colors.white)),
        ],
      ),
    );
  }

  Widget _buildSpeedSummary() {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
                'Avg ${_avgKmh.toStringAsFixed(1)} km/h  •  Max ${_maxKmh.round()} km/h',
                style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: kBrandVibrantOrange)),
          ),
          TextButton.icon(
            onPressed: _showSplitsSheet,
            icon: Icon(Icons.format_list_numbered_rounded,
                size: 16, color: widget.accentColor),
            label: Text('Speed per km',
                style: TextStyle(fontSize: 12, color: widget.accentColor)),
          ),
        ],
      ),
    );
  }

  // "1 km -> what speed" table. Tap a row to jump to that km on the map.
  void _showSplitsSheet() {
    if (_splits.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Speed per km',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(
                  'Avg ${_avgKmh.toStringAsFixed(1)} km/h  •  Max ${_maxKmh.round()} km/h',
                  style: const TextStyle(fontSize: 12.5, color: Colors.grey)),
              const Text('Average includes time stopped at signals',
                  style: TextStyle(fontSize: 11, color: Colors.grey)),
              const SizedBox(height: 8),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _splits.length,
                  itemBuilder: (_, i) {
                    final _KmSplit sp = _splits[i];
                    final Color c = _kSpeedColors[_speedBucket(sp.avgKmh)];
                    return ListTile(
                      dense: true,
                      onTap: () {
                        Navigator.pop(ctx);
                        _mapCtrl.move(sp.pos, 16.5);
                      },
                      leading: CircleAvatar(
                        radius: 16,
                        backgroundColor: c,
                        child: Text('${sp.km}',
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Colors.black)),
                      ),
                      title: Text(
                          sp.partial
                              ? 'Last ${sp.distKm.toStringAsFixed(2)} km'
                              : 'Km ${sp.km}',
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.bold)),
                      subtitle: Text(
                          'Avg ${sp.avgKmh.toStringAsFixed(1)} km/h  •  Max ${sp.maxKmh.round()} km/h',
                          style: const TextStyle(fontSize: 12)),
                      trailing: Text(_fmtMS(sp.seconds),
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w600)),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCustomersSheet() {
    showCustomerStopsSheet(
      context,
      stops: _rawCustStops,
      accent: widget.accentColor,
      onPreview: (Map cs) {
        _mapCtrl.move(
            LatLng((cs['lat'] as num).toDouble(), (cs['lng'] as num).toDouble()),
            17.5);
      },
    );
  }

  String _fmtElapsed(Duration d) {
    final sec = d.inSeconds < 0 ? 0 : d.inSeconds;
    final h = sec ~/ 3600;
    final m = (sec % 3600) ~/ 60;
    final s = sec % 60;
    return '${h}h ${m}m ${s}s';
  }

  @override
  Widget build(BuildContext context) {
    final Color fg = widget.accentColor.computeLuminance() > 0.45
        ? kBrandMidnightNavy
        : kBrandPureWhite;
    // Distinct route line color vs contrasting Midnight Navy & Gold preview arrow
    final Color routeLineCol = widget.accentColor == kBrandGoldenYellow
        ? kBrandVibrantOrange
        : widget.accentColor;

    final visiblePoints = _allPoints.isEmpty
        ? <LatLng>[]
        : _allPoints.sublist(0, _animIndex + 1);
    final List<Marker> markers = [];

    final double currentKm =
        _cumDistances.isNotEmpty ? _cumDistances[_animIndex] : 0.0;
    final DateTime currentClock =
        _pointTimes.isNotEmpty ? _pointTimes[_animIndex] : DateTime.now();
    final Duration currentElapsed = _pointTimes.isNotEmpty
        ? _pointTimes[_animIndex].difference(_pointTimes.first)
        : Duration.zero;
    final double curSpeed =
        (_hasRealTimes && _animIndex < _speedKmh.length)
            ? _speedKmh[_animIndex]
            : 0.0;

    if (visiblePoints.isNotEmpty) {
      for (final s in _rawStops) {
        markers.add(
          Marker(
            point: LatLng(
                (s['lat'] as num).toDouble(), (s['lng'] as num).toDouble()),
            width: 64,
            height: 36,
            child: _buildStopDot(s['time'] ?? 'STOP'),
          ),
        );
      }

      for (final pk in _rawParks) {
        markers.add(
          Marker(
            point: LatLng(
                (pk['lat'] as num).toDouble(), (pk['lng'] as num).toDouble()),
            width: 60,
            height: 58,
            child: _build3DPin(
              topColor: kBrandNavBlue,
              bottomColor: kBrandMidnightNavy,
              icon: getParkingIcon(pk['type']),
              label: pk['time'] ?? 'PARK',
              textColor: widget.accentColor,
            ),
          ),
        );
      }

      for (final cs in _rawCustStops) {
        markers.add(
          Marker(
            point: LatLng(
                (cs['lat'] as num).toDouble(), (cs['lng'] as num).toDouble()),
            width: 90,
            height: 60,
            child: _build3DPin(
              topColor: const Color(0xFF0284C7),
              bottomColor: kBrandMidnightNavy,
              icon: Icons.person_pin_circle_rounded,
              label: cs['name'] ?? 'DROP',
              textColor: kBrandGoldenYellow,
            ),
          ),
        );
      }

      // km markers: "1 km / 32 km/h" at the place where each km was completed
      if (_showKmLabels && _hasRealTimes) {
        for (final _KmSplit sp in _splits) {
          if (sp.partial || sp.pointIndex > _animIndex) continue;
          markers.add(
            Marker(
              point: sp.pos,
              width: 62,
              height: 34,
              child: _buildKmSpeedLabel(sp),
            ),
          );
        }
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
            textColor: widget.accentColor,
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
              textColor: widget.accentColor,
            ),
          ),
        );
      } else {
        final double angle = visiblePoints.length >= 2
            ? _calcBearing(
                visiblePoints[visiblePoints.length - 2], visiblePoints.last)
            : 0.0;
        // High-contrast Midnight Navy circle with Golden Yellow arrow so it never blends with the route line
        markers.add(
          Marker(
            point: visiblePoints.last,
            width: 48,
            height: 48,
            child: Transform.rotate(
              angle: angle,
              child: _buildNavArrow(),
            ),
          ),
        );
      }
    }

    final List<Polyline> routeLines = (_showSpeedColors && _hasRealTimes)
        ? _speedPolylines(visiblePoints)
        : <Polyline>[
            Polyline(
                points: visiblePoints, color: routeLineCol, strokeWidth: 5.5),
          ];

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (_allPoints.isNotEmpty)
            TextButton.icon(
              onPressed: () =>
                  _showNavigateDialog(context, _allPoints.first, _allPoints.last),
              icon: Icon(Icons.navigation_rounded, color: widget.accentColor),
              label: Text('Navigate',
                  style: TextStyle(color: widget.accentColor)),
            ),
        ],
      ),
      floatingActionButton: _allPoints.length >= 2
          ? Padding(
              padding: const EdgeInsets.only(bottom: 170),
              child: FloatingActionButton.extended(
                onPressed: _togglePreview,
                backgroundColor:
                    _isPlaying ? Colors.red : widget.accentColor,
                foregroundColor: _isPlaying ? Colors.white : fg,
                icon: Icon(
                    _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                label: Text(_isPlaying ? 'Pause' : 'Preview',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            )
          : null,
      body: Column(
        children: [
          Expanded(
            child: _allPoints.isEmpty
                ? Center(
                    child: Text(widget.noRouteMsg,
                        style: const TextStyle(color: kBrandIceBlue)))
                : Stack(
                    children: [
                      FlutterMap(
                        mapController: _mapCtrl,
                        options: MapOptions(
                          initialCenter: _allPoints[_allPoints.length ~/ 2],
                          initialZoom: 15.5,
                          onPositionChanged: (pos, _) {
                            if (_rotation != _mapCtrl.camera.rotation) {
                              setState(
                                  () => _rotation = _mapCtrl.camera.rotation);
                            }
                          },
                        ),
                        children: [
                          TileLayer(
                            urlTemplate:
                                'https://mt1.google.com/vt/lyrs=m&hl=${widget.langCode}&x={x}&y={y}&z={z}',
                            userAgentPackageName: 'com.rijude.journey_tracker',
                          ),
                          PolylineLayer(polylines: routeLines),
                          MarkerLayer(markers: markers),
                        ],
                      ),
                      Positioned(
                        top: 14,
                        left: 14,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_hasRealTimes) ...[
                              _mapChip(
                                  Icons.speed_rounded,
                                  'Speed colors',
                                  _showSpeedColors,
                                  () => setState(
                                      () => _showSpeedColors = !_showSpeedColors)),
                              const SizedBox(height: 6),
                              _mapChip(
                                  Icons.pin_drop_rounded,
                                  'Km labels',
                                  _showKmLabels,
                                  () => setState(
                                      () => _showKmLabels = !_showKmLabels)),
                              const SizedBox(height: 6),
                              _mapChip(Icons.format_list_numbered_rounded,
                                  'Speed per km', false, _showSplitsSheet),
                              const SizedBox(height: 6),
                            ],
                            if (_rawCustStops.isNotEmpty)
                              _mapChip(
                                  Icons.person_pin_circle_rounded,
                                  'Customers (${_rawCustStops.length})',
                                  false,
                                  _showCustomersSheet),
                          ],
                        ),
                      ),
                      Positioned(
                        top: 14,
                        right: 14,
                        child: _buildCompassButton(_rotation, () {
                          _mapCtrl.rotate(0.0);
                          setState(() => _rotation = 0.0);
                        }, widget.accentColor),
                      ),
                      if (_hasRealTimes)
                        Positioned(
                          top: 68,
                          right: 14,
                          child: _buildSpeedBadge(curSpeed),
                        ),
                      if (_hasRealTimes && _showSpeedColors)
                        Positioned(
                          left: 14,
                          bottom: 12,
                          child: _buildSpeedLegend(),
                        ),
                    ],
                  ),
          ),

          if (_allPoints.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: kBrandMidnightNavy,
                border: Border(
                  top: BorderSide(color: widget.accentColor.withOpacity(0.35)),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Column(
                    children: [
                      Text('${currentKm.toStringAsFixed(2)} km',
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: routeLineCol)),
                      const Text('Covered KM',
                          style:
                              TextStyle(fontSize: 11, color: kBrandIceBlue)),
                    ],
                  ),
                  Column(
                    children: [
                      Text(_fmtElapsed(currentElapsed),
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: widget.accentColor)),
                      const Text('Elapsed Time',
                          style:
                              TextStyle(fontSize: 11, color: kBrandIceBlue)),
                    ],
                  ),
                  Column(
                    children: [
                      Text(DateFormat('hh:mm:ss a').format(currentClock),
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: kBrandVibrantOrange)),
                      const Text('At Time',
                          style:
                              TextStyle(fontSize: 11, color: kBrandIceBlue)),
                    ],
                  ),
                ],
              ),
            ),

          Container(
            padding: const EdgeInsets.all(14),
            color: Theme.of(context).cardColor,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Column(
                  children: [
                    Text('${widget.trip['distanceKm']} km',
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: routeLineCol)),
                    const Text('Total Distance',
                        style: TextStyle(fontSize: 11.5, color: kBrandIceBlue)),
                  ],
                ),
                Column(
                  children: [
                    Text(widget.durationText,
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: widget.accentColor)),
                    const Text('Total Duration',
                        style: TextStyle(fontSize: 11.5, color: kBrandIceBlue)),
                  ],
                ),
                Column(
                  children: [
                    Text('${_rawStops.length + _rawCustStops.length}',
                        style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: kBrandVibrantOrange)),
                    const Text('Stops',
                        style: TextStyle(fontSize: 11.5, color: kBrandIceBlue)),
                  ],
                ),
              ],
            ),
            if (_hasRealTimes) _buildSpeedSummary(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
