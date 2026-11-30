import 'dart:async';
import 'dart:convert';
import 'dart:io';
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

const String kCurrentVersion = '1.8';
const String kAppVersion = 'App Version $kCurrentVersion';
const String kVersionJsonUrl =
    'https://raw.githubusercontent.com/BakerBalok/journey-tracker-apk/main/version.json';
const String kUpiId = 'Journeytraker@ptyes';
const String kBackupFilePath =
    '/storage/emulated/0/Download/journey_tracker_backup.json';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const JourneyTrackerApp());
}

Future<void> openGoogleMapsNav(double lat, double lng) async {
  final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving');
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
}

Future<void> openGoogleMapsRoute(
    double sLat, double sLng, double eLat, double eLng) async {
  final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&origin=$sLat,$sLng&destination=$eLat,$eLng&travelmode=driving');
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
}

Future<void> openNearestPlaceSearch(String query, double lat, double lng) async {
  final encoded = Uri.encodeComponent(query);
  final uri = Uri.parse('https://www.google.com/maps/search/$encoded/@$lat,$lng,15z');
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
    'live_map': 'लाइव्ह प्रवास प्रीव्यू',
    'no_route': 'या ट्रिपसाठी नकाशा डेटा नाही.',
    'mark_park': 'पार्किंग मार्क',
    'go_park': 'पार्किंगला जा',
    'park_hist': 'पार्किंग इतिहास',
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
    'live_map': 'లైవ్ ట్రావెల్ ప్రివ్యూ',
    'no_route': 'ఈ ట్రిప్ కోసం మ్యాప్ డేటా లేదు.',
    'mark_park': 'పార్కింగ్ మార్క్',
    'go_park': 'పార్కింగ్ వెళ్ళు',
    'park_hist': 'పార్కింగ్ హిస్టరీ',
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
    'live_map': 'நேரலை பயண முன்னோட்டம்',
    'no_route': 'வரைபடத் தரவு இல்லை.',
    'mark_park': 'பார்க்கிங் மார்க்',
    'go_park': 'பார்க்கிங் செல்',
    'park_hist': 'பார்க்கிங் வரலாறு',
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
    'live_map': 'લાઇવ ટ્રાવેલ પ્રીવ્યૂ',
    'no_route': 'કોઈ રૂટ ડેટા ઉપલબ્ધ નથી.',
    'mark_park': 'પાર્કિંગ માર્ક',
    'go_park': 'પાર્કિંગ જાઓ',
    'park_hist': 'પાર્કિંગ હિસ્ટ્રી',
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
    'live_map': 'ಲೈವ್ ಟ್ರಾವೆಲ್ ಪ್ರಿವ್ಯೂ',
    'no_route': 'ಯಾವುದೇ ಮಾರ್ಗ ಡೇಟಾ ಇಲ್ಲ.',
    'mark_park': 'ಪಾರ್ಕಿಂಗ್ ಮಾರ್ಕ್',
    'go_park': 'ಪಾರ್ಕಿಂಗ್ ಹೋಗಿ',
    'park_hist': 'ಪಾರ್ಕಿಂಗ್ ಇತಿಹಾಸ',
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
    'live_map': 'ലൈവ് ട്രാവൽ പ്രിവ്യൂ',
    'no_route': 'റൂട്ട് ഡാറ്റ ലഭ്യമല്ല.',
    'mark_park': 'പാർക്കിംഗ് മാർക്ക്',
    'go_park': 'പാർക്കിംഗിലേക്ക്',
    'park_hist': 'പാർക്കിംഗ് ചരിത്രം',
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
    'live_map': 'ਲਾਈਵ ਟ੍ਰੈਵਲ ਪ੍ਰੀਵਿਊ',
    'no_route': 'ਕੋਈ ਰੂਟ ਡੇਟਾ ਨਹੀਂ ਹੈ।',
    'mark_park': 'ਪਾਰਕਿੰਗ ਮਾਰਕ',
    'go_park': 'ਪਾਰਕਿੰਗ ਜਾਓ',
    'park_hist': 'ਪਾਰਕਿੰਗ ਹਿਸਟਰੀ',
  },
};

