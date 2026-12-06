// SPDX-License-Identifier: GPL-3.0-or-later
// OSperate - the supervisor's decisions, apart from the processes they act on,
// so the tests can drive them. The contract is docs/contract.md.
#pragma once

#include <cstdint>
#include <string>
#include <vector>

namespace osperate {

constexpr int kContractVersion = 1;
constexpr int kExitPowerOff = 70;
constexpr int kExitReboot = 71;
constexpr int kExitRelaunch = 72;

// How DSperate ended: an exit code, or the signal that ended it.
struct Ending {
  bool signalled = false;
  int code = 0;   // exit status, or the signal number when `signalled`
};

enum class Next { PowerOff, Reboot, Relaunch, Recover };

// What the supervisor does after `e`. Recover: DSperate stopped on its own
// (a crash, an error, a plain exit), so the default command runs again.
Next decide(const Ending& e);

// `next`'s contents as arguments: one a line, blank lines dropped, a final
// line without its newline kept. Empty when the file had none.
std::vector<std::string> parse_next(const std::string& text);

// A crash loop slows down: three failed runs in a row that each lasted less
// than kQuick start a backoff from 2 s, doubling to 30 s. The waits do not
// count as run time, so a loop stays slowed. A run that lasted a minute, or
// a failure after a long run, clears it; a requested exit leaves it alone.
// Times are seconds on a monotonic clock.
class Backoff {
public:
  // A run that started at `started` ended at `now`; `failed` if it was a Recover.
  // Returns how long to wait before the next start, in seconds.
  int after_run(double started, double now, bool failed);

  static constexpr double kQuick = 30.0;
  static constexpr double kHealthy = 60.0;
  static constexpr int kFailures = 3;
  static constexpr int kFirstWait = 2, kMaxWait = 30;

private:
  int quick_failures_ = 0;   // in a row
  int wait_ = 0;
};

std::string describe(const Ending& e);   // "exit 1", "signal 11 (Segmentation fault)"

} // namespace osperate
