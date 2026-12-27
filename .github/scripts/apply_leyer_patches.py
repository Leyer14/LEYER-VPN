from pathlib import Path
import sys

ROOT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("/tmp/leyer-source/LEYER-VPN/app")

# Consistent LEYER dark theme across every screen.
p = ROOT / "lib/main.dart"
s = p.read_text()
old = """            scaffoldBackgroundColor: const Color(0xFF08060D),
            canvasColor: const Color(0xFF08060D),
            appBarTheme: const AppBarTheme(
              backgroundColor: Color(0xFF08060D),
              foregroundColor: Color(0xFFF7F2FF),
              surfaceTintColor: Colors.transparent,
              elevation: 0,
            ),
            useMaterial3: true,"""
new = """            scaffoldBackgroundColor: const Color(0xFF09070F),
            canvasColor: const Color(0xFF09070F),
            appBarTheme: const AppBarTheme(
              backgroundColor: Color(0xFF09070F),
              foregroundColor: Color(0xFFF7F2FF),
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              centerTitle: false,
            ),
            cardTheme: CardThemeData(
              color: const Color(0xFF15111D),
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              margin: const EdgeInsets.symmetric(vertical: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: Color(0xFF2D2538)),
              ),
            ),
            dividerTheme: const DividerThemeData(
              color: Color(0xFF2D2538),
              thickness: 1,
              space: 1,
            ),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: const Color(0xFF15111D),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: Color(0xFF3B304A)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: Color(0xFF3B304A)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(
                  color: Color(0xFFB77AFF),
                  width: 1.6,
                ),
              ),
            ),
            filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF8F56E8),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                textStyle: const TextStyle(fontWeight: FontWeight.w700),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            outlinedButtonTheme: OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFE9D9FF),
                side: const BorderSide(color: Color(0xFF5B4772)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            dialogTheme: DialogThemeData(
              backgroundColor: const Color(0xFF17121F),
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
                side: const BorderSide(color: Color(0xFF30263D)),
              ),
            ),
            snackBarTheme: SnackBarThemeData(
              behavior: SnackBarBehavior.floating,
              backgroundColor: const Color(0xFF21192C),
              contentTextStyle: const TextStyle(color: Color(0xFFF7F2FF)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            listTileTheme: const ListTileThemeData(
              iconColor: Color(0xFFC49AFF),
              minVerticalPadding: 8,
            ),
            useMaterial3: true,"""
if old not in s:
    raise SystemExit("Dark ThemeData anchor not found")
p.write_text(s.replace(old, new, 1))

# One-tap connect: probe the active direction and select a reachable node.
p = ROOT / "lib/controllers/home_controller/ping_orchestration.dart"
s = p.read_text()
surface_anchor = "  Future<void> reloadProxies();\n"
surface_insert = "  Future<void> reloadProxies();\n  void _applyGroups(List<CcGroup> ccGroups);\n  Future<bool> switchNode(String nodeTag);\n"
if surface_anchor not in s:
    raise SystemExit("PingMixin surface anchor not found")
s = s.replace(surface_anchor, surface_insert, 1)
method_anchor = "  /// Mass URLTest на всех нодах активной группы — параллельные\n"
method_insert = """  /// One-tap connect helper: probe the active direction and select the
  /// fastest outbound that actually answers the configured reachability URL.
  Future<bool> autoSelectWorkingServer() async {
    if (!_state.tunnelUp) return false;

    // Native tunnel status may arrive before the first groups snapshot.
    for (var attempt = 0; attempt < 12; attempt++) {
      if (!_state.tunnelUp) return false;
      if (_state.selectedGroup != null && _state.nodes.isNotEmpty) break;
      try {
        final fresh = await _cc.getGroups();
        if (fresh != null) _applyGroups(fresh);
      } catch (e) {
        _addDebug(DebugSource.app, 'Auto-connect: groups pull failed: $e');
      }
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }

    final group = _state.selectedGroup;
    final nodes = List<String>.from(_state.nodes);
    if (group == null || nodes.isEmpty || !_state.tunnelUp) {
      _addDebug(DebugSource.app, 'Auto-connect: no nodes in active direction');
      return false;
    }

    _addDebug(DebugSource.app,
        'Auto-connect: probing ${nodes.length} nodes in $group');
    if (_massPingRunning) cancelMassPing();
    await runMassUrltest(order: nodes);

    // Never apply probe results to a direction changed while tests were running.
    if (!_state.tunnelUp || _state.selectedGroup != group) return false;
    final delays = _state.delayByDirection[group] ?? const <String, int>{};
    final working = nodes
        .where((tag) => _state.activeModel[tag]?.type != 'block')
        .where((tag) => !_state.activeModel.hasNoInternetRoute(tag))
        .where((tag) => delays.containsKey(tag) && delays[tag]! >= 0)
        .toList()
      ..sort((a, b) => delays[a]!.compareTo(delays[b]!));

    if (working.isEmpty) {
      _addDebug(DebugSource.app,
          'Auto-connect: no outbound passed the reachability test');
      return false;
    }

    final best = working.first;
    _addDebug(DebugSource.app,
        'Auto-connect: selected $best (${delays[best]} ms)');
    if (_state.activeInGroup != best) {
      final switched = await switchNode(best);
      if (!switched) return false;
    }
    return _state.tunnelUp && _state.activeInGroup == best;
  }

  /// Mass URLTest на всех нодах активной группы — параллельные
"""
if method_anchor not in s:
    raise SystemExit("Mass URLTest method anchor not found")