const List<Color> kAccentColors = [
  Color(0xFF0284C7),
  Color(0xFF16A34A),
  Color(0xFFDC2626),
  Color(0xFF7C3AED),
  Color(0xFFD97706),
];

const Color kRouteLineColor = Color(0xFFE11D48);
const Color kArrowColor = Color(0xFF2563EB);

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
        colorScheme:
            ColorScheme.fromSeed(seedColor: accent, brightness: Brightness.light),
        scaffoldBackgroundColor: const Color(0xFFF1F5F9),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme:
            ColorScheme.fromSeed(seedColor: accent, brightness: Brightness.dark),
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
  DateTime? _lastGpsPing;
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

  String t(String key) =>
      kTranslations[widget.lang]?[key] ?? kTranslations['en']![key]!;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadAllDataWithBackupRestore();
    _listenToGpsStatus();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _checkAndResumeActiveSession();
      await _checkGpsEnabledPrompt();
      _checkForAppUpdate();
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
        final Map<String, dynamic> data = jsonDecode(body);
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
                      foregroundColor: Colors.white),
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

    if (rawTrips != null) {
      final List decoded = jsonDecode(rawTrips);
      _trips = decoded.map((e) => Map<String, dynamic>.from(e)).toList();
    }
    if (rawParks != null) {
      final List decoded = jsonDecode(rawParks);
      _parkingSpots = decoded.map((e) => Map<String, dynamic>.from(e)).toList();
    }

    if (_trips.isEmpty && _parkingSpots.isEmpty) {
      try {
        final file = File(kBackupFilePath);
        if (await file.exists()) {
          final content = await file.readAsString();
          final Map<String, dynamic> backup = jsonDecode(content);
          if (backup['trips'] is List) {
            _trips = (backup['trips'] as List)
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
            await prefs.setString(_dbKey, jsonEncode(_trips));
          }
          if (backup['parkings'] is List) {
            _parkingSpots = (backup['parkings'] as List)
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
            await prefs.setString(_parkingKey, jsonEncode(_parkingSpots));
          }
        }
      } catch (_) {}
    }

    if (mounted) setState(() {});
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
      if (_isTracking) {
        _pollBackgroundPositionFallback();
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

  void _handleIncomingPosition(Position pos) {
    if (!_isTracking) return;
    if (pos.accuracy > 80) return;

    final now = DateTime.now();
    _lastGpsPing = now;

    if (_lastLat != null && _lastLng != null) {
      final distMeters = Geolocator.distanceBetween(
        _lastLat!,
        _lastLng!,
        pos.latitude,
        pos.longitude,
      );

      if (distMeters > 5000) return;

      if ((distMeters >= 8 && pos.speed >= 0.4) || distMeters >= 15) {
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
      _handleIncomingPosition(pos);
    } catch (_) {}
  }

  // Location-Aware SOS Emergency Bottom Sheet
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
              backgroundColor: Colors.indigo,
              child: Icon(icon, color: Colors.white)),
          const SizedBox(height: 4),
          Text(lbl,
              style:
                  const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
        ],
      ),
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
                              backgroundColor: Colors.indigo,
                              child: Icon(getParkingIcon(spot['type']),
                                  color: Colors.white, size: 20),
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

  void _showDonateDialog() {
    final TextEditingController amountCtrl = TextEditingController(text: '10');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.coffee_rounded, color: Colors.amber),
            SizedBox(width: 8),
            Text('Support Developer'),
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
                backgroundColor: Colors.green, foregroundColor: Colors.white),
            onPressed: () {
              final amt = amountCtrl.text.trim();
              if (amt.isNotEmpty) {
                Navigator.pop(ctx);
                openUpiDonate(amt);
              }
            },
            icon: const Icon(Icons.currency_rupee, size: 18),
            label: const Text('Donate Now'),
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
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: color.withOpacity(0.14),
              shape: BoxShape.circle,
              border: Border.all(color: color, width: 1.8),
            ),
            child: Icon(icon, color: color, size: 26),
          ),
          const SizedBox(height: 6),
          Text(label,
              style:
                  const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  void _showDeveloperSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.withOpacity(0.4),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: widget.accentColor, width: 2.5),
              ),
              child: const CircleAvatar(
                radius: 42,
                backgroundImage: AssetImage('developer.jpg'),
              ),
            ),
            const SizedBox(height: 10),
            const Text('Riju De',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const Text('App Developer • $kAppVersion',
                style: TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _roundSocialButton(
                  icon: Icons.camera_alt_rounded,
                  color: const Color(0xFFE1306C),
                  label: 'Instagram',
                  onTap: () =>
                      openExternalLink('https://www.instagram.com/_riju_de/'),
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
                  onTap: () => openExternalLink('mailto:rijude2002@gmail.com'),
                ),
              ],
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF5F259F),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  _showDonateDialog();
                },
                icon: const Icon(Icons.coffee_rounded),
                label: const Text('Buy Me a Coffee / Donate (UPI)',
                    style:
                        TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _checkForAppUpdate(manual: true);
              },
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Check for Updates'),
            ),
          ],
        ),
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
      _lastGpsPing = DateTime.now();
      _stopRecordedAtLast = false;
      _statusMsg = isResume ? 'Resumed active journey...' : t('tracking');
    });

    await _saveActiveSession();
    _broadcastLive();

    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_startTime != null) {
        setState(
            () => _elapsedSec = DateTime.now().difference(_startTime!).inSeconds);
        _broadcastLive();

        if (_lastGpsPing != null &&
            DateTime.now().difference(_lastGpsPing!).inSeconds >= 15) {
          _lastGpsPing = DateTime.now();
          _pollBackgroundPositionFallback();
        }
      }
    });

    final LocationSettings settings = AndroidSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 5,
      forceLocationManager: false,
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
    _posSub = Geolocator.getPositionStream(locationSettings: settings)
        .listen(_handleIncomingPosition);
  }

  Future<void> _finishJourney() async {
    await _posSub?.cancel();
    _timer?.cancel();
    await _clearActiveSession();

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
      'route': List.from(_routePoints),
      'stops': List.from(_stops),
      'parkings': List.from(_tripParkings),
    };

    // Save trip & reset live top card counters to 0
    setState(() {
      _isTracking = false;
      _trips.insert(0, trip);
      _totalKm = 0.0;
      _elapsedSec = 0;
      _startTime = null;
      _lastLat = null;
      _lastLng = null;
      _routePoints = [];
      _stops = [];
      _tripParkings = [];
      _statusMsg = '${t('saved')} ($savedKm km)';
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
        if (!_isTracking) {
          _totalKm = 0.0;
          _elapsedSec = 0;
          _startTime = null;
        }
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_dbKey);
      await prefs.remove(_parkingKey);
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF1E293B) : Colors.white;
    final innerColor =
        isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final filtered = _filteredTrips;

    final sumKm = filtered.fold<double>(
            0.0, (p, e) => p + (e['distanceKm'] as num).toDouble()) +
        (_isTracking ? _totalKm : 0.0);
    final sumSec =
        filtered.fold<int>(0, (p, e) => p + (e['durationSec'] as int)) +
            (_isTracking ? _elapsedSec : 0);
    final chartData = _buildChartData();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          t('title'),
          style:
              TextStyle(fontWeight: FontWeight.bold, color: widget.accentColor),
        ),
        actions: [
          // SOS Emergency Button next to Language & Theme
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade600,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 32),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20)),
                elevation: 2,
              ),
              onPressed: _showSosBottomSheet,
              icon: const Icon(Icons.sos_rounded, size: 18),
              label: const Text('SOS',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.translate),
            onSelected: widget.onSelectLang,
            itemBuilder: (_) => kTranslations.entries
                .map((e) =>
                    PopupMenuItem(value: e.key, child: Text(e.value['name']!)))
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
                      border: selected
                          ? Border.all(
                              color: isDark ? Colors.white : Colors.black,
                              width: 2.5)
                          : null,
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
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.08), blurRadius: 10)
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
                                  style: const TextStyle(
                                      fontSize: 12, color: Colors.grey)),
                              const SizedBox(height: 4),
                              Text(
                                '${_totalKm.toStringAsFixed(2)} km',
                                style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                    color: widget.accentColor),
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
                                  style: const TextStyle(
                                      fontSize: 12, color: Colors.grey)),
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
                  const SizedBox(height: 10),
                  Text(
                    '${t('start_time')}: ${_startTime != null ? DateFormat('hh:mm:ss a').format(_startTime!) : '--:--:--'}',
                    style: const TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor:
                                  _isTracking ? Colors.red : widget.accentColor,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14)),
                            ),
                            onPressed: _isTracking
                                ? _finishJourney
                                : () => _startJourney(),
                            child: Text(
                              _isTracking ? t('finish_btn') : t('start_btn'),
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold),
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
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.06), blurRadius: 8)
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.indigo,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _isMarkingParking ? null : _markParking,
                      icon: const Icon(Icons.local_parking, size: 18),
                      label: Text(_isMarkingParking ? '...' : t('mark_park'),
                          style: const TextStyle(fontSize: 12)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.teal,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _parkingSpots.isEmpty
                          ? null
                          : () => openGoogleMapsNav(
                                (_parkingSpots.first['lat'] as num).toDouble(),
                                (_parkingSpots.first['lng'] as num).toDouble(),
                              ),
                      icon: const Icon(Icons.directions_bike, size: 18),
                      label: Text(t('go_park'),
                          style: const TextStyle(fontSize: 12)),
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
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.08), blurRadius: 10)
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
                      _sumBox(
                          innerColor, sumKm.toStringAsFixed(2), t('total_km')),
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
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.08), blurRadius: 10)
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
                                color: Colors.red, fontSize: 12)),
                      ),
                    ],
                  ),
                  if (filtered.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(t('no_trips'),
                          style: const TextStyle(color: Colors.grey)),
                    )
                  else
                    ...filtered.map((item) {
                      final dateStr = DateFormat('dd MMM yyyy')
                          .format(DateTime.parse(item['dateISO']));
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
                            border: Border(
                                left: BorderSide(
                                    color: widget.accentColor, width: 4)),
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
                                  Text(
                                      '${item['startStr']} - ${item['endStr']}',
                                      style: const TextStyle(
                                          fontSize: 12, color: Colors.grey)),
                                  Text(_fmtHMSText(item['durationSec']),
                                      style: const TextStyle(
                                          fontSize: 12, color: Colors.grey)),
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
                                          color: widget.accentColor)),
                                  const SizedBox(height: 6),
                                  GestureDetector(
                                    onTap: () => _deleteTrip(item['id']),
                                    child: Text(t('delete'),
                                        style: const TextStyle(
                                            fontSize: 12, color: Colors.red)),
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

            // Clickable Developer Profile Pill & App Version 1.8
            GestureDetector(
              onTap: _showDeveloperSheet,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(30),
                  border:
                      Border.all(color: widget.accentColor.withOpacity(0.35)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircleAvatar(
                      radius: 12,
                      backgroundImage: AssetImage('developer.jpg'),
                    ),
                    const SizedBox(width: 8),
                    const Text('Developed by Riju De',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600)),
                    const SizedBox(width: 4),
                    Icon(Icons.info_outline_rounded,
                        size: 15, color: widget.accentColor),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            const Text(kAppVersion,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: Colors.grey)),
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
                  style: const TextStyle(fontSize: 9, color: Colors.grey),
                ),
                const SizedBox(height: 3),
                Container(
                  width: data.length > 8 ? 10 : 18,
                  height: barHeight,
                  decoration: BoxDecoration(
                    color: km > 0
                        ? widget.accentColor
                        : Colors.grey.withOpacity(0.25),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                const SizedBox(height: 5),
                Text(d['label'],
                    style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey)),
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
            Text(lbl, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}

// Location-Aware SOS Emergency Sheet
class _SosSheetContent extends StatefulWidget {
  final double? lastLat;
  final double? lastLng;

  const _SosSheetContent({this.lastLat, this.lastLng});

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
        req.headers.set('User-Agent', 'JourneyTrackerApp/1.8');
        final res = await req.close();
        if (res.statusCode == 200) {
          final body = await res.transform(utf8.decoder).join();
          final Map<String, dynamic> data = jsonDecode(body);
          final addr = (data['address'] as Map<String, dynamic>?) ?? {};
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

  List> _getRegionalEmergencyContacts() {
    if (_countryCode == 'US' || _countryCode == 'CA') {
      return [
        {
          'title': 'Emergency Police / Fire / Medical',
          'subtitle': 'National 911 Dispatch',
          'number': '911',
          'mapQuery': 'Police Station',
          'icon': Icons.local_police_rounded,
          'color': Colors.blue.shade700,
        },
      ];
    } else if (_countryCode == 'GB') {
      return [
        {
          'title': 'Emergency Services (UK)',
          'subtitle': 'Police, Ambulance & Fire',
          'number': '999',
          'mapQuery': 'Police Station',
          'icon': Icons.local_police_rounded,
          'color': Colors.blue.shade700,
        },
      ];
    }

    // India & State-Specific Emergency Numbers
    final bool isWestBengal =
        _stateName.toLowerCase().contains('west bengal') ||
            _areaName.toLowerCase().contains('kolkata') ||
            _areaName.toLowerCase().contains('bolpur') ||
            _areaName.toLowerCase().contains('purulia');

    return [
      {
        'title': 'Nearest Police Station',
        'subtitle': isWestBengal
            ? 'WB / Kolkata Police Control (100)'
            : 'Local Police Control Room (100)',
        'number': '100',
        'mapQuery': 'Police Station',
        'icon': Icons.local_police_rounded,
        'color': Colors.blue.shade700,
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
        'color': Colors.deepOrange,
      },
      {
        'title': 'National Emergency & Road Accident',
        'subtitle': isWestBengal
            ? 'All-in-One Helpline (112) / WB Disaster (1070)'
            : 'All-in-One Emergency Helpline (112)',
        'number': '112',
        'mapQuery': 'Traffic Police',
        'icon': Icons.support_agent_rounded,
        'color': Colors.teal.shade700,
      },
    ];
  }

  @override
  Widget build(BuildContext context) {
    final contacts = _getRegionalEmergencyContacts();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.withOpacity(0.4),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.emergency_share_rounded,
                  color: Colors.red.shade600, size: 26),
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
              color: Colors.red.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.red.withOpacity(0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.my_location_rounded,
                    color: Colors.red, size: 18),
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
                      backgroundColor: (c['color'] as Color).withOpacity(0.15),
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
                                  fontSize: 11.5, color: Colors.grey)),
                        ],
                      ),
                    ),
                    if (_lat != null && _lng != null)
                      IconButton(
                        tooltip: 'Nearest on Map',
                        icon: const Icon(Icons.near_me_rounded,
                            color: Colors.indigo),
                        onPressed: () => openNearestPlaceSearch(
                            c['mapQuery'], _lat!, _lng!),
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
                sendEmergencySms(
                    'SOS EMERGENCY! I need urgent help. My current location: $locLink ($_areaName)');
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
    required String label}) {
  return Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
            color: Colors.black87, borderRadius: BorderRadius.circular(6)),
        child: Text(label,
            style: const TextStyle(
                color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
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
            color: Colors.orange.shade900,
            borderRadius: BorderRadius.circular(5)),
        child: Text(timeLabel,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 8.5,
                fontWeight: FontWeight.bold)),
      ),
      const SizedBox(height: 2),
      Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: Colors.orange,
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

