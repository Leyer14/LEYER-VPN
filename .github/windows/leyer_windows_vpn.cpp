#include "leyer_windows_vpn.h"
#include <iphlpapi.h>
#include <shlobj.h>
#include <shellapi.h>
#include <wincrypt.h>
#include <filesystem>
#include <fstream>
#include <sstream>
#include <vector>
#include <algorithm>
#include <cctype>
#include <cwctype>

#pragma comment(lib, "iphlpapi.lib")
#pragma comment(lib, "crypt32.lib")

namespace {
std::wstring Quote(const std::wstring& value) {
  std::wstring out = L"\"";
  for (wchar_t ch : value) {
    if (ch == L'"') out += L'\\';
    out += ch;
  }
  out += L'"';
  return out;
}
std::wstring ExePath() {
  wchar_t module[MAX_PATH] = {};
  const DWORD n = GetModuleFileNameW(nullptr, module, MAX_PATH);
  if (n == 0 || n >= MAX_PATH) return L"";
  return std::filesystem::path(module).parent_path().wstring() + L"\\sing-box.exe";
}
std::wstring Lower(std::wstring value) {
  std::transform(value.begin(), value.end(), value.begin(), [](wchar_t c) { return static_cast<wchar_t>(std::towlower(c)); });
  return value;
}
BOOL WINAPI IgnoreConsoleSignal(DWORD signal) {
  return signal == CTRL_BREAK_EVENT || signal == CTRL_C_EVENT;
}
}

LeyerWindowsVpn::LeyerWindowsVpn(flutter::BinaryMessenger* messenger) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "com.leadaxe.lxbox/methods", &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const MethodCall& call, auto result) {
    HandleMethod(call, std::move(result));
  });
  status_channel_ = std::make_unique<flutter::EventChannel<flutter::EncodableValue>>(
      messenger, "com.leadaxe.lxbox/status_events", &flutter::StandardMethodCodec::GetInstance());
  status_channel_->SetStreamHandler(
      std::make_unique<flutter::StreamHandlerFunctions<flutter::EncodableValue>>(
          [this](const flutter::EncodableValue*,
                 std::unique_ptr<flutter::EventSink<flutter::EncodableValue>>&& events)
              -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
            {
              std::lock_guard<std::mutex> lock(status_mutex_);
              status_sink_ = std::move(events);
            }
            const bool active = IsRunning() && HasTunAdapter();
            EmitStatus(active ? "Started" : "Stopped");
            return nullptr;
          },
          [this](const flutter::EncodableValue*)
              -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
            {
              std::lock_guard<std::mutex> lock(status_mutex_);
              status_sink_.reset();
            }
            return nullptr;
          }));
}
LeyerWindowsVpn::~LeyerWindowsVpn() {
  Stop();
  if (status_channel_) status_channel_->SetStreamHandler(nullptr);
  {
    std::lock_guard<std::mutex> lock(status_mutex_);
    status_sink_.reset();
  }
}

std::wstring LeyerWindowsVpn::DataDir() const {
  PWSTR path = nullptr;
  if (FAILED(SHGetKnownFolderPath(FOLDERID_LocalAppData, KF_FLAG_CREATE, nullptr, &path))) return L".";
  std::wstring dir(path);
  CoTaskMemFree(path);
  dir += L"\\LEYER VPN";
  std::error_code ec;
  std::filesystem::create_directories(dir, ec);
  return dir;
}
std::wstring LeyerWindowsVpn::ConfigPath() const { return DataDir() + L"\\config.dat"; }
std::wstring LeyerWindowsVpn::RuntimeConfigPath() const { return DataDir() + L"\\runtime-config.json"; }
std::wstring LeyerWindowsVpn::LogPath() const { const auto dir = DataDir() + L"\\logs"; std::error_code ec; std::filesystem::create_directories(dir, ec); return dir + L"\\sing-box.log"; }

bool LeyerWindowsVpn::IsRunning() {
  std::lock_guard<std::mutex> lock(process_mutex_);
  if (!process_) return false;
  DWORD code = 0;
  if (!GetExitCodeProcess(process_, &code) || code != STILL_ACTIVE) {
    CloseHandle(process_);
    process_ = nullptr;
    return false;
  }
  return true;
}