s = s.replace(method_anchor, method_insert, 1)
p.write_text(s)

# Wire the one-tap auto-selection into the existing Start button flow.
p = ROOT / "lib/screens/home_screen.dart"
s = p.read_text()
old = """    await _runWithCoreRejectGuard();
    // §219 — inline error-snackbar удалён: он был мёртвым кодом. start()
"""
new = """    await _runWithCoreRejectGuard();
    // LEYER: after starting the tunnel, test the current direction and select
    // the fastest outbound that actually answers. Never leave a dead pool
    // looking like a successful connection.
    if (mounted && _controller.state.tunnelUp) {
      final selected = await _controller.autoSelectWorkingServer();
      if (mounted && !selected && _controller.state.tunnelUp) {
        await _controller.stop();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Не найден рабочий сервер. Обновите список серверов и попробуйте снова.'),
            duration: Duration(seconds: 5),
          ));
        }
      }
    }
    // §219 — inline error-snackbar удалён: он был мёртвым кодом. start()
"""
if old not in s:
    raise SystemExit("Start flow insertion anchor not found")
s = s.replace(old, new, 1)
p.write_text(s)
# Add a separately maintained, traffic-verified subscription on first connect.
# It is refreshed hourly; a CDN mirror is tried if GitHub is blocked.
p = ROOT / "lib/screens/home_screen.dart"
s = p.read_text()
if "import '../models/server_list.dart' show SubscriptionServers;" not in s:
    s = s.replace("import '../models/home_state.dart';", "import '../models/home_state.dart';\nimport '../models/server_list.dart' show SubscriptionServers;", 1)
start_anchor = """    if (!mounted) return;
    // §107 гейт: pending-изменения или пересборка в полёте — сначала довести
"""
start_insert = """    if (!mounted) return;
    // LEYER: load a second independently maintained server source on first tap.
    // Nodes are published after real HTTP-through-proxy checks and refreshed hourly.
    const autoServerSources = <String>[
      'https://radarhub.top/v2ray.txt',
      'https://raw.githubusercontent.com/Au1rxx/free-vpn-subscriptions/main/output/v2ray-base64.txt',
    ];
    var autoSourceReady = _subController.entries.any(
      (entry) => entry.list is SubscriptionServers &&\n          autoServerSources.contains((entry.list as SubscriptionServers).url) &&\n          entry.list.nodes.isNotEmpty,
    );
    if (!autoSourceReady) {
      for (final sourceUrl in autoServerSources) {
        final existingIndex = _subController.entries.indexWhere((entry) => entry.list is SubscriptionServers &&\n            (entry.list as SubscriptionServers).url == sourceUrl);
        if (existingIndex >= 0) {
          if (_subController.entries[existingIndex].list.nodes.isNotEmpty) {
            autoSourceReady = true;
            break;
          }
          await _subController.removeAt(existingIndex);
        }
        final beforeCount = _subController.entries.length;
        try {
          await _subController.addFromInput(sourceUrl);
          if (_subController.lastError == null &&
              _subController.entries.length > beforeCount &&
              _subController.entries[beforeCount].list.nodes.isNotEmpty) {
            autoSourceReady = true;
            AppLog.I.info('Auto-connect source loaded: $sourceUrl');
            break;
          }
          AppLog.I.warning('Auto-connect source returned no usable nodes: $sourceUrl');
        } catch (e) {
          AppLog.I.warning('Auto-connect source failed: $sourceUrl ($e)');
        }
        if (_subController.entries.length > beforeCount) {
          await _subController.removeAt(beforeCount);
        }
      }
    }
    if (!autoSourceReady) {
      AppLog.I.warning('No new auto-connect source available; using existing sources');
    }
    // §107 гейт: pending-изменения или пересборка в полёте — сначала довести
"""
if start_anchor not in s:
    raise SystemExit("Start flow source insertion anchor not found")
