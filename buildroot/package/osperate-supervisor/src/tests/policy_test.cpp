// SPDX-License-Identifier: GPL-3.0-or-later
// The supervisor's decisions: exit codes, the handover file, the backoff.
#include "policy.h"

#include <csignal>
#include <cstdio>

static int failures = 0;
#define CHECK(c) do { if (!(c)) { std::fprintf(stderr, "%s:%d: CHECK(%s)\n", __FILE__, __LINE__, #c); ++failures; } } while (0)

int main() {
  using namespace osperate;
  CHECK(decide({false, 70}) == Next::PowerOff);
  CHECK(decide({false, 71}) == Next::Reboot);
  CHECK(decide({false, 72}) == Next::Relaunch);
  CHECK(decide({false, 0}) == Next::Recover);    // a plain exit is DSperate stopping on its own
  CHECK(decide({false, 2}) == Next::Recover);
  CHECK(decide({true, SIGSEGV}) == Next::Recover);
  CHECK(decide({true, 70}) == Next::Recover);    // a signal numbered like a code is still a signal

  CHECK(parse_next("").empty());
  const auto a = parse_next("--fullscreen\n--config\n/data/a b.ini\n\n/roms/Game (USA).nds");
  CHECK(a.size() == 4 && a[2] == "/data/a b.ini" && a[3] == "/roms/Game (USA).nds");
  CHECK(parse_next("x\r\ny\n").size() == 2 && parse_next("x\r\ny\n")[0] == "x");

  Backoff b;
  CHECK(b.after_run(0, 1, true) == 0);
  CHECK(b.after_run(1, 2, true) == 0);
  CHECK(b.after_run(2, 3, true) == 2);       // third quick failure in a row
  CHECK(b.after_run(5, 6, true) == 4);
  CHECK(b.after_run(10, 11, true) == 8);
  CHECK(b.after_run(20, 21, true) == 16);
  CHECK(b.after_run(40, 41, true) == 30);
  CHECK(b.after_run(80, 81, true) == 30);    // capped, and the waits between do not break the run of failures
  CHECK(b.after_run(120, 121, false) == 0);  // a requested exit never waits ...
  CHECK(b.after_run(130, 131, true) == 30);  // ... nor clears the loop
  CHECK(b.after_run(200, 300, false) == 0);  // a healthy run clears it
  CHECK(b.after_run(300, 301, true) == 0);
  CHECK(b.after_run(301, 302, true) == 0);
  CHECK(b.after_run(302, 400, true) == 0);   // a failure after a long run starts over
  CHECK(b.after_run(400, 401, true) == 0);

  CHECK(describe({false, 3}) == "exit 3");
  CHECK(describe({true, SIGSEGV}).rfind("signal 11", 0) == 0);
  if (failures) { std::fprintf(stderr, "%d failure(s)\n", failures); return 1; }
  std::puts("policy: ok");
  return 0;
}
