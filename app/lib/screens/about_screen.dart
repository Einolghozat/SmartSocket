import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../widgets/bulb.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});
  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  late final Future<PackageInfo> _packageInfo = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('درباره برنامه')),
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Bulb(on: true, size: 130),
          const SizedBox(height: 24),
          Text('پریز هوشمند', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 8),
          const Text('SmartSocket', textDirection: TextDirection.ltr,
            style: TextStyle(color: Colors.white60)),
          const SizedBox(height: 24),
          FutureBuilder<PackageInfo>(
            future: _packageInfo,
            builder: (context, result) {
              if (result.hasError) {
                return const Text('خواندن نسخه برنامه ممکن نشد',
                  style: TextStyle(color: Colors.redAccent));
              }
              final info = result.data;
              if (info == null) return const CircularProgressIndicator();
              return Column(children: [
                Text('نسخه ${info.version}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                if (info.buildNumber.isNotEmpty) Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('شماره ساخت ${info.buildNumber}',
                    style: const TextStyle(color: Colors.white54)),
                ),
              ]);
            },
          ),
          const SizedBox(height: 32),
          const Text('توسعه یافته توسط',
            style: TextStyle(color: Colors.white60)),
          const SizedBox(height: 8),
          const Text('محمد صدرا عین القضاتی',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
        ]),
      ),
    ),
  );
}

