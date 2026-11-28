import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef TripData = Map<String, dynamic>;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const JourneyTrackerApp());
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
    'view_map': 'Tap to view route map',
    'route_map': 'Journey Route Map',
    'no_route': 'No GPS route points saved for this trip.',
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
    'view_map': 'ম্যাপ দেখতে ট্যাপ করুন',
    'route_map': 'জার্নি রুট ম্যাপ',
    'no_route': 'এই ট্রিপের কোনো ম্যাপ পয়েন্ট সেভ নেই।',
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
    'view_map': 'मैप देखने के लिए टैप करें',
    'route_map': 'यात्रा रूट मैप',
    'no_route': 'इस ट्रिप के लिए कोई रूट पॉइंट नहीं है।',
  },
  'mr': {
    'name': 'मराठी',
    'title': 'जर्नी ट्रॅकर',
    'dist': 'एकूण अंतर',
    'dur': 'कालावधी',
    'start_time': 'सुरुवातीची वेळ',
    'start_btn': 'प्रवास सुरू करा',
    'finish_btn': 'प्रवास समाप्त करा',
    'daily': 'दैनिक',
    'weekly': 'साप्ताहिक',
    'monthly': 'मासिक',
    'yearly': 'वार्षिक',
    'total_km': 'एकूण किमी',
    'total_time': 'एकूण वेळ',
    'trips': 'ट्रिप्स',
    'history': 'ट्रिप इतिहास',
    'clear_all': 'सर्व डेटा हटवा',
    'no_trips': 'या कालावधीसाठी डेटा नाही.',
    'delete': 'हटवा',
    'ready': 'GPS चालू ठेवा आणि सुरू करा.',
    'tracking': 'बॅकग्राउंडमध्ये ट्रॅकिंग सुरू...',
    'saved': 'ट्रिप सेव्ह झाली!',
    'clear_confirm': 'सर्व ट्रिप डेटा हटवायचा का?',
    'cancel': 'रद्द करा',
    'confirm': 'हटवा',
    'view_map': 'नकाशा पाहण्यासाठी टॅप करा',
    'route_map': 'प्रवास मार्ग नकाशा',
    'no_route': 'या ट्रिपसाठी नकाशा डेटा नाही.',
  },
  'te': {
    'name': 'తెలుగు',
    'title': 'జర్నీ ట్రాకర్',
    'dist': 'మొత్తం దూరం',
    'dur': 'సమయం',
    'start_time': 'ప్రారంభ సమయం',
    'start_btn': 'ప్రయాణం ప్రారంభించండి',
    'finish_btn': 'ప్రయాణం ముగించండి',
    'daily': 'రోజువారీ',
    'weekly': 'వారానికి',
    'monthly': 'నెలవారీ',
    'yearly': 'వార్షిక',
    'total_km': 'మొత్తం కి.మీ',
    'total_time': 'మొత్తం సమయం',
    'trips': 'ట్రిప్స్',
    'history': 'ట్రిప్ హిస్టరీ',
    'clear_all': 'డేటా క్లియర్',
    'no_trips': 'ఈ కాలానికి ట్రిప్స్ లేవు.',
    'delete': 'తొలగించు',
    'ready': 'GPS ఆన్ చేసి ప్రారంభించండి.',
    'tracking': 'బ్యాక్‌గ్రౌండ్‌లో ట్రాకింగ్ జరుగుతోంది...',
    'saved': 'ట్రిప్ సేవ్ అయింది!',
    'clear_confirm': 'మొత్తం డేటాను తొలగించాలా?',
    'cancel': 'రద్దు',
    'confirm': 'తొలగించు',
    'view_map': 'మ్యాప్ చూడటానికి ట్యాప్ చేయండి',
    'route_map': 'ప్రయాణ మార్గం మ్యాప్',
    'no_route': 'ఈ ట్రిప్ కోసం మ్యాప్ డేటా లేదు.',
  },
  'ta': {
    'name': 'தமிழ்',
    'title': 'ஜர்னி டிராக்கர்',
    'dist': 'மொத்த தூரம்',
    'dur': 'நேரம்',
    'start_time': 'தொடக்க நேரம்',
    'start_btn': 'பயணத்தைத் தொடங்கு',
    'finish_btn': 'பயணத்தை முடி',
    'daily': 'தினசரி',
    'weekly': 'வாரம்',
    'monthly': 'மாதம்',
    'yearly': 'வருடம்',
    'total_km': 'மொத்த கி.மீ',
    'total_time': 'மொத்த நேரம்',
    'trips': 'பயணங்கள்',
    'history': 'பயண வரலாறு',
    'clear_all': 'அனைத்தையும் அழி',
    'no_trips': 'தரவு எதுவும் இல்லை.',
    'delete': 'நீக்கு',
    'ready': 'GPS ஆன் செய்து தொடங்கவும்.',
    'tracking': 'பின்னணியில் கண்காணிக்கப்படுகிறது...',
    'saved': 'பயணம் சேமிக்கப்பட்டது!',
    'clear_confirm': 'அனைத்து தரவையும் அழிக்கவா?',
    'cancel': 'ரத்து',
    'confirm': 'அழி',
    'view_map': 'வரைபடத்தைப் பார்க்க தட்டவும்',
    'route_map': 'பயண வழி வரைபடம்',
    'no_route': 'வரைபடத் தரவு இல்லை.',
  },
  'gu': {
    'name': 'ગુજરાતી',
    'title': 'જર્ની ટ્રેકર',
    'dist': 'કુલ અંતર',
    'dur': 'સમયગાળો',
    'start_time': 'શરૂઆતનો સમય',
    'start_btn': 'મુસાફરી શરૂ કરો',
    'finish_btn': 'મુસાફરી પૂર્ણ કરો',
    'daily': 'દૈનિક',
    'weekly': 'સાપ્તાહિક',
    'monthly': 'માસિક',
    'yearly': 'વાર્ષિક',
    'total_km': 'કુલ કિમી',
    'total_time': 'કુલ સમય',
    'trips': 'ટ્રિપ્સ',
    'history': 'ટ્રિપ હિસ્ટ્રી',
    'clear_all': 'બધો ડેટા કાઢો',
    'no_trips': 'કોઈ ટ્રિપ નોંધાયેલ નથી.',
    'delete': 'કાઢી નાખો',
    'ready': 'GPS ચાલુ રાખો અને શરૂ કરો.',
    'tracking': 'બેકગ્રાઉન્ડમાં ટ્રેકિંગ ચાલુ છે...',
    'saved': 'ટ્રિપ સેવ થઈ ગઈ!',
    'clear_confirm': 'શું તમે બધો ડેટા કાઢી નાખવા માંગો છો?',
    'cancel': 'રદ કરો',
    'confirm': 'કાઢો',
    'view_map': 'નકશો જોવા માટે ટેપ કરો',
    'route_map': 'મુસાફરી રૂટ મેપ',
    'no_route': 'કોઈ રૂટ ડેટા ઉપલબ્ધ નથી.',
  },
  'kn': {
    'name': 'ಕನ್ನಡ',
    'title': 'ಜರ್ನಿ ಟ್ರ್ಯಾಕರ್',
    'dist': 'ಒಟ್ಟು ದೂರ',
    'dur': 'ಅವಧಿ',
    'start_time': 'ಪ್ರಾರಂಭದ ಸಮಯ',
    'start_btn': 'ಪ್ರಯಾಣ ಪ್ರಾರಂಭಿಸಿ',
    'finish_btn': 'ಪ್ರಯಾಣ ಮುಗಿಸಿ',
    'daily': 'ದೈನಂದಿನ',
    'weekly': 'ವಾರದ',
    'monthly': 'ತಿಂಗಳ',
    'yearly': 'ವಾರ್ಷಿಕ',
    'total_km': 'ಒಟ್ಟು ಕಿ.ಮೀ',
    'total_time': 'ಒಟ್ಟು ಸಮಯ',
    'trips': 'ಟ್ರಿಪ್ಸ್',
    'history': 'ಟ್ರಿಪ್ ಇತಿಹಾಸ',
    'clear_all': 'ಎಲ್ಲಾ ಡೇಟಾ ಅಳಿಸಿ',
    'no_trips': 'ಯಾವುದೇ ಟ್ರಿಪ್ ದಾಖಲಾಗಿಲ್ಲ.',
    'delete': 'ಅಳಿಸಿ',
    'ready': 'GPS ಆನ್ ಮಾಡಿ ಪ್ರಾರಂಭಿಸಿ.',
    'tracking': 'ಬ್ಯಾಕ್‌ಗ್ರೌಂಡ್ ಟ್ರ್ಯಾಕಿಂಗ್ ಚಾಲನೆಯಲ್ಲಿದೆ...',
    'saved': 'ಟ್ರಿಪ್ ಉಳಿಸಲಾಗಿದೆ!',
    'clear_confirm': 'ಎಲ್ಲಾ ಡೇಟಾ ಅಳಿಸಲು ಖಚಿತವೇ?',
    'cancel': 'ರದ್ದು',
    'confirm': 'ಅಳಿಸಿ',
    'view_map': 'ನಕ್ಷೆ ನೋಡಲು ಟ್ಯಾಪ್ ಮಾಡಿ',
    'route_map': 'ಪ್ರಯಾಣದ ಮಾರ್ಗ ನಕ್ಷೆ',
    'no_route': 'ಯಾವುದೇ ಮಾರ್ಗ ಡೇಟಾ ಇಲ್ಲ.',
  },
  'ml': {
    'name': 'മലയാളം',
    'title': 'ജേർണി ട്രാക്കർ',
    'dist': 'ആകെ ദൂരം',
    'dur': 'സമയം',
    'start_time': 'തുടങ്ങിയ സമയം',
    'start_btn': 'യാത്ര തുടങ്ങുക',
    'finish_btn': 'യാത്ര അവസാനിപ്പിക്കുക',
    'daily': 'ദിവസം',
    'weekly': 'ആഴ്ച',
    'monthly': 'മാസം',
    'yearly': 'വർഷം',
    'total_km': 'ആകെ കി.മീ',
    'total_time': 'ആകെ സമയം',
    'trips': 'ട്രിപ്പുകൾ',
    'history': 'യാത്രാ ചരിത്രം',
    'clear_all': 'എല്ലാം മായ്ക്കുക',
    'no_trips': 'ഡാറ്റ ലഭ്യമല്ല.',
    'delete': 'നീക്കം ചെയ്യുക',
    'ready': 'GPS ഓൺ ചെയ്ത് തുടങ്ങുക.',
    'tracking': 'പശ്ചാത്തലത്തിൽ ട്രാക്കിംഗ് നടക്കുന്നു...',
    'saved': 'ട്രിപ്പ് സേവ് ചെയ്തു!',
    'clear_confirm': 'എല്ലാ ഡാറ്റയും മായ്ക്കണോ?',
    'cancel': 'റദ്ദാക്കുക',
    'confirm': 'മായ്ക്കുക',
    'view_map': 'മാപ്പ് കാണാൻ ടാപ്പ് ചെയ്യുക',
    'route_map': 'യാത്രാ റൂട്ട് മാപ്പ്',
    'no_route': 'റൂട്ട് ഡാറ്റ ലഭ്യമല്ല.',
  },
  'pa': {
    'name': 'ਪੰਜਾਬੀ',
    'title': 'ਜਰਨੀ ਟਰੈਕਰ',
    'dist': 'ਕੁੱਲ ਦੂਰੀ',
    'dur': 'ਸਮਾਂ',
    'start_time': 'ਸ਼ੁਰੂਆਤੀ ਸਮਾਂ',
    'start_btn': 'ਯਾਤਰਾ ਸ਼ੁਰੂ ਕਰੋ',
    'finish_btn': 'ਯਾਤਰਾ ਖਤਮ ਕਰੋ',
    'daily': 'ਰੋਜ਼ਾਨਾ',
    'weekly': 'ਹਫ਼ਤਾਵਾਰੀ',
    'monthly': 'ਮਹੀਨਾਵਾਰ',
    'yearly': 'ਸਾਲਾਨਾ',
    'total_km': 'ਕੁੱਲ ਕਿਮੀ',
    'total_time': 'ਕੁੱਲ ਸਮਾਂ',
    'trips': 'ਟ੍ਰਿਪਸ',
    'history': 'ਟ੍ਰਿਪ ਹਿਸਟਰੀ',
    'clear_all': 'ਸਾਰਾ ਡੇਟਾ ਮਿਟਾਓ',
    'no_trips': 'ਕੋਈ ਡੇਟਾ ਨਹੀਂ ਮਿਲਿਆ।',
    'delete': 'ਮਿਟਾਓ',
    'ready': 'GPS ਚਾਲੂ ਰੱਖੋ ਅਤੇ ਸ਼ੁਰੂ ਕਰੋ।',
    'tracking': 'ਬੈਕਗ੍ਰਾਊਂਡ ਵਿੱਚ ਟਰੈਕਿੰਗ ਚੱਲ ਰਹੀ ਹੈ...',
    'saved': 'ਟ੍ਰਿਪ ਸੇਵ ਹੋ ਗਈ!',
    'clear_confirm': 'ਕੀ ਤੁਸੀਂ ਸਾਰਾ ਡੇਟਾ ਮਿਟਾਉਣਾ ਚਾਹੁੰਦੇ ਹੋ?',
    'cancel': 'ਰੱਦ ਕਰੋ',
    'confirm': 'ਮਿਟਾਓ',
    'view_map': 'ਨਕਸ਼ਾ ਦੇਖਣ ਲਈ ਟੈਪ ਕਰੋ',
    'route_map': 'ਯਾਤਰਾ ਰੂਟ ਮੈਪ',
    'no_route': 'ਕੋਈ ਰੂਟ ਡੇਟਾ ਨਹੀਂ ਹੈ।',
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

class _HomePageState extends State<HomePage> {
  static const String _dbKey = 'trips_db_v3';
  List<TripData> _trips = [];
  String _filter = 'daily';

  bool _isTracking = false;
  DateTime? _startTime;
  double _totalKm = 0.0;
  Position? _lastPos;
  DateTime? _lastMoveTime;
  bool _stopRecordedAtLast = false;
  List<List<double>> _routePoints = [];
  List<TripData> _stops = [];
  int _elapsedSec = 0;
  String _statusMsg = '';

  StreamSubscription<Position>? _posSub;
  Timer? _timer;

  String t(String key) => kTranslations[widget.lang]?[key] ?? kTranslations['en']![key]!;

  @override
  void initState() {
    super.initState();
    _loadTrips();
    // Ask permissions immediately on app launch
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _requestAllPermissions(silent: false);
    });
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadTrips() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_dbKey);
    if (raw != null) {
      final List decoded = jsonDecode(raw);
      setState(() {
        _trips = decoded.map((e) => Map<String, dynamic>.from(e)).toList();
      });
    }
  }

  Future<void> _saveTrips() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dbKey, jsonEncode(_trips));
  }

  Future<bool> _requestAllPermissions({bool silent = false}) async {
    // 1. Check GPS service
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      setState(() => _statusMsg = 'Please turn ON GPS / Location.');
      if (!silent) await Geolocator.openLocationSettings();
      return false;
    }

    // 2. Request Notification permission (Android 13+)
    if (await Permission.notification.isDenied) {
      await Permission.notification.request();
    }

    // 3. Request Foreground Location ("While using the app")
    var locStatus = await Permission.locationWhenInUse.status;
    if (!locStatus.isGranted) {
      locStatus = await Permission.locationWhenInUse.request();
      if (!locStatus.isGranted) {
        setState(() => _statusMsg = 'Location permission is required.');
        return false;
      }
    }

    // 4. Request Background Location ("Allow all the time")
    var bgStatus = await Permission.locationAlways.status;
    if (!bgStatus.isGranted && mounted) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Background Location Required'),
          content: const Text(
            'To track your delivery distance continuously even when the app is minimized, please select "Allow all the time" on the next screen.',
          ),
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

    return true;
  }

  Future<void> _startJourney() async {
    if (!await _requestAllPermissions()) return;

    setState(() {
      _isTracking = true;
      _startTime = DateTime.now();
      _totalKm = 0.0;
      _lastPos = null;
      _lastMoveTime = DateTime.now();
      _stopRecordedAtLast = false;
      _routePoints = [];
      _stops = [];
      _elapsedSec = 0;
      _statusMsg = t('tracking');
    });

    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_startTime != null) {
        setState(() {
          _elapsedSec = DateTime.now().difference(_startTime!).inSeconds;
        });
      }
    });

    final LocationSettings settings = AndroidSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 10,
      intervalDuration: const Duration(seconds: 3),
      foregroundNotificationConfig: const ForegroundNotificationConfig(
        notificationTitle: 'Journey Tracker Active',
        notificationText: 'Tracking your delivery distance & route in background',
        enableWakeLock: true,
      ),
    );

    _posSub = Geolocator.getPositionStream(locationSettings: settings).listen((Position pos) {
      if (pos.accuracy > 20) return;

      final now = DateTime.now();
      if (_lastPos != null) {
        final distMeters = Geolocator.distanceBetween(
          _lastPos!.latitude,
          _lastPos!.longitude,
          pos.latitude,
          pos.longitude,
        );

        if (distMeters >= 10 && (pos.speed >= 0.8 || distMeters >= 25)) {
          setState(() {
            _totalKm += (distMeters / 1000.0);
            _lastPos = pos;
            _lastMoveTime = now;
            _stopRecordedAtLast = false;
            _routePoints.add([pos.latitude, pos.longitude]);
            _statusMsg = 'GPS Locked (${pos.accuracy.round()}m)';
          });
        } else if (_lastMoveTime != null &&
            !_stopRecordedAtLast &&
            now.difference(_lastMoveTime!).inSeconds >= 120) {
          // Stopped for 2+ mins -> record a Stop pin
          _stops.add({
            'lat': _lastPos!.latitude,
            'lng': _lastPos!.longitude,
            'time': DateFormat('hh:mm a').format(now),
          });
          _stopRecordedAtLast = true;
        }
      } else {
        setState(() {
          _lastPos = pos;
          _lastMoveTime = now;
          _routePoints.add([pos.latitude, pos.longitude]);
          _statusMsg = 'GPS Locked (${pos.accuracy.round()}m)';
        });
      }
    });
  }

  Future<void> _finishJourney() async {
    await _posSub?.cancel();
    _timer?.cancel();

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
    };

    setState(() {
      _isTracking = false;
      _trips.insert(0, trip);
      _statusMsg = '${t('saved')} (${trip['distanceKm']} km)';
    });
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

  // Generate Bar Chart Data for Weekly / Monthly / Yearly
  List> _buildChartData() {
    final now = DateTime.now();
    final List> bars = [];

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
        bars.add({'label': DateFormat('E').format(day), 'km': km});
      }
    } else if (_filter == 'monthly') {
      for (int w = 1; w <= 5; w++) {
        double km = 0;
        for (final item in _trips) {
          final d = DateTime.parse(item['dateISO']);
          if (d.year == now.year && d.month == now.month) {
            final weekNum = ((d.day - 1) ~/ 7) + 1;
            if (weekNum == w) km += (item['distanceKm'] as num).toDouble();
          }
        }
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
    final sumKm = filtered.fold<double>(0.0, (p, e) => p + (e['distanceKm'] as num).toDouble());
    final sumSec = filtered.fold<int>(0, (p, e) => p + (e['durationSec'] as int));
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
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _isTracking ? Colors.red : widget.accentColor,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: _isTracking ? _finishJourney : _startJourney,
                      child: Text(
                        _isTracking ? t('finish_btn') : t('start_btn'),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _statusMsg.isEmpty ? t('ready') : _statusMsg,
                    style: TextStyle(fontSize: 12, color: widget.accentColor),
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
                                      Icon(Icons.map, size: 13, color: widget.accentColor),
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

  Widget _buildBarChart(List> data, Color bg) {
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

class RouteMapScreen extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final List rawRoute = (trip['route'] as List?) ?? [];
    final List rawStops = (trip['stops'] as List?) ?? [];

    final List<LatLng> points = rawRoute
        .map((p) => LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()))
        .toList();

    final List<Marker> markers = [];
    if (points.isNotEmpty) {
      // Start Pin (Green)
      markers.add(
        Marker(
          point: points.first,
          width: 36,
          height: 36,
          child: const Icon(Icons.play_circle_fill, color: Colors.green, size: 32),
        ),
      );
      // Finish Pin (Red)
      markers.add(
        Marker(
          point: points.last,
          width: 36,
          height: 36,
          child: const Icon(Icons.flag_circle, color: Colors.red, size: 32),
        ),
      );
      // Stop Pins (Orange)
      for (final s in rawStops) {
        markers.add(
          Marker(
            point: LatLng((s['lat'] as num).toDouble(), (s['lng'] as num).toDouble()),
            width: 30,
            height: 30,
            child: const Icon(Icons.pause_circle_filled, color: Colors.orange, size: 24),
          ),
        );
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Column(
        children: [
          Expanded(
            child: points.isEmpty
                ? Center(child: Text(noRouteMsg, style: const TextStyle(color: Colors.grey)))
                : FlutterMap(
                    options: MapOptions(
                      initialCenter: points[points.length ~/ 2],
                      initialZoom: 14.5,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.rijude.journey_tracker',
                      ),
                      PolylineLayer(
                        polylines: [
                          Polyline(points: points, color: Colors.red, strokeWidth: 4.5),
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
                    Text('${trip['distanceKm']} km', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: accentColor)),
                    const Text('Distance', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  ],
                ),
                Column(
                  children: [
                    Text(durationText, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: accentColor)),
                    const Text('Duration', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  ],
                ),
                Column(
                  children: [
                    Text('${rawStops.length}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.orange)),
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