s = s.replace(start_anchor, start_insert, 1)
p.write_text(s)
# Make the shield on the no-servers landing screen the actual one-tap connect control.
p = ROOT / "lib/screens/home/widgets/add_server_cta.dart"
s = p.read_text()
if "import '../../../models/server_list.dart' show SubscriptionServers;" not in s:
    s = s.replace(
        "import '../../../controllers/subscription_controller.dart';",
        "import '../../../controllers/subscription_controller.dart';\nimport '../../../models/server_list.dart' show SubscriptionServers;",
        1,
    )
field_anchor = "  late final AnimationController _pulse = AnimationController(\n"
if "_autoConnectBusy" not in s:
    s = s.replace(
        field_anchor,
        "  bool _autoConnectBusy = false;\n\n" + field_anchor,
        1,
    )
method_anchor = "  void _openSubscriptions() {\n"
method_insert = """  Future<void> _autoConnect() async {
    if (_autoConnectBusy || widget.controller.state.tunnelUp) return;
    setState(() => _autoConnectBusy = true);
    const sources = <String>[
      'https://raw.githubusercontent.com/Au1rxx/free-vpn-subscriptions/main/output/v2ray-base64.txt',
      'https://cdn.jsdelivr.net/gh/Au1rxx/free-vpn-subscriptions@main/output/v2ray-base64.txt',
    ];
    try {
      var ready = widget.subController.entries.any(
        (entry) => entry.list is SubscriptionServers &&
            sources.contains((entry.list as SubscriptionServers).url) &&
            entry.list.nodes.isNotEmpty,
      );
      if (!ready) {
        for (final url in sources) {
          final existing = widget.subController.entries.indexWhere(
            (entry) => entry.list is SubscriptionServers &&
                (entry.list as SubscriptionServers).url == url,
          );
          if (existing >= 0) {
            if (widget.subController.entries[existing].list.nodes.isNotEmpty) {
              ready = true;
              break;
            }
            await widget.subController.removeAt(existing);
          }
          final before = widget.subController.entries.length;
          try {
            await widget.subController.addFromInput(url);
            if (widget.subController.lastError == null &&
                widget.subController.entries.length > before &&
                widget.subController.entries[before].list.nodes.isNotEmpty) {
              ready = true;
              break;
            }
          } catch (_) {}
          if (widget.subController.entries.length > before) {
            await widget.subController.removeAt(before);
          }
        }
      }
      if (!ready) {
        throw Exception('Не удалось загрузить список серверов');
      }
      await regenerateSourcesConfig(widget.subController, widget.controller);
      await widget.controller.start();
      if (!mounted) return;
      if (!widget.controller.state.tunnelUp) {
        throw Exception('Не удалось запустить VPN-туннель');
      }
      final connected = await widget.controller.autoSelectWorkingServer();
      if (!connected) {
        await widget.controller.stop();
        throw Exception('Не найден доступный сервер. Попробуйте позже.');
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('VPN подключён автоматически')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Автоподключение не удалось: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _autoConnectBusy = false);
    }
  }

  void _openSubscriptions() {
"""
if method_anchor not in s:
    raise SystemExit("AddServerCta method anchor not found")
s = s.replace(method_anchor, method_insert, 1)
anim_anchor = "                  AnimatedBuilder(\n                    animation: _pulse,\n"
anim_insert = "                  GestureDetector(\n                    behavior: HitTestBehavior.opaque,\n                    onTap: _autoConnectBusy ? null : _autoConnect,\n                    child: AnimatedBuilder(\n                      animation: _pulse,\n"
if anim_anchor not in s:
    raise SystemExit("AddServerCta shield widget anchor not found")
s = s.replace(anim_anchor, anim_insert, 1)
end_anchor = "                    },\n                  ),\n                  SizedBox(height: dense ? 14 : 22),\n"
end_insert = "                    },\n                    ),\n                  ),\n                  SizedBox(height: dense ? 14 : 22),\n"
if end_anchor not in s:
    raise SystemExit("AddServerCta shield widget closing anchor not found")
