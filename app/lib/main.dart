import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/devices_screen.dart';
import 'services/device_store.dart';
import 'widgets/bulb.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SmartSocketApp());
}

class SmartSocketApp extends StatefulWidget {
  const SmartSocketApp({super.key});
  @override
  State<SmartSocketApp> createState() => _SmartSocketAppState();
}

class _SmartSocketAppState extends State<SmartSocketApp> with WidgetsBindingObserver {
  final store = DeviceStore();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(store.initialize());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    store.setForeground(state == AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'پریز هوشمند',
    debugShowCheckedModeBanner: false,
    locale: const Locale('fa'),
    supportedLocales: const [Locale('fa'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF3DD6BB), brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: const Color(0xFF0D171E),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
      ),
      cardTheme: const CardThemeData(
        margin: EdgeInsets.zero,
        color: Color(0xFF17262F),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(24))),
      ),
    ),
    home: _Splash(store: store),
  );
}

class _Splash extends StatefulWidget {
  const _Splash({required this.store});
  final DeviceStore store;
  @override
  State<_Splash> createState() => _SplashState();
}

class _SplashState extends State<_Splash> with SingleTickerProviderStateMixin {
  late final AnimationController _glow;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
      ..repeat(reverse: true);
    _timer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) => DevicesScreen(store: widget.store),
      ));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _glow,
            builder: (_, child) => Opacity(opacity: .65 + .35 * _glow.value, child: child),
            child: const Bulb(on: true, size: 150),
          ),
          const SizedBox(height: 32),
          Text('پریز هوشمند', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 10),
          const Text('کنترل ساده، همین نزدیکی', style: TextStyle(color: Colors.white60)),
        ],
      ),
    ),
  );
}

