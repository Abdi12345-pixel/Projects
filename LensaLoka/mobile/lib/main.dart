import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'api_client.dart';
import 'screens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');
  runApp(const LensaLokaApp());
}

class LensaLokaApp extends StatefulWidget {
  const LensaLokaApp({super.key});

  @override
  State<LensaLokaApp> createState() => _LensaLokaAppState();
}

class _LensaLokaAppState extends State<LensaLokaApp> {
  final _api = ApiClient();
  Map<String, dynamic>? _user;
  bool _ready = false;
  String? _startupError;

  int? get _paymentReturnBookingId {
    if (Uri.base.queryParameters['payment'] != 'success') return null;
    return int.tryParse(Uri.base.queryParameters['booking_id'] ?? '');
  }

  bool get _premiumPaymentReturned =>
      Uri.base.queryParameters['premium'] == 'success';

  Future<void> _initialize() async {
    await _api.restoreToken();
    if (_api.isAuthenticated) {
      try {
        _user = await _api.me();
        if (_premiumPaymentReturned && _user?['role'] == 'vendor') {
          try {
            await _api.syncPremiumPayment();
            _user = await _api.me();
          } on ApiException catch (error) {
            if (error.statusCode != 404 && error.statusCode != 409) rethrow;
          }
        }
      } on ApiException catch (error) {
        if (error.statusCode == 401) {
          await _api.clearSession();
        } else {
          _startupError = error.message;
        }
      } catch (error) {
        _startupError = 'Server API belum dapat dijangkau: $error';
      }
    }
    if (mounted) setState(() => _ready = true);
  }

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  @override
  void dispose() {
    _api.dispose();
    super.dispose();
  }

  Future<void> _setUser(Map<String, dynamic> user) async {
    setState(() {
      _user = user;
      _startupError = null;
    });
  }

  Future<void> _signOut() async {
    try {
      await _api.logout();
    } finally {
      if (mounted) setState(() => _user = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    const forest = Color(0xFF2D3C26);
    const gold = Color(0xFFC2A05B);
    const cream = Color(0xFFF4EBD5);
    return MaterialApp(
      title: 'LensaLoka',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: forest,
          primary: forest,
          secondary: gold,
          surface: cream,
        ),
        scaffoldBackgroundColor: cream,
        textTheme: const TextTheme(
          headlineSmall: TextStyle(
            fontFamily: 'serif',
            color: Color(0xFF2D3C26),
            fontWeight: FontWeight.w700,
          ),
          titleLarge: TextStyle(
            fontFamily: 'serif',
            color: Color(0xFF2D3C26),
            fontWeight: FontWeight.w700,
          ),
          titleMedium: TextStyle(
            fontFamily: 'serif',
            color: Color(0xFF2D3C26),
            fontWeight: FontWeight.w700,
          ),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: forest,
          foregroundColor: Color(0xFFE2C67F),
          surfaceTintColor: Colors.transparent,
          centerTitle: false,
          titleTextStyle: TextStyle(
            fontFamily: 'serif',
            fontSize: 21,
            fontWeight: FontWeight.w700,
            color: Color(0xFFE2C67F),
          ),
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFFFFFCF4),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFFE2D4B5)),
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: cream,
          indicatorColor: const Color(0xFFE6D5AA),
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return TextStyle(
              color: selected ? forest : const Color(0xFF857B65),
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            );
          }),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: forest,
            foregroundColor: cream,
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: forest,
            side: const BorderSide(color: Color(0xFFBBA36D)),
            minimumSize: const Size.fromHeight(46),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFFFFCF4),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: Color(0xFFE0D3B7)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: Color(0xFFE0D3B7)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: gold, width: 1.5),
          ),
        ),
      ),
      home: !_ready
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : AppShell(
              api: _api,
              user: _user,
              onUserChanged: _setUser,
              onSignOut: _signOut,
              initialBookingId: _paymentReturnBookingId,
              startupMessage: _startupError,
            ),
    );
  }
}