bool LeyerWindowsVpn::HasTunAdapter() const {
  // GetAdaptersAddresses is provided by iphlpapi.h and avoids the
  // netioapi.h / NTSTATUS SDK header conflict on some Windows runners.
  ULONG size = 16 * 1024;
  std::vector<BYTE> storage(size);
  ULONG result = ERROR_BUFFER_OVERFLOW;
  PIP_ADAPTER_ADDRESSES adapters = nullptr;
  for (int attempt = 0; attempt < 3 && result == ERROR_BUFFER_OVERFLOW; ++attempt) {
    adapters = reinterpret_cast<PIP_ADAPTER_ADDRESSES>(storage.data());
    result = GetAdaptersAddresses(AF_UNSPEC, GAA_FLAG_INCLUDE_PREFIX,
        nullptr, adapters, &size);
    if (result == ERROR_BUFFER_OVERFLOW) storage.resize(size);
  }
  if (result != NO_ERROR) return false;
  for (auto* adapter = adapters; adapter != nullptr; adapter = adapter->Next) {
    if (adapter->FriendlyName && Lower(adapter->FriendlyName) == L"leyer vpn" &&
        adapter->OperStatus == IfOperStatusUp) {
      return true;
    }
  }
  return false;
}

std::string LeyerWindowsVpn::CurrentStatus() const {
  std::lock_guard<std::mutex> lock(status_mutex_);
  return status_;
}

void LeyerWindowsVpn::EmitStatus(const std::string& status, const std::string& reason) {
  std::lock_guard<std::mutex> lock(status_mutex_);
  status_ = status;
  if (!status_sink_) return;
  flutter::EncodableMap payload;
  payload[flutter::EncodableValue("status")] = flutter::EncodableValue(status);
  if (!reason.empty()) {
    const std::string bounded = reason.size() > 3500 ? reason.substr(reason.size() - 3500) : reason;
    payload[flutter::EncodableValue("error")] = flutter::EncodableValue(bounded);
    payload[flutter::EncodableValue("core_error")] = flutter::EncodableValue(bounded);
  }
  status_sink_->Success(flutter::EncodableValue(payload));
}

std::string LeyerWindowsVpn::ReadLogTail() const {
  std::ifstream in(LogPath(), std::ios::binary);
  if (!in) return {};
  in.seekg(0, std::ios::end);
  const std::streamoff length = static_cast<std::streamoff>(in.tellg());
  const std::streamoff start = length > 6000
      ? length - static_cast<std::streamoff>(6000)
      : static_cast<std::streamoff>(0);
  in.seekg(start, std::ios::beg);
  std::ostringstream out;
  out << in.rdbuf();
  return out.str();
}

bool LeyerWindowsVpn::SaveConfigSecure(const std::string& plaintext) {
  if (plaintext.size() > MAXDWORD) return false;
  DATA_BLOB input{};
  input.cbData = static_cast<DWORD>(plaintext.size());
  input.pbData = reinterpret_cast<BYTE*>(const_cast<char*>(plaintext.data()));
  BYTE entropyBytes[] = {'L','E','Y','E','R','-','V','P','N','-','C','F','G','1'};
  DATA_BLOB entropy{static_cast<DWORD>(sizeof(entropyBytes)), entropyBytes};
  DATA_BLOB encrypted{};
  if (!CryptProtectData(&input, L"LEYER VPN configuration", &entropy, nullptr,
          nullptr, CRYPTPROTECT_UI_FORBIDDEN, &encrypted)) {
    return false;
  }
  const std::string magic = "LEYERCFG1";
  const auto path = ConfigPath();
  const auto temp = path + L".tmp";
  std::ofstream out(temp, std::ios::binary | std::ios::trunc);
  out.write(magic.data(), static_cast<std::streamsize>(magic.size()));
  out.write(reinterpret_cast<const char*>(encrypted.pbData),
      static_cast<std::streamsize>(encrypted.cbData));
  out.close();
  SecureZeroMemory(encrypted.pbData, encrypted.cbData);
  LocalFree(encrypted.pbData);
  const bool saved = static_cast<bool>(out) &&
      MoveFileExW(temp.c_str(), path.c_str(),
          MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH);
  if (!saved) DeleteFileW(temp.c_str());
  return saved;
}

