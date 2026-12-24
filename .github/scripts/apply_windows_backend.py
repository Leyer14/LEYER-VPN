from pathlib import Path
import shutil
root = Path(r'C:\leyer-source\app')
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
    s = s.replace('target_link_libraries(\${BINARY_NAME} PRIVATE "dwmapi.lib")', 'target_link_libraries(\${BINARY_NAME} PRIVATE "dwmapi.lib" "shell32.lib" "ole32.lib")', 1)
    cmake.write_text(s, encoding='utf-8')
manifest = runner / 'runner.exe.manifest'; s = manifest.read_text(encoding='utf-8')
if 'requireAdministrator' not in s:
    s = s.replace('  <compatibility xmlns=', '  <trustInfo xmlns="urn:schemas-microsoft-com:asm.v3"><security><requestedPrivileges><requestedExecutionLevel level="requireAdministrator" uiAccess="false"/></requestedPrivileges></security></trustInfo>\n  <compatibility xmlns=', 1)
    manifest.write_text(s, encoding='utf-8')
print('Windows native lifecycle bridge injected; administrator elevation enabled.')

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
      dynamic stripAndroidFilters(dynamic value) {
        if (value is List) return value.map(stripAndroidFilters).toList();
        if (value is Map) {
          final result = <String, dynamic>{};
          value.forEach((key, item) {
            final name = key.toString();
            if (name != 'include_package' && name != 'exclude_package') {
              result[name] = stripAndroidFilters(item);
            }
          });
          return result;
        }
        return value;
      }
      config = jsonEncode(stripAndroidFilters(jsonDecode(config)));
    }
    final ok = await _invoke<bool>(
"""
if old not in dart: raise SystemExit('saveConfig anchor missing')
dart_file.write_text(dart.replace(old, new, 1), encoding='utf-8')
