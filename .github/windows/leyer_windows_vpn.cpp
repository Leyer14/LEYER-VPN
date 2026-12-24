#include "leyer_windows_vpn.h"
#include <shlobj.h>
#include <shellapi.h>
#include <filesystem>
#include <fstream>
#include <sstream>
#include <vector>

namespace {
std::wstring Quote(const std::wstring& s) { return L"\"" + s + L"\""; }
}
LeyerWindowsVpn::LeyerWindowsVpn(flutter::BinaryMessenger* messenger) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "com.leadaxe.lxbox/methods", &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const MethodCall& call, auto result) {
    HandleMethod(call, std::move(result));
  });
}
LeyerWindowsVpn::~LeyerWindowsVpn() { Stop(); }
std::wstring LeyerWindowsVpn::DataDir() const {
  PWSTR path = nullptr;
  if (FAILED(SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &path))) return L".";
  std::wstring dir(path); CoTaskMemFree(path);
  dir += L"\\LEYER VPN";
  std::filesystem::create_directories(dir);
  return dir;
}
std::wstring LeyerWindowsVpn::ConfigPath() const { return DataDir() + L"\\config.json"; }
bool LeyerWindowsVpn::IsRunning() {
  if (!process_) return false;
  DWORD code = 0;
  if (!GetExitCodeProcess(process_, &code) || code != STILL_ACTIVE) {
    CloseHandle(process_); process_ = nullptr;
    if (thread_) { CloseHandle(thread_); thread_ = nullptr; }
    status_ = "Stopped"; return false;
  }
  return true;
}
bool LeyerWindowsVpn::Start(std::string* error) {
  if (IsRunning()) return true;
  wchar_t module[MAX_PATH] = {};
  GetModuleFileNameW(nullptr, module, MAX_PATH);
  const auto exe = std::filesystem::path(module).parent_path() / L"sing-box.exe";
  if (!std::filesystem::exists(exe)) { *error = "Не найден sing-box.exe рядом с приложением"; return false; }
  if (!std::filesystem::exists(ConfigPath())) { *error = "Сначала импортируйте конфигурацию VPN"; return false; }
  const std::wstring parameters = L"run -c " + Quote(ConfigPath());
  SHELLEXECUTEINFOW launch{};
  launch.cbSize = sizeof(launch);
  launch.fMask = SEE_MASK_NOCLOSEPROCESS;
  launch.lpVerb = L"runas";
  launch.lpFile = exe.c_str();
  launch.lpParameters = parameters.c_str();
  launch.lpDirectory = exe.parent_path().c_str();
  launch.nShow = SW_HIDE;
  if (!ShellExecuteExW(&launch) || !launch.hProcess) {
    const DWORD code = GetLastError();
    *error = code == ERROR_CANCELLED ? "Запуск VPN отменён в окне контроля учётных записей Windows." :
      "Не удалось запустить sing-box.exe с правами администратора (Win32 error " + std::to_string(code) + ")";
    return false;
  }
  process_ = launch.hProcess;
  thread_ = nullptr;
  Sleep(350);
  if (!IsRunning()) { *error = "sing-box завершился при запуске. Проверьте конфигурацию и журнал."; return false; }
  status_ = "Started"; return true;
}
void LeyerWindowsVpn::Stop() {
  if (IsRunning()) { TerminateProcess(process_, 0); WaitForSingleObject(process_, 5000); }
  if (process_) { CloseHandle(process_); process_ = nullptr; }
  if (thread_) { CloseHandle(thread_); thread_ = nullptr; }
  status_ = "Stopped";
}
void LeyerWindowsVpn::HandleMethod(const MethodCall& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto& method = call.method_name();
  if (method == "saveConfig") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (!args) { result->Success(flutter::EncodableValue(false)); return; }
    auto it = args->find(flutter::EncodableValue("config"));
    if (it == args->end() || !std::holds_alternative<std::string>(it->second)) { result->Success(flutter::EncodableValue(false)); return; }
    std::ofstream out(ConfigPath(), std::ios::binary | std::ios::trunc);
    out << std::get<std::string>(it->second); out.close();
    result->Success(flutter::EncodableValue(static_cast<bool>(out))); return;
  }
  if (method == "getConfig") {
    std::ifstream in(ConfigPath(), std::ios::binary); std::stringstream s; s << in.rdbuf();
    result->Success(flutter::EncodableValue(in.good() || in.eof() ? s.str() : "{}")); return;
  }
  if (method == "getFilesDir") { result->Success(flutter::EncodableValue(std::string("%LOCALAPPDATA%\\LEYER VPN"))); return; }
  if (method == "startVPN" || method == "startVpnHeadless") {
    std::string error; bool ok = Start(&error);
    if (method == "startVpnHeadless") {
      flutter::EncodableMap value;
      value[flutter::EncodableValue("started")] = flutter::EncodableValue(ok);
      value[flutter::EncodableValue("needs_consent")] = flutter::EncodableValue(false);
      result->Success(flutter::EncodableValue(value)); return;
    }
    if (!ok) result->Error("VPN_START_FAILED", error);
    else result->Success(flutter::EncodableValue(true));
    return;
  }
  if (method == "stopVPN" || method == "forceStopVPN") { Stop(); result->Success(flutter::EncodableValue(true)); return; }
  if (method == "getVpnStatus") {
    flutter::EncodableMap value;
    value[flutter::EncodableValue("status")] = flutter::EncodableValue(IsRunning() ? "Started" : "Stopped");
    value[flutter::EncodableValue("revoked")] = flutter::EncodableValue(false);
    result->Success(flutter::EncodableValue(value)); return;
  }
  if (method == "isConfigFromOtherVersion" || method == "takeStartAfterRebuild") { result->Success(flutter::EncodableValue(false)); return; }
  result->NotImplemented();
}
