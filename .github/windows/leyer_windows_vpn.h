#pragma once
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <windows.h>
#include <memory>
#include <string>

class LeyerWindowsVpn {
 public:
  explicit LeyerWindowsVpn(flutter::BinaryMessenger* messenger);
  ~LeyerWindowsVpn();
 private:
  using MethodCall = flutter::MethodCall<flutter::EncodableValue>;
  void HandleMethod(const MethodCall& call, std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  std::wstring DataDir() const;
  std::wstring ConfigPath() const;
  std::wstring LogPath() const;
  bool IsRunning();
  bool HasTunAdapter() const;
  bool CheckConfig(std::string* error);
  bool Start(std::string* error);
  void Stop();
  std::string ReadLogTail() const;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  HANDLE process_ = nullptr;
  std::string status_ = "Stopped";
};
