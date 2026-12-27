import 'package:flutter/material.dart';

import '../../../controllers/home_controller.dart';
import '../../../controllers/subscription_controller.dart';
import '../../../services/subscription/auto_updater.dart';
import '../../subscriptions_screen.dart';
import '../../chain_edit/chain_edit_flow.dart' show regenerateSourcesConfig;
import '../../warp_wizard_screen.dart';
import '../../../services/l10n/locale_controller.dart';

/// LEYER VPN branded empty state. All existing import and WARP flows are kept.
class AddServerCta extends StatefulWidget {
  const AddServerCta({
    super.key,
    required this.controller,
    required this.subController,
    required this.autoUpdater,
    required this.onRestoreFromBackup,
    this.onReceiveFromPhone,
  });

  final HomeController controller;
  final SubscriptionController subController;
  final AutoUpdater autoUpdater;
  final VoidCallback onRestoreFromBackup;
  final VoidCallback? onReceiveFromPhone;

  @override
  State<AddServerCta> createState() => _AddServerCtaState();
}

class _AddServerCtaState extends State<AddServerCta>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _openSubscriptions() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SubscriptionsScreen(
          subController: widget.subController,
          homeController: widget.controller,
          autoUpdater: widget.autoUpdater,
        ),
      ),
    );
  }

  static const _freeCountries = <({String name, String flag, String slug})>[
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

  static const _countryCodes = <String, String>{'united-kingdom': 'GB', 'germany': 'DE', 'hong-kong': 'HK', 'netherlands': 'NL', 'singapore': 'SG', 'united-states': 'US', 'taiwan': 'TW', 'france': 'FR', 'south-korea': 'KR', 'japan': 'JP'};

  void _openFreeServers() {
    const violet = Color(0xFFB77AFF);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF100B18),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.78,
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 42, height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 6),
                child: Text(
                  'Бесплатные серверы',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(22, 0, 22, 12),
                child: Text(
                  'Выберите страну. Список узлов обновляется автоматически.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
              ),
              Expanded(
                child: ListView.separated(
                  itemCount: _freeCountries.length + 1,
                  separatorBuilder: (_, __) => const Divider(
                    height: 1, indent: 72, color: Colors.white10,
                  ),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: Color(0xFF7541D8),
                          child: Icon(Icons.add_link, color: Colors.white),
                        ),
                        title: const Text('Добавить свой сервер'),
                        subtitle: const Text('Импорт ссылки или подписки'),
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _openSubscriptions();
                        },
                      );
                    }
                    final country = _freeCountries[index - 1];
                    return ListTile(
                      leading: Text(country.flag,
                          style: const TextStyle(fontSize: 27)),
                      title: Text(country.name,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: const Text('Рекомендуемые узлы · обновление каждые 6 ч'),
                      trailing: const Icon(Icons.add_circle_outline,
                          color: violet),
                      onTap: () async {
                        Navigator.pop(sheetContext);
                        final url =
                            'https://radarhub.top/regions/${_countryCodes[country.slug]}.txt';
                        try {
                          await widget.subController.addFromInput(url);
                          if (widget.subController.lastError != null) {
                            if (!mounted) return;
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Не удалось импортировать серверы: '
                                  '${country.name}.',
                                ),
                              ),
                            );
                            return;
                          }
                          await regenerateSourcesConfig(
                            widget.subController, widget.controller,
                          );
                          if (!mounted) return;
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Подписка «${country.name}» добавлена. '
                                'Проверьте список серверов.',
                              ),
                            ),
                          );
                        } catch (_) {
                          if (!mounted) return;
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Не удалось загрузить серверы: '
                                '${country.name}. Попробуйте позже.',
                              ),
                            ),
                          );
                        }
                      },
                    );
                  },
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 10, 20, 16),
                child: Text(
                  'Бесплатные узлы сторонних операторов: возможны отключения. '
                  'Не используйте их для банков и важных аккаунтов.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: Colors.white54),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openWarp() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => WarpWizardScreen(
          subController: widget.subController,
          onAdded: () async {
            await regenerateSourcesConfig(
              widget.subController,
              widget.controller,
            );
          },
          autoStart: true,
          onConnect: widget.controller.start,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    const violet = Color(0xFFB77AFF);
    const deepViolet = Color(0xFF7541D8);
    final compact = MediaQuery.sizeOf(context).height < 760;

    return LayoutBuilder(
      builder: (context, constraints) {
        final dense = constraints.maxHeight < 560 || compact;
        return Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(22, dense ? 10 : 20, 22, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedBuilder(
                    animation: _pulse,
                    builder: (context, child) {
                      final t = Curves.easeInOut.transform(_pulse.value);
                      return Transform.scale(
                        scale: 0.985 + t * 0.018,
                        child: Container(
                          width: dense ? 112 : 136,
                          height: dense ? 112 : 136,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                violet.withOpacity(0.30 + t * 0.12),
                                violet.withOpacity(0.10 + t * 0.05),
                                violet.withOpacity(0.01),
                              ],
                              stops: const [0, 0.62, 1],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: violet.withOpacity(0.12 + t * 0.12),
                                blurRadius: 28 + t * 16,
                                spreadRadius: 2 + t * 3,
                              ),
                            ],
                          ),
                          child: Center(
                            child: Container(
                              width: dense ? 76 : 92,
                              height: dense ? 76 : 92,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFF171020),
                                border: Border.all(
                                  color: violet.withOpacity(0.75),
                                  width: 1.6,
                                ),
                              ),
                              child: const Icon(
                                Icons.shield_rounded,
                                size: 44,
                                color: violet,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  SizedBox(height: dense ? 14 : 22),
                  Text(
                    'LEYER VPN',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: violet,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 3.4,
                    ),
                  ),
                  const SizedBox(height: 9),
                  Text(
                    getLocalText.s('Add a server'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 9),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: Text(
                      getLocalText.s(
                        'Add a server or connect a subscription to protect your connection.',
                      ),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                  ),
                  SizedBox(height: dense ? 18 : 26),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      color: violet.withOpacity(0.09),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: violet.withOpacity(0.24)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.radio_button_unchecked_rounded,
                          color: violet,
                          size: 19,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            getLocalText.s('Disconnected'),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: dense ? 14 : 20),
                  SizedBox(
                    width: double.infinity,
                    height: 60,
                    child: FilledButton.icon(
                      onPressed: _openFreeServers,
                      icon: const Icon(Icons.add_rounded, size: 25),
                      label: Text(
                        getLocalText.s('Add a server'),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: deepViolet,
                        foregroundColor: Colors.white,
                        elevation: 5,
                        shadowColor: violet.withOpacity(0.32),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                    ),
                  ),
                  if (!widget.controller.state.tunnelUp) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: OutlinedButton.icon(
                        onPressed: _openWarp,
                        icon: const Icon(Icons.cloud_outlined, size: 21),
                        label: Text(
                          getLocalText.s('Get free WARP servers'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: violet,
                          side: BorderSide(color: violet.withOpacity(0.55)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 2,
                    children: [
                      if (widget.onReceiveFromPhone != null)
                        TextButton.icon(
                          onPressed: widget.onReceiveFromPhone,
                          icon: const Icon(Icons.qr_code_2, size: 18),
                          label: Text(getLocalText.s('Receive from phone')),
                          style: TextButton.styleFrom(
                            foregroundColor: cs.onSurfaceVariant,
                          ),
                        ),
                      TextButton.icon(
                        onPressed: widget.onRestoreFromBackup,
                        icon: const Icon(Icons.history_rounded, size: 18),
                        label: Text(getLocalText.s('Restore from backup')),
                        style: TextButton.styleFrom(
                          foregroundColor: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
