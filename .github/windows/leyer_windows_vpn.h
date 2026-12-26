#pragma once
#include <winsock2.h>
#include <flutter/method_channel.h>
#include <flutter/event_channel.h>
#include <flutter/event_sink.h>
#include <flutter/event_stream_handler_functions.h>
#include <flutter/standard_method_codec.h>
#include <windows.h>
#include <memory>
#include <string>
#include <atomic>
#include <mutex>
#include <thread>

class LeyerWindowsVpn {
 public:
  explicit LeyerWindowsVpn(flutter::BinaryMessenger* messenger);
  ~LeyerWindowsVpn();
 private:
  using MethodCall = flutter::MethodCall<flutter::EncodableValue>;
  void HandleMethod(const MethodCall& call, std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  std::wstring DataDir() const;
  std::wstring ConfigPath() const;
  std::wstring RuntimeConfigPath() const;
  std::wstring LogPath() const;
  bool IsRunning();
  bool HasTunAdapter() const;
  bool CheckConfig(std::string* error);
  bool SaveConfigSecure(const std::string& plaintext);
  bool LoadConfigSecure(std::string* plaintext) const;
  bool WriteRuntimeConfig(const std::string& plaintext) const;
  bool Start(std::string* error);
  void Stop();
  void StartMonitor();
  std::string CurrentStatus() const;
  std::string ReadLogTail() const;
  void EmitStatus(const std::string& status, const std::string& reason = {});
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>> status_channel_;
  HANDLE process_ = nullptr;
  mutable std::mutex process_mutex_;
  mutable std::mutex status_mutex_;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>> status_sink_;
  std::string status_ = "Stopped";
  std::atomic<bool> monitor_stop_{false};
  std::thread monitor_thread_;
};