s = s.replace(end_anchor, end_insert, 1)
shield_anchor = "                              child: const Icon(\n                                Icons.shield_rounded,\n                                size: 44,\n                                color: violet,\n                              ),"
shield_insert = """                              child: _autoConnectBusy
                                  ? const SizedBox(
                                      width: 30,
                                      height: 30,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 3,
                                        color: violet,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.shield_rounded,
                                      size: 44,
                                      color: violet,
                                    ),"""
if shield_anchor not in s:
    raise SystemExit("AddServerCta shield icon anchor not found")
s = s.replace(shield_anchor, shield_insert, 1)
p.write_text(s)

# Windows one-tap connect has no libbox CommandClient bridge: verify the
# actual default-route egress directly through the active Wintun tunnel.
p = ROOT / "lib/controllers/home_controller.dart"
s = p.read_text()
if "import 'dart:io';" not in s:
    s = s.replace("import 'dart:convert';", "import 'dart:io';\\nimport 'dart:convert';", 1)
p.write_text(s)

p = ROOT / "lib/controllers/home_controller/ping_orchestration.dart"
s = p.read_text()
win_anchor = "  Future<bool> autoSelectWorkingServer() async {\\n    if (!_state.tunnelUp) return false;\\n"
win_insert = """  Future<bool> autoSelectWorkingServer() async {
    if (!_state.tunnelUp) return false;
    if (Platform.isWindows) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 8);
      try {
        final request = await client
            .getUrl(Uri.parse('https://api.ipify.org'))
            .timeout(const Duration(seconds: 8));
        request.headers.set('Cache-Control', 'no-cache');
        final response = await request.close().timeout(
              const Duration(seconds: 8),
            );
        final body = await utf8.decoder.bind(response).join().timeout(
              const Duration(seconds: 5),
            );
        final exitIp = InternetAddress.tryParse(body.trim());
        if (response.statusCode == 200 && exitIp != null) {
          _addDebug(DebugSource.app,
              'Windows VPN egress verified: ${exitIp.address}');
          return _state.tunnelUp;
        }
        _addDebug(DebugSource.app,
            'Windows VPN egress check failed: HTTP ${response.statusCode}');
        return false;
      } catch (e) {
        _addDebug(DebugSource.app, 'Windows VPN egress check failed: $e');
        return false;
      } finally {
        client.close(force: true);
      }
    }
"""
if win_anchor not in s:
    raise SystemExit("Windows egress probe insertion anchor not found")
s = s.replace(win_anchor, win_insert, 1)
p.write_text(s)

field_anchor = "  StreamSubscription<TunnelStatusEvent>? _statusSub;\\n"
field_insert = """  StreamSubscription<TunnelStatusEvent>? _statusSub;
  String? _windowsBaselinePublicIp;
"""
if field_anchor not in s:
    raise SystemExit("Windows baseline IP field anchor not found")
s = s.replace(field_anchor, field_insert, 1)

helper_anchor = "  Future<bool> _startInternal() async {"
helper_insert = """  Future<String?> _readWindowsPublicIp() async {
    if (!Platform.isWindows) return null;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 5);
    try {
      final request = await client
          .getUrl(Uri.parse('https://api.ipify.org'))
          .timeout(const Duration(seconds: 5));
      final response = await request.close().timeout(
            const Duration(seconds: 5),
          );
      final body = await utf8.decoder.bind(response).join().timeout(
            const Duration(seconds: 4),
          );
      final address = InternetAddress.tryParse(body.trim());
      return response.statusCode == 200 ? address?.address : null;
    } catch (e) {
      _addDebug(DebugSource.app, 'Windows baseline IP check unavailable: $e');
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<bool> _startInternal() async {"""
if helper_anchor not in s:
    raise SystemExit("Windows baseline IP helper anchor not found")
s = s.replace(helper_anchor, helper_insert, 1)
s = s.replace("""  Future<bool> _startInternal() async {
    if (!await _staleConfigGate()) return false;
    await _pushNotificationLabels();""", """  Future<bool> _startInternal() async {
    if (!await _staleConfigGate()) return false;
    if (Platform.isWindows) {
      _windowsBaselinePublicIp = await _readWindowsPublicIp();
      if (_windowsBaselinePublicIp != null) {
        _addDebug(DebugSource.app,
            'Windows pre-VPN public IP: $_windowsBaselinePublicIp');
      }
    }
    await _pushNotificationLabels();""", 1)