bool LeyerWindowsVpn::LoadConfigSecure(std::string* plaintext) const {
  std::ifstream in(ConfigPath(), std::ios::binary);
  if (!in) {
    // Migrate an older plaintext config.json once, then keep only the DPAPI file.
    std::ifstream legacy(DataDir() + L"\\config.json", std::ios::binary);
    if (!legacy) return false;
    std::stringstream buffer;
    buffer << legacy.rdbuf();
    *plaintext = buffer.str();
    const bool migrated = const_cast<LeyerWindowsVpn*>(this)->SaveConfigSecure(*plaintext);
    if (migrated) DeleteFileW((DataDir() + L"\\config.json").c_str());
    return migrated;
  }
  std::string stored((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
  const std::string magic = "LEYERCFG1";
  if (stored.compare(0, magic.size(), magic) != 0) {
    // Migration path for an unencrypted file created by an earlier preview.
    *plaintext = stored;
    return const_cast<LeyerWindowsVpn*>(this)->SaveConfigSecure(*plaintext);
  }
  const auto encryptedSize = stored.size() - magic.size();
  if (encryptedSize == 0 || encryptedSize > MAXDWORD) return false;
  DATA_BLOB encrypted{};
  encrypted.cbData = static_cast<DWORD>(encryptedSize);
  encrypted.pbData = reinterpret_cast<BYTE*>(stored.data() + magic.size());
  BYTE entropyBytes[] = {'L','E','Y','E','R','-','V','P','N','-','C','F','G','1'};
  DATA_BLOB entropy{static_cast<DWORD>(sizeof(entropyBytes)), entropyBytes};
  DATA_BLOB decrypted{};
  if (!CryptUnprotectData(&encrypted, nullptr, &entropy, nullptr, nullptr,
          CRYPTPROTECT_UI_FORBIDDEN, &decrypted)) {
    return false;
  }
  plaintext->assign(reinterpret_cast<const char*>(decrypted.pbData), decrypted.cbData);
  SecureZeroMemory(decrypted.pbData, decrypted.cbData);
  LocalFree(decrypted.pbData);
  return true;
}

bool LeyerWindowsVpn::WriteRuntimeConfig(const std::string& plaintext) const {
  const auto path = RuntimeConfigPath();
  const auto temp = path + L".tmp";
  std::ofstream out(temp, std::ios::binary | std::ios::trunc);
  out.write(plaintext.data(), static_cast<std::streamsize>(plaintext.size()));
  out.close();
  const bool saved = static_cast<bool>(out) &&
      MoveFileExW(temp.c_str(), path.c_str(),
          MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH);
  if (!saved) DeleteFileW(temp.c_str());
  return saved;
}

bool LeyerWindowsVpn::CheckConfig(std::string* error) {
  const auto exe = ExePath();
  if (exe.empty() || !std::filesystem::exists(exe)) {
    *error = "Не найден sing-box.exe рядом с приложением.";
    return false;
  }
  std::ifstream config(RuntimeConfigPath(), std::ios::binary);
  if (!config) {
    *error = "Сначала импортируйте конфигурацию VPN.";
    return false;
  }
  std::string json((std::istreambuf_iterator<char>(config)), std::istreambuf_iterator<char>());
  std::string compact;
  compact.reserve(json.size());
  for (unsigned char ch : json) if (!std::isspace(ch)) compact.push_back(static_cast<char>(ch));
  if (compact.find("\"type\":\"tun\"") == std::string::npos) {
    *error = "Для полноценного VPN в конфигурации Windows требуется TUN-интерфейс. Режим только прокси не подходит.";
    return false;
  }

  SECURITY_ATTRIBUTES sa{};
  sa.nLength = sizeof(sa);
  sa.bInheritHandle = TRUE;
  HANDLE readPipe = nullptr, writePipe = nullptr;
  if (!CreatePipe(&readPipe, &writePipe, &sa, 0)) {
    *error = "Не удалось подготовить проверку конфигурации.";
    return false;
  }
  SetHandleInformation(readPipe, HANDLE_FLAG_INHERIT, 0);
  STARTUPINFOW startup{};
  startup.cb = sizeof(startup);
  startup.dwFlags = STARTF_USESTDHANDLES | STARTF_USESHOWWINDOW;
  startup.wShowWindow = SW_HIDE;
  startup.hStdOutput = writePipe;
  startup.hStdError = writePipe;
  HANDLE nullInput = CreateFileW(L"NUL", GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE,
      &sa, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
  startup.hStdInput = nullInput;
  std::wstring command = Quote(exe) + L" check -c " + Quote(RuntimeConfigPath());
  std::vector<wchar_t> mutableCommand(command.begin(), command.end());
  mutableCommand.push_back(L'\0');
  PROCESS_INFORMATION info{};
  const auto workingDir = std::filesystem::path(exe).parent_path().wstring();
  const BOOL created = CreateProcessW(exe.c_str(), mutableCommand.data(), nullptr, nullptr,
      TRUE, CREATE_NO_WINDOW, nullptr, workingDir.c_str(), &startup, &info);
  CloseHandle(writePipe);
  if (nullInput != INVALID_HANDLE_VALUE) CloseHandle(nullInput);
  if (!created) {
    CloseHandle(readPipe);
    *error = "Не удалось проверить конфигурацию sing-box (Win32 " + std::to_string(GetLastError()) + ").";
    return false;
  }
  std::string output;
  char chunk[1024];
  DWORD read = 0;
  while (ReadFile(readPipe, chunk, sizeof(chunk), &read, nullptr) && read > 0) {
    if (output.size() < 12000) output.append(chunk, read);
  }
  CloseHandle(readPipe);
  const DWORD waitResult = WaitForSingleObject(info.hProcess, 15000);
  DWORD exitCode = 1;
  if (waitResult == WAIT_TIMEOUT) {
    TerminateProcess(info.hProcess, 1);
    WaitForSingleObject(info.hProcess, 5000);
    CloseHandle(info.hThread);
    CloseHandle(info.hProcess);
    *error = "Проверка конфигурации sing-box превысила лимит времени.";
    return false;
  }
  GetExitCodeProcess(info.hProcess, &exitCode);
  CloseHandle(info.hThread);
  CloseHandle(info.hProcess);
  if (exitCode != 0) {
    *error = "Конфигурация VPN не прошла проверку sing-box. " + output;
    return false;
  }
  return true;
}

bool LeyerWindowsVpn::Start(std::string* error) {
  EmitStatus("Starting");
  if (IsRunning() && HasTunAdapter()) {
    EmitStatus("Started");
    return true;
  }
  if (IsRunning()) Stop();
  std::string plaintext;
  if (!LoadConfigSecure(&plaintext) || !WriteRuntimeConfig(plaintext)) {
    *error = "Не удалось безопасно прочитать конфигурацию VPN. Проверьте права доступа пользователя.";
    DeleteFileW(RuntimeConfigPath().c_str());
    EmitStatus("Stopped", *error);
    return false;
  }
  std::string checkError;
  if (!CheckConfig(&checkError)) {
    *error = checkError;
    DeleteFileW(RuntimeConfigPath().c_str());
    EmitStatus("Stopped", checkError);
    return false;
  }
  const auto exe = ExePath();
  const auto workingDir = std::filesystem::path(exe).parent_path().wstring();
  const std::wstring parameters = L"run -c " + Quote(RuntimeConfigPath()) + L" -D " + Quote(DataDir());
  SHELLEXECUTEINFOW launch{};
  launch.cbSize = sizeof(launch);
  launch.fMask = SEE_MASK_NOCLOSEPROCESS;
  launch.lpVerb = L"runas";
  launch.lpFile = exe.c_str();
  launch.lpParameters = parameters.c_str();
  launch.lpDirectory = workingDir.c_str();
  launch.nShow = SW_HIDE;
  if (!ShellExecuteExW(&launch) || !launch.hProcess) {
    const DWORD code = GetLastError();
    *error = code == ERROR_CANCELLED
        ? "Запуск отменён в окне контроля учётных записей Windows."
        : "Не удалось запустить VPN с правами администратора (Win32 " + std::to_string(code) + ").";
    DeleteFileW(RuntimeConfigPath().c_str());
    EmitStatus("Stopped", *error);
    return false;
  }
  {
    std::lock_guard<std::mutex> lock(process_mutex_);
    process_ = launch.hProcess;
  }
  // Do not report Connected until the configured Wintun adapter exists.
  for (int i = 0; i < 150; ++i) {
    if (!IsRunning()) {
      *error = "sing-box завершился во время запуска. " + ReadLogTail();
      DeleteFileW(RuntimeConfigPath().c_str());
      EmitStatus("Stopped", *error);
      return false;
    }
    if (HasTunAdapter()) {
      DeleteFileW(RuntimeConfigPath().c_str());
      EmitStatus("Started");
      StartMonitor();
      return true;
    }
    Sleep(100);
  }
  *error = "sing-box запущен, но сетевой адаптер LEYER VPN не появился. " + ReadLogTail();
  Stop();
  EmitStatus("Stopped", *error);
  return false;
}

void LeyerWindowsVpn::StartMonitor() {
  monitor_stop_.store(true);
  if (monitor_thread_.joinable()) monitor_thread_.join();
  monitor_stop_.store(false);
  monitor_thread_ = std::thread([this]() {
    bool wasActive = true;
    while (!monitor_stop_.load()) {
      if (!IsRunning()) {
        DeleteFileW(RuntimeConfigPath().c_str());
        EmitStatus("Stopped", ReadLogTail());
        return;
      }
      const bool active = HasTunAdapter();
      if (active != wasActive) {
        EmitStatus(active ? "Started" : "Stopped",
            active ? std::string() : "Адаптер LEYER VPN неожиданно отключился.");
        wasActive = active;
      }
      for (int i = 0; i < 5 && !monitor_stop_.load(); ++i) Sleep(100);
    }
  });
}

void LeyerWindowsVpn::Stop() {
  monitor_stop_.store(true);
  if (monitor_thread_.joinable() && monitor_thread_.get_id() != std::this_thread::get_id()) {
    monitor_thread_.join();
  }
  EmitStatus("Stopping");
  if (IsRunning()) {
    HANDLE process = nullptr;
    {
      std::lock_guard<std::mutex> lock(process_mutex_);
      process = process_;
    }
    if (process) {
      // Request graceful shutdown from the child console before force cleanup.
      if (AttachConsole(GetProcessId(process))) {
        SetConsoleCtrlHandler(IgnoreConsoleSignal, TRUE);
        GenerateConsoleCtrlEvent(CTRL_BREAK_EVENT, 0);
        FreeConsole();
        SetConsoleCtrlHandler(IgnoreConsoleSignal, FALSE);
      }
      if (WaitForSingleObject(process, 5000) == WAIT_TIMEOUT) {
        TerminateProcess(process, 1);
        WaitForSingleObject(process, 5000);
      }
    }
  }
  {
    std::lock_guard<std::mutex> lock(process_mutex_);
    if (process_) {
      CloseHandle(process_);
      process_ = nullptr;
    }
  }
  DeleteFileW(RuntimeConfigPath().c_str());
  EmitStatus("Stopped");
}

void LeyerWindowsVpn::HandleMethod(const MethodCall& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto& method = call.method_name();
  if (method == "saveConfig") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (!args) { result->Success(flutter::EncodableValue(false)); return; }
    auto it = args->find(flutter::EncodableValue("config"));
    if (it == args->end() || !std::holds_alternative<std::string>(it->second)) {
      result->Success(flutter::EncodableValue(false)); return;
    }
    const bool saved = SaveConfigSecure(std::get<std::string>(it->second));
    result->Success(flutter::EncodableValue(saved));
    return;
  }
  if (method == "getConfig") {
    std::string plaintext;
    const bool loaded = LoadConfigSecure(&plaintext);
    result->Success(flutter::EncodableValue(loaded ? plaintext : "{}"));
    return;
  }
  if (method == "getFilesDir") {
    result->Success(flutter::EncodableValue(std::string("%LOCALAPPDATA%\\LEYER VPN")));
    return;
  }
  if (method == "startVPN" || method == "startVpnHeadless") {
    std::string error;
    const bool ok = Start(&error);
    if (method == "startVpnHeadless") {
      flutter::EncodableMap value;
      value[flutter::EncodableValue("started")] = flutter::EncodableValue(ok);
      value[flutter::EncodableValue("needs_consent")] = flutter::EncodableValue(false);
      if (!ok) value[flutter::EncodableValue("error")] = flutter::EncodableValue(error);
      result->Success(flutter::EncodableValue(value));
      return;
    }
    if (!ok) result->Error("VPN_START_FAILED", error);
    else result->Success(flutter::EncodableValue(true));
    return;
  }
  if (method == "stopVPN" || method == "forceStopVPN") {
    Stop();
    result->Success(flutter::EncodableValue(true));
    return;
  }
  if (method == "getVpnStatus") {
    const bool active = IsRunning() && HasTunAdapter();
    const std::string current = active ? "Started" : "Stopped";
    if (CurrentStatus() != current) EmitStatus(current, active ? std::string() : ReadLogTail());
    flutter::EncodableMap value;
    value[flutter::EncodableValue("status")] = flutter::EncodableValue(current);
    value[flutter::EncodableValue("revoked")] = flutter::EncodableValue(false);
    result->Success(flutter::EncodableValue(value));
    return;
  }
  if (method == "isConfigFromOtherVersion" || method == "takeStartAfterRebuild") {
    result->Success(flutter::EncodableValue(false));
    return;
  }
  result->NotImplemented();
}
