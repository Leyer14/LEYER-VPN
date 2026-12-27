import 'package:flutter/material.dart';
import '../controllers/home_controller.dart';
import '../controllers/subscription_controller.dart';
import 'chain_edit/chain_edit_flow.dart' show regenerateSourcesConfig;

// LEYER VPN: reusable country picker, available from the main navigation.
class FreeServerPickerScreen extends StatefulWidget {
  const FreeServerPickerScreen({super.key, required this.controller, required this.subController});
  final HomeController controller;
  final SubscriptionController subController;
  @override
  State<FreeServerPickerScreen> createState() => _FreeServerPickerScreenState();
}

class _FreeServerPickerScreenState extends State<FreeServerPickerScreen> {
  static const countries = <({String name, String flag, String slug})>[
    (name: 'Великобритания', flag: '🇬🇧', slug: 'united-kingdom'),
    (name: 'Германия', flag: '🇩🇪', slug: 'germany'),
    (name: 'Гонконг', flag: '🇭🇰', slug: 'hong-kong'),
    (name: 'Нидерланды', flag: '🇳🇱', slug: 'netherlands'),
    (name: 'Сингапур', flag: '🇸🇬', slug: 'singapore'),
    (name: 'США', flag: '🇺🇸', slug: 'united-states'),
    (name: 'Тайвань', flag: '🇹🇼', slug: 'taiwan'),
    (name: 'Франция', flag: '🇫🇷', slug: 'france'),
    (name: 'Южная Корея', flag: '🇰🇷', slug: 'south-korea'),
    (name: 'Япония', flag: '🇯🇵', slug: 'japan'),
  ];
  String? loading;
  static const countryCodes = <String, String>{'united-kingdom': 'GB', 'germany': 'DE', 'hong-kong': 'HK', 'netherlands': 'NL', 'singapore': 'SG', 'united-states': 'US', 'taiwan': 'TW', 'france': 'FR', 'south-korea': 'KR', 'japan': 'JP'};

  Future<void> add(({String name, String flag, String slug}) country) async {
    if (loading != null) return;
    setState(() => loading = country.slug);
    try {
      await widget.subController.addFromInput('https://radarhub.top/regions/${countryCodes[country.slug]}.txt');
      if (widget.subController.lastError != null) throw StateError('Import failed');
      await regenerateSourcesConfig(widget.subController, widget.controller);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Серверы ${country.name} добавлены')));
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Не удалось загрузить серверы ${country.name}. Попробуйте ещё раз.')));
    } finally {
      if (mounted) setState(() => loading = null);
    }
  }

  Future<void> addWarp() async {
    if (loading != null) return;
    setState(() => loading = 'warp');
    try {
      final account = await widget.subController.addWarp(
        persistentKeepalive: 25,
      );
      if (account == null || widget.subController.lastError != null) {
        throw StateError('WARP registration failed');
      }
      await regenerateSourcesConfig(widget.subController, widget.controller);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cloudflare WARP добавлен. Выберите его в списке серверов.'),
        ),
      );
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Не удалось добавить Cloudflare WARP. Попробуйте позже.'),
        ),
      );
    } finally {
      if (mounted) setState(() => loading = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Выбор страны'),
        leading: IconButton(tooltip: 'На главный экран', icon: const Icon(Icons.home_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(colors: [Color(0xFF2A1743), Color(0xFF171020)], begin: Alignment.topLeft, end: Alignment.bottomRight),
              border: Border.all(color: const Color(0xFF9B62E8).withOpacity(.45)),
            ),
            child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.public_rounded, color: Color(0xFFC69AFF), size: 30),
              SizedBox(height: 10),
              Text('Выберите расположение', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white)),
              SizedBox(height: 5),
              Text('Добавим серверы выбранной страны. Вы сможете вернуться сюда и сменить страну в любой момент.', style: TextStyle(color: Colors.white70, height: 1.4)),
            ]),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: cs.primaryContainer,
                        child: Icon(Icons.cloud_rounded, color: cs.primary),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Cloudflare WARP', style: TextStyle(fontWeight: FontWeight.w800)),
                            SizedBox(height: 3),
                            Text('Бесплатный резервный маршрут', style: TextStyle(fontSize: 12, color: Colors.white70)),
                          ],
                        ),
                      ),
                      if (loading == 'warp')
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Если публичные серверы не подключаются, можно добавить отдельный маршрут Cloudflare WARP.',
                    style: TextStyle(fontSize: 12, color: Colors.white70, height: 1.4),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: loading == null ? addWarp : null,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Добавить WARP'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          for (final country in countries)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                leading: CircleAvatar(radius: 24, backgroundColor: cs.primaryContainer, child: Text(country.flag, style: const TextStyle(fontSize: 24))),
                title: Text(country.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Бесплатные узлы · обновляемая подписка'),
                trailing: loading == country.slug ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(Icons.chevron_right_rounded, color: cs.primary),
                onTap: loading == null ? () => add(country) : null,
              ),
            ),
          const SizedBox(height: 8),
          const Text('Бесплатные серверы принадлежат сторонним операторам и могут временно отключаться. Не используйте их для банковских операций и важных аккаунтов.', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Colors.white54, height: 1.4)),
        ],
      ),
    );
  }
}