p.write_text(s)

p = ROOT / "lib/controllers/home_controller/ping_orchestration.dart"
s = p.read_text()
mixin_anchor = "  Future<bool> switchNode(String nodeTag);\\n"
mixin_insert = "  Future<bool> switchNode(String nodeTag);\\n  String? get _windowsBaselinePublicIp;\\n"
if mixin_anchor not in s:
    raise SystemExit("PingMixin Windows baseline getter anchor not found")
s = s.replace(mixin_anchor, mixin_insert, 1)
needle = """        if (response.statusCode == 200 && exitIp != null) {
          _addDebug(DebugSource.app,
              'Windows VPN egress verified: ${exitIp.address}');
          return _state.tunnelUp;
        }"""
replacement = """        if (response.statusCode == 200 && exitIp != null) {
          if (_windowsBaselinePublicIp != null &&
              exitIp.address == _windowsBaselinePublicIp) {
            _addDebug(DebugSource.app,
                'Windows VPN did not change the public egress IP');
            return false;
          }
          _addDebug(DebugSource.app,
              'Windows VPN egress verified: ${exitIp.address}');
          return _state.tunnelUp;
        }"""
if needle not in s:
    raise SystemExit("Windows egress compare anchor not found")
s = s.replace(needle, replacement, 1)
p.write_text(s)
# Wake-only recovery: probe the real data path, then escalate gently.
p = ROOT / "lib/controllers/home_controller.dart"
s = p.read_text()
field_anchor = "  bool _inBackground = false;\\n"
field_insert = """  bool _inBackground = false;

  // Wake-only recovery: no periodic probes and no work while the app sleeps.
  bool _wakeHealInFlight = false;
  DateTime? _lastWakeHealAt;
  static const _wakeHealCooldown = Duration(minutes: 5);

"""
if field_anchor not in s:
    raise SystemExit("HomeController background-state anchor not found")
s = s.replace(field_anchor, field_insert, 1)

method_anchor = "  Future<void> _resyncOnResume() async {"
method_insert = """  Future<bool?> _wakeHealProbe() async {
    if (!_state.tunnelUp) return null;
    final tag = _state.activeInGroup;
    if (tag == null || tag.isEmpty) {
      _addDebug(DebugSource.app, 'Wake heal skipped: no active outbound');
      return null;
    }
    if (_state.activeModel[tag]?.type == 'block' ||
        _state.activeModel.hasNoInternetRoute(tag)) {
      _addDebug(DebugSource.app, 'Wake heal skipped: active outbound has no internet route');
      return null;
    }
    try {
      final group = _state.selectedGroup;
      final result = await _cc.urlTestOutbound(
        tag,
        link: pingUrlFor(group),
        timeoutMs: pingTimeoutFor(group),
      );
      _addDebug(
        DebugSource.app,
        'Wake heal probe $tag: ' + (result.ok ? 'reachable' : 'failed'),
      );
      return result.ok;
    } catch (e) {
      _addDebug(DebugSource.app, 'Wake heal probe error: $e');
      return false;
    }
  }

  /// Event-driven recovery after the app returns to foreground. First checks
  /// actual traffic reachability, then resets stale sockets, then reloads the
  /// core runtime. No timer runs while the device is asleep.
  Future<void> _wakeHealOnResume() async {
    if (_disposed || !_state.tunnelUp || _state.busy || _wakeHealInFlight) {
      return;
    }
    final now = DateTime.now();
    final last = _lastWakeHealAt;
    if (last != null && now.difference(last) < _wakeHealCooldown) return;

    _wakeHealInFlight = true;
    _lastWakeHealAt = now;
    try {
      // Let Android finish re-acquiring Wi-Fi/mobile data before probing.
      await Future<void>.delayed(const Duration(milliseconds: 700));
      if (_disposed || !_state.tunnelUp || _state.busy) return;
      final initialProbe = await _wakeHealProbe();
      if (initialProbe != false) return;

      // Before touching the tunnel, ask URLTest groups to move away from the
      // failed active node when an alternate member is available.
      final failedTag = _state.activeInGroup;
      if (failedTag != null && failedTag.isNotEmpty) {
        _addDebug(DebugSource.app, 'Wake heal: test alternate nodes for $failedTag');
        await runNodeUrltest(failedTag);
        await Future<void>.delayed(const Duration(milliseconds: 900));
        if (_disposed || !_state.tunnelUp || _state.busy) return;
        final switchedProbe = await _wakeHealProbe();
        if (switchedProbe != false) {
          _addDebug(DebugSource.app, 'Wake heal: alternate outbound is reachable');
          return;
        }
      }

      if (_disposed || !_state.tunnelUp || _state.busy) return;
      _addDebug(DebugSource.app, 'Wake heal rung 1: resetNetwork');
      final resetOk = await _vpn.resetNetwork();
      _addDebug(DebugSource.app, 'Wake heal resetNetwork → $resetOk');
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      if (_disposed || !_state.tunnelUp || _state.busy) return;
      final resetProbe = await _wakeHealProbe();
      if (resetProbe == true) {
        _addDebug(DebugSource.app, 'Wake heal recovered after resetNetwork');
        return;
      }
      if (resetProbe == null) return;

      if (_disposed || !_state.tunnelUp || _state.busy) return;
      _addDebug(DebugSource.app, 'Wake heal rung 2: reloadVPN');
      final reloadOk = await _vpn.reloadVPN();
      _addDebug(DebugSource.app, 'Wake heal reloadVPN → $reloadOk');
      if (!reloadOk) {
        if (!_disposed && _state.tunnelUp) {
          _emit(_state.copyWith(
            lastError: const ErrMsg(ErrKey.tunnelNotResponding),
          ));
        }
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 2500));
      if (_disposed || !_state.tunnelUp || _state.busy) return;
      final reloadProbe = await _wakeHealProbe();
      if (reloadProbe == true) {
        _addDebug(DebugSource.app, 'Wake heal recovered after reloadVPN');
        return;
      }
      if (reloadProbe == null) return;
      if (!_disposed && _state.tunnelUp) {
        _addDebug(DebugSource.app, 'Wake heal exhausted: data path still unavailable');
        _emit(_state.copyWith(
          lastError: const ErrMsg(ErrKey.tunnelNotResponding),
        ));
      }
    } catch (e) {
      _addDebug(DebugSource.app, 'Wake heal failed: $e');
    } finally {
      _wakeHealInFlight = false;
    }
  }

  Future<void> _resyncOnResume() async {"""
