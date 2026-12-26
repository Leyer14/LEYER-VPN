from pathlib import Path
import shutil
import sys
root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(r'C:\leyer-source\app')
runner = root / 'windows' / 'runner'
overlay = Path(__file__).resolve().parents[1] / 'windows'
for name in ('leyer_windows_vpn.h', 'leyer_windows_vpn.cpp'):
    shutil.copy2(overlay / name, runner / name)
def replace(path, old, new):
    p = runner / path
    text = p.read_text(encoding='utf-8')
    if old not in text: raise SystemExit(f'Patch anchor missing: {path}: {old[:80]!r}')
    p.write_text(text.replace(old, new, 1), encoding='utf-8')
replace('flutter_window.h', '#include "win32_window.h"', '#include "win32_window.h"\n#include "leyer_windows_vpn.h"')
replace('flutter_window.h', 'std::unique_ptr<flutter::FlutterViewController> flutter_controller_;', 'std::unique_ptr<flutter::FlutterViewController> flutter_controller_;\n  std::unique_ptr<LeyerWindowsVpn> leyer_vpn_;')
replace('flutter_window.cpp', 'RegisterPlugins(flutter_controller_->engine());', 'RegisterPlugins(flutter_controller_->engine());\n  leyer_vpn_ = std::make_unique<LeyerWindowsVpn>(flutter_controller_->engine()->messenger());')
replace('flutter_window.cpp', 'if (flutter_controller_) {\n    flutter_controller_ = nullptr;', 'if (flutter_controller_) {\n    leyer_vpn_.reset();\n    flutter_controller_ = nullptr;')
cmake = runner / 'CMakeLists.txt'; s = cmake.read_text(encoding='utf-8')
if 'leyer_windows_vpn.cpp' not in s:
    s = s.replace('  "flutter_window.cpp"', '  "flutter_window.cpp"\n  "leyer_windows_vpn.cpp"', 1)
    s += '\ntarget_compile_definitions(${BINARY_NAME} PRIVATE "WIN32_LEAN_AND_MEAN")\n'
    s += 'target_link_libraries(${BINARY_NAME} PRIVATE "shell32.lib" "ole32.lib" "iphlpapi.lib" "crypt32.lib")\n'
    cmake.write_text(s, encoding='utf-8')
print('Windows native lifecycle bridge injected; VPN core will request elevation through UAC when connecting.')

# Windows does not support Android package-level split-tunnel filters.
dart_file = root / 'lib' / 'vpn' / 'box_vpn_client.dart'
dart = dart_file.read_text(encoding='utf-8')
if "import 'dart:io';" not in dart:
    dart = dart.replace("import 'dart:convert';", "import 'dart:io';" + chr(10) + "import 'dart:convert';", 1)
old = """  Future<bool> saveConfig(String config) async {
    final ok = await _invoke<bool>(
"""
new = """  Future<bool> saveConfig(String config) async {
    if (Platform.isWindows) {
      dynamic makeWindowsCompatible(dynamic value) {
        if (value is List) return value.map(makeWindowsCompatible).toList();
        if (value is Map) {
          final result = <String, dynamic>{};
          value.forEach((key, item) {
            final name = key.toString();
            if (name != 'include_package' && name != 'exclude_package') {
              result[name] = makeWindowsCompatible(item);
            }
          });
          if (result['type'] == 'tun') {
            result['interface_name'] = 'LEYER VPN';
            result['auto_route'] = true;
            result['strict_route'] = true;
            result.remove('platform');
          }
          if (result.containsKey('route') && result['route'] is Map) {
            (result['route'] as Map)['auto_detect_interface'] = true;
          }
          return result;
        }
        return value;
      }
      final decoded = jsonDecode(config);
      final compatible = makeWindowsCompatible(decoded);
      if (compatible is! Map) {
        throw const FormatException('VPN config root must be a JSON object');
      }
      final local = Platform.environment['LOCALAPPDATA'] ??
          Directory.systemTemp.path;
      final logDir = Directory('$local${Platform.pathSeparator}LEYER VPN${Platform.pathSeparator}logs');
      logDir.createSync(recursive: true);
      if (compatible['log'] is! Map) {
        compatible['log'] = <String, dynamic>{'level': 'info'};
      }
      final log = compatible['log'] as Map;
      log['output'] = '$local${Platform.pathSeparator}LEYER VPN${Platform.pathSeparator}logs${Platform.pathSeparator}sing-box.log';
      log['timestamp'] = true;
      config = jsonEncode(compatible);
    }
    final ok = await _invoke<bool>(
"""
dart_file.write_text(dart.replace(old, new, 1), encoding='utf-8')

# WIN32_LEAN_AND_MEAN removes the legacy shell declarations from windows.h.
# Flutter's standard runner utility still calls CommandLineToArgvW.
utils_cpp = runner / 'utils.cpp'
if utils_cpp.exists():
    utils_text = utils_cpp.read_text(encoding='utf-8')
    # WIN32_LEAN_AND_MEAN removes Shell API declarations from windows.h.
    # Establish Windows SDK macros before shellapi.h, and include vector
    # explicitly because utils.cpp uses std::vector.
    marker = '// LEYER Windows runner SDK includes'
    if marker not in utils_text:
        utils_text = (
            marker + '\n'
            '#include <windows.h>\n'
            '#include <shellapi.h>\n'
            '#include <vector>\n'
            + utils_text
        )
        utils_cpp.write_text(utils_text, encoding='utf-8')