Widget _buildCompassButton(double rotationDeg, VoidCallback onResetNorth) {
  return GestureDetector(
    onTap: onResetNorth,
    child: Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.25),
              blurRadius: 6,
              offset: const Offset(0, 2))
        ],
      ),
      child: Transform.rotate(
        angle: rotationDeg * math.pi / 180,
        child: const Stack(
          alignment: Alignment.center,
          children: [
            Icon(Icons.explore_rounded, color: Color(0xFF1E293B), size: 28),
            Positioned(
              top: 3,
              child: Text('N',
                  style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.w900,
                      color: Colors.red)),
            ),
          ],
        ),
      ),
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

  const LiveMapScreen({
    super.key,
    required this.liveNotifier,
    required this.title,
    required this.accentColor,
  });

  @override
  State<LiveMapScreen> createState() => _LiveMapScreenState();
}

class _LiveMapScreenState extends State<LiveMapScreen> {
  final MapController _mapCtrl = MapController();
  double _rotation = 0.0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ValueListenableBuilder<TripData>(
        valueListenable: widget.liveNotifier,
        builder: (context, data, _) {
          final List rawRoute = (data['route'] as List?) ?? [];
          final List rawStops = (data['stops'] as List?) ?? [];
          final List rawParks = (data['parkings'] as List?) ?? [];
          final double km = (data['distanceKm'] as num?)?.toDouble() ?? 0.0;
          final int sec = (data['durationSec'] as int?) ?? 0;

          final List<LatLng> points = rawRoute
              .map((p) =>
                  LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()))
              .toList();

          if (points.isEmpty) {
            return const Center(
              child: Text('Start your journey to see live route on map.',
                  style: TextStyle(color: Colors.grey)),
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

          final double angle = points.length >= 2
              ? _calcBearing(points[points.length - 2], points.last)
              : 0.0;
          markers.add(
            Marker(
              point: points.last,
              width: 42,
              height: 42,
              child: Transform.rotate(
                angle: angle,
                child: const Icon(Icons.navigation,
                    color: kArrowColor, size: 36),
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
                        initialZoom: 16.0,
                        onPositionChanged: (pos, _) {
                          if (_rotation != _mapCtrl.camera.rotation) {
                            setState(() => _rotation = _mapCtrl.camera.rotation);
                          }
                        },
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}',
                          userAgentPackageName: 'com.rijude.journey_tracker',
                        ),
                        PolylineLayer(
                          polylines: [
                            Polyline(
                                points: points,
                                color: kRouteLineColor,
                                strokeWidth: 5.5),
                          ],
                        ),
                        MarkerLayer(markers: markers),
                      ],
                    ),
                    Positioned(
                      top: 14,
                      right: 14,
                      child: _buildCompassButton(_rotation, () {
                        _mapCtrl.rotate(0.0);
                        setState(() => _rotation = 0.0);
                      }),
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
                            color: widget.accentColor)),
                    Text('$h:$m:$s',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: widget.accentColor)),
                    const Text('LIVE',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.red)),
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
  late List<double> _cumDistances;
  late List<DateTime> _pointTimes;
  late List _rawStops;
  late List _rawParks;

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

    _allPoints = rawRoute
        .map((p) => LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()))
        .toList();

    final double totalTripKm =
        (widget.trip['distanceKm'] as num?)?.toDouble() ?? 0.0;
    final int totalDurSec = (widget.trip['durationSec'] as int?) ?? 0;
    final DateTime baseStart =
        DateTime.tryParse((widget.trip['dateISO'] ?? '').toString()) ??
            DateTime.now();

    // Precompute cumulative distance and timestamp at each route point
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

  String _fmtElapsed(Duration d) {
    final sec = d.inSeconds < 0 ? 0 : d.inSeconds;
    final h = sec ~/ 3600;
    final m = (sec % 3600) ~/ 60;
    final s = sec % 60;
    return '${h}h ${m}m ${s}s';
  }

  @override
  Widget build(BuildContext context) {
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
        final double angle = visiblePoints.length >= 2
            ? _calcBearing(
                visiblePoints[visiblePoints.length - 2], visiblePoints.last)
            : 0.0;
        markers.add(
          Marker(
            point: visiblePoints.last,
            width: 44,
            height: 44,
            child: Transform.rotate(
              angle: angle,
              child: const Icon(Icons.navigation, color: kArrowColor, size: 36),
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
              onPressed: () =>
                  _showNavigateDialog(context, _allPoints.first, _allPoints.last),
              icon: const Icon(Icons.navigation_rounded),
              label: const Text('Navigate'),
            ),
        ],
      ),
      floatingActionButton: _allPoints.length >= 2
          ? Padding(
              padding: const EdgeInsets.only(bottom: 132),
              child: FloatingActionButton.extended(
                onPressed: _togglePreview,
                backgroundColor: _isPlaying ? Colors.red : widget.accentColor,
                foregroundColor: Colors.white,
                icon: Icon(
                    _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                label: Text(_isPlaying ? 'Pause' : 'Preview'),
              ),
            )
          : null,
      body: Column(
        children: [
          Expanded(
            child: _allPoints.isEmpty
                ? Center(
                    child: Text(widget.noRouteMsg,
                        style: const TextStyle(color: Colors.grey)))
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
                                'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}',
                            userAgentPackageName: 'com.rijude.journey_tracker',
                          ),
                          PolylineLayer(
                            polylines: [
                              Polyline(
                                  points: visiblePoints,
                                  color: kRouteLineColor,
                                  strokeWidth: 5.5),
                            ],
                          ),
                          MarkerLayer(markers: markers),
                        ],
                      ),
                      Positioned(
                        top: 14,
                        right: 14,
                        child: _buildCompassButton(_rotation, () {
                          _mapCtrl.rotate(0.0);
                          setState(() => _rotation = 0.0);
                        }),
                      ),
                    ],
                  ),
          ),

          // Live Preview Progress Bar (Directly above Total Summary)
          if (_allPoints.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: widget.accentColor.withOpacity(0.1),
                border: Border(
                  top: BorderSide(color: widget.accentColor.withOpacity(0.25)),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Column(
                    children: [
                      Text('${currentKm.toStringAsFixed(2)} km',
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: kArrowColor)),
                      const Text('Covered KM',
                          style: TextStyle(fontSize: 11, color: Colors.grey)),
                    ],
                  ),
                  Column(
                    children: [
                      Text(_fmtElapsed(currentElapsed),
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: kArrowColor)),
                      const Text('Elapsed Time',
                          style: TextStyle(fontSize: 11, color: Colors.grey)),
                    ],
                  ),
                  Column(
                    children: [
                      Text(DateFormat('hh:mm:ss a').format(currentClock),
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: kRouteLineColor)),
                      const Text('At Time',
                          style: TextStyle(fontSize: 11, color: Colors.grey)),
                    ],
                  ),
                ],
              ),
            ),

          // Total Trip Summary Bar
          Container(
            padding: const EdgeInsets.all(14),
            color: Theme.of(context).cardColor,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Column(
                  children: [
                    Text('${widget.trip['distanceKm']} km',
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: widget.accentColor)),
                    const Text('Total Distance',
                        style: TextStyle(fontSize: 11.5, color: Colors.grey)),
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
                        style: TextStyle(fontSize: 11.5, color: Colors.grey)),
                  ],
                ),
                Column(
                  children: [
                    Text('${_rawStops.length}',
                        style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: Colors.orange)),
                    const Text('Stops',
                        style: TextStyle(fontSize: 11.5, color: Colors.grey)),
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