if method_anchor not in s:
    raise SystemExit("HomeController resume-method anchor not found")
s = s.replace(method_anchor, method_insert, 1)

old_resume = "    if (_state.tunnelUp) unawaited(_cc.resumeClients());"
new_resume = """    if (_state.tunnelUp) {
      try {
        await _cc.resumeClients();
      } catch (e) {
        _addDebug(DebugSource.app, 'CC resume clients failed: $e');
      }
    }"""
if old_resume not in s:
    raise SystemExit("HomeController resumeClients anchor not found")
s = s.replace(old_resume, new_resume, 1)

old_tail = """      _startHeartbeat();
      unawaited(_checkHeartbeat());
    }
  }
}"""
new_tail = """      _startHeartbeat();
      unawaited(_checkHeartbeat());
      unawaited(_wakeHealOnResume());
    }
  }
}"""
if old_tail not in s:
    raise SystemExit("HomeController resume tail anchor not found")
p.write_text(s.replace(old_tail, new_tail, 1))


# Windows desktop: Android foreground-notification methods have no Windows handler.
p = ROOT / "lib/vpn/box_vpn_client.dart"
s = p.read_text(encoding="utf-8")
if "import 'dart:io' show Platform;" not in s:
    anchor = "import 'dart:convert';"
    if anchor not in s:
        raise SystemExit("BoxVpnClient import anchor not found")
    s = s.replace(anchor, anchor + "\\nimport 'dart:io' show Platform;", 1)
old_title = """  Future<bool> setNotificationTitle(String title) async {
    final ok = await _invoke<bool>(
"""
new_title = """  Future<bool> setNotificationTitle(String title) async {
    if (!Platform.isAndroid) return true;
    final ok = await _invoke<bool>(
"""
if old_title not in s:
    raise SystemExit("setNotificationTitle anchor not found")
s = s.replace(old_title, new_title, 1)
old_text = """  Future<bool> setNotificationText(String text) async {
    final ok = await _invoke<bool>(
"""
new_text = """  Future<bool> setNotificationText(String text) async {
    if (!Platform.isAndroid) return true;
    final ok = await _invoke<bool>(
"""
if old_text not in s:
    raise SystemExit("setNotificationText anchor not found")
s = s.replace(old_text, new_text, 1)
p.write_text(s, encoding="utf-8")
