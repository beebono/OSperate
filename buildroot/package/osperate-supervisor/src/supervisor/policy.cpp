// SPDX-License-Identifier: GPL-3.0-or-later
#include "policy.h"

#include <algorithm>
#include <cstring>

namespace osperate {

Next decide(const Ending& e) {
  if (e.signalled) return Next::Recover;
  switch (e.code) {
  case kExitPowerOff: return Next::PowerOff;
  case kExitReboot: return Next::Reboot;
  case kExitRelaunch: return Next::Relaunch;
  default: return Next::Recover;
  }
}

std::vector<std::string> parse_next(const std::string& text) {
  std::vector<std::string> out;
  size_t at = 0;
  while (at < text.size()) {
    size_t end = text.find('\n', at);
    if (end == std::string::npos) end = text.size();
    std::string line = text.substr(at, end - at);
    if (!line.empty() && line.back() == '\r') line.pop_back();
    if (!line.empty()) out.push_back(std::move(line));
    at = end + 1;
  }
  return out;
}

int Backoff::after_run(double started, double now, bool failed) {
  const double ran = now - started;
  if (ran >= kHealthy) { quick_failures_ = 0; wait_ = 0; }
  if (!failed) return 0;
  if (ran >= kQuick) { quick_failures_ = 0; wait_ = 0; return 0; }
  if (++quick_failures_ < kFailures) return 0;
  wait_ = wait_ == 0 ? kFirstWait : std::min(wait_ * 2, kMaxWait);
  return wait_;
}

std::string describe(const Ending& e) {
  if (!e.signalled) return "exit " + std::to_string(e.code);
  const char* name = strsignal(e.code);
  return "signal " + std::to_string(e.code) + (name ? std::string(" (") + name + ")" : std::string());
}

} // namespace osperate
