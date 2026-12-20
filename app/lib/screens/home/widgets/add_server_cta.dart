import 'package:flutter/material.dart';

import '../../../controllers/home_controller.dart';
import '../../../controllers/subscription_controller.dart';
import '../../../services/subscription/auto_updater.dart';
import '../../subscriptions_screen.dart';
import '../../chain_edit/chain_edit_flow.dart' show regenerateSourcesConfig;
import '../../warp_wizard_screen.dart';
import '../../../services/l10n/locale_controller.dart';

/// Branded empty state for LEYER VPN. Existing import and WARP flows are kept.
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

  void _openWarp() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => WarpWizardScreen(
          subController: widget.subController,
          onAdded: () async {
            await regenerateSourcesConfig(
                widget.subController, widget.controller);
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
    final accent = cs.primary;
    final isDark = theme.brightness == Brightness.dark;

    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxHeight < 560;
      return Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, compact ? 12 : 24, 24, 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AnimatedBuilder(
                animation: _pulse,
                builder: (context, child) {
                  final t = Curves.easeInOut.transform(_pulse.value);
                  return Transform.scale(
                    scale: 0.985 + t * 0.025,
                    child: Container(
                      width: compact ? 112 : 142,
                      height: compact ? 112 : 142,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(colors: [
                          accent.withOpacity(0.30 + t * 0.12),
                          accent.withOpacity(0.10 + t * 0.05),
                          accent.withOpacity(0.015),
                        ], stops: const [0, 0.58, 1]),
                        boxShadow: [BoxShadow(
                          color: accent.withOpacity(0.13 + t * 0.13),
                          blurRadius: 28 + t * 18,
                          spreadRadius: 2 + t * 4,
                        )],
                      ),
                      child: Center(child: Container(
                        width: compact ? 76 : 96,
                        height: compact ? 76 : 96,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isDark ? const Color(0xFF171020) : cs.surface,
                          border: Border.all(
                              color: accent.withOpacity(0.65), width: 1.5),
                        ),
                        child: Icon(Icons.shield_outlined,
                            size: compact ? 38 : 48, color: accent),
                      )),
                    ),
                  );
                },
              ),
              SizedBox(height: compact ? 18 : 28),
              Text('LEYER VPN', textAlign: TextAlign.center,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 3.2,
                  )),
              const SizedBox(height: 10),
              Text(getLocalText.s('Your connection starts here'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  )),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 330),
                child: Text(
                  getLocalText.s(
                    'Add a server or connect a subscription to protect your connection.',
                  ),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant, height: 1.55),
                ),
              ),
              SizedBox(height: compact ? 22 : 30),
              SizedBox(
                width: double.infinity,
                height: 58,
                child: FilledButton.icon(
                  onPressed: _openSubscriptions,
                  icon: const Icon(Icons.add_rounded, size: 23),
                  label: Text(getLocalText.s('Add a server'),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
                  style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18)),
                    elevation: 0,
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
                    label: Text(getLocalText.s('Get free WARP servers'),
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: accent,
                      side: BorderSide(color: accent.withOpacity(0.55)),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18)),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 4,
                  children: [
                if (widget.onReceiveFromPhone != null)
                  TextButton.icon(
                    onPressed: widget.onReceiveFromPhone,
                    icon: const Icon(Icons.qr_code_2, size: 18),
                    label: Text(getLocalText.s('Receive from phone')),
                    style: TextButton.styleFrom(
                        foregroundColor: cs.onSurfaceVariant),
                  ),
                TextButton.icon(
                  onPressed: widget.onRestoreFromBackup,
                  icon: const Icon(Icons.history_rounded, size: 18),
                  label: Text(getLocalText.s('Restore from backup')),
                  style: TextButton.styleFrom(
                      foregroundColor: cs.onSurfaceVariant),
                ),
              ]),
            ]),
          ),
        ),
      );
    });
  }
}
