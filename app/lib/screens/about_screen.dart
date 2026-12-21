import 'package:flutter/material.dart';
import '../services/version_info.dart';
import '../widgets/safe_bottom.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key, this.openDonate = false});
  final bool openDonate;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('О приложении')),
      body: ListView(
        padding: const EdgeInsets.all(20).withSafeBottom(context),
        children: [
          const SizedBox(height: 28),
          Center(
            child: Container(
              width: 104, height: 104,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(30),
                gradient: const LinearGradient(colors: [Color(0xFFB77AFF), Color(0xFF7541D8)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                boxShadow: [BoxShadow(color: Color(0x479A5CE8), blurRadius: 28, offset: Offset(0, 10))],
              ),
              child: const Icon(Icons.shield_rounded, color: Colors.white, size: 58),
            ),
          ),
          const SizedBox(height: 20),
          const Center(child: Text('LEYER VPN', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900, letterSpacing: 1.2))),
          const SizedBox(height: 6),
          Center(child: Text('Версия ${VersionInfo.I.version}', style: TextStyle(color: cs.onSurfaceVariant))),
          const SizedBox(height: 30),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
              child: Column(children: [
                Icon(Icons.verified_user_outlined, size: 30, color: cs.primary),
                const SizedBox(height: 10),
                const Text('Приватность и свобода в сети', textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text('Управляйте подключением и выбирайте подходящий сервер в несколько касаний.', textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant, height: 1.4)),
              ]),
            ),
          ),
          const SizedBox(height: 26),
          const Center(child: Text('Product by Leyer Testing', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: .3))),
        ],
      ),
    );
  }
}
