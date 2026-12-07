// SPDX-License-Identifier: GPL-3.0-or-later
// OSperate - osperate-supervisor: runs DSperate, and again, under BusyBox
// init. What it does on each exit is docs/contract.md.
#include "pad.h"
#include "policy.h"

#include <cerrno>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <fstream>
#include <sstream>
#include <string>
#include <utility>
#include <vector>

#include <fcntl.h>
#include <poll.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

namespace {

using namespace osperate;

volatile std::sig_atomic_t g_quit_signal = 0;   // SIGTERM/SIGINT from init: pass on, then leave
void on_quit(int sig) { g_quit_signal = sig; }

struct Options {
  std::string run_dir = "/run/osperate";
  std::string log;                              // empty: DSperate's output goes where ours does
  std::string poweroff = "poweroff", reboot = "reboot";
  std::string suspend;                          // empty: sync, then sleep_state into /sys/power/state
  std::string wifi;                             // empty: no Wi-Fi requests answered
  std::string card;                             // empty: no second-card requests answered
  std::string sleep_state = "mem";              // mem (the device's mem_sleep, deep or s2idle) | freeze (s2idle)
  bool pad = false;                             // --pad: the RG DS+'s controls as one gamepad (pad.h)
  std::vector<std::string> command;             // the default command, after --
};

double now_s() {
  timespec ts{};
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return static_cast<double>(ts.tv_sec) + ts.tv_nsec / 1e9;
}

void say(const Options& o, const char* fmt, const std::string& a = std::string(), const std::string& b = std::string()) {
  char line[1024];
  std::snprintf(line, sizeof line, fmt, a.c_str(), b.c_str());
  std::fprintf(stderr, "osperate: %s\n", line);
  if (!o.log.empty())
    if (std::FILE* f = std::fopen(o.log.c_str(), "a")) { std::fprintf(f, "osperate: %s\n", line); std::fclose(f); }
}

// Sleeps `secs`, cut short by a quit signal.
void wait_s(int secs) {
  for (int i = 0; i < secs * 10 && !g_quit_signal; ++i) usleep(100000);
}

void rotate_log(const Options& o) {
  struct stat st{};
  if (o.log.empty() || stat(o.log.c_str(), &st) != 0 || st.st_size < (1 << 20)) return;
  std::rename(o.log.c_str(), (o.log + ".1").c_str());
}

std::string next_path(const Options& o) { return o.run_dir + "/next"; }

// The handed-over command line, or none; the file goes either way.
std::vector<std::string> take_next(const Options& o) {
  std::ifstream f(next_path(o));
  std::vector<std::string> args;
  if (f) { std::stringstream ss; ss << f.rdbuf(); args = parse_next(ss.str()); }
  std::remove(next_path(o).c_str());
  return args;
}

// `control` gets the supervisor's end of the run's control socket (-1 if none could be made).
pid_t start(const Options& o, const std::vector<std::string>& argv, int& control) {
  std::remove(next_path(o).c_str());   // a stale one must never apply to this run's exit
  rotate_log(o);
  int pair[2] = {-1, -1};
  if (socketpair(AF_UNIX, SOCK_SEQPACKET | SOCK_CLOEXEC, 0, pair) != 0) pair[0] = pair[1] = -1;
  const pid_t pid = fork();
  if (pid != 0) {
    if (pair[1] >= 0) close(pair[1]);
    control = pair[0];
    if (pid < 0 && control >= 0) { close(control); control = -1; }
    return pid;
  }
  if (pair[1] >= 0) {
    fcntl(pair[1], F_SETFD, 0);   // DSperate's end survives the exec
    setenv("OSPERATE_CONTROL", std::to_string(pair[1]).c_str(), 1);
  }
  // The child: default signals, the contract's variables, the log as its output.
  std::signal(SIGTERM, SIG_DFL);
  std::signal(SIGINT, SIG_DFL);
  setenv("OSPERATE", std::to_string(kContractVersion).c_str(), 1);
  setenv("OSPERATE_RUN", o.run_dir.c_str(), 1);
  if (!o.log.empty()) {
    const int fd = open(o.log.c_str(), O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0644);
    if (fd >= 0) { dup2(fd, STDOUT_FILENO); dup2(fd, STDERR_FILENO); }
  }
  std::vector<char*> args;
  for (const std::string& a : argv) args.push_back(const_cast<char*>(a.c_str()));
  args.push_back(nullptr);
  execv(args[0], args.data());
  std::fprintf(stderr, "osperate: cannot run %s: %s\n", args[0], std::strerror(errno));
  _exit(127);
}

int run_shell(const std::string& cmd);
constexpr size_t kControlMax = 16384;   // the longest reply (a scan's list) sent back as one packet

// The panels' backlights off around a suspend, then as they were. On the RG DS Plus their enable lines are
// GPIO4 pins, which deep sleep does not hold low: left on, the panels stay lit (white, with no picture)
// the whole time the handheld sleeps.
struct BacklightsOff {
  std::vector<std::pair<std::string, std::string>> was;   // bl_power path, its value
  BacklightsOff() {
    for (int i = 0; i < 8; ++i) {
      const std::string p = "/sys/class/backlight/backlight" + std::to_string(i) + "/bl_power";
      std::ifstream in(p);
      std::string v;
      if (!(in >> v)) continue;
      was.emplace_back(p, v);
      std::ofstream(p) << "4";   // FB_BLANK_POWERDOWN: PWM and enable line off
    }
  }
  ~BacklightsOff() { for (const auto& [p, v] : was) std::ofstream(p) << v; }
};

// The handheld to sleep and back: the reply to DSperate. A --suspend command's exit status 3 is a battery too
// low to go on (dsOS's sleep, on a wake at 5% or less): DSperate powers off.
constexpr int kSuspendBatteryLow = 3;
std::string suspend_now(const Options& o) {
  if (!o.suspend.empty()) {
    const BacklightsOff dark;
    const int status = run_shell(o.suspend);
    return status == 0 ? "resumed" : status == kSuspendBatteryLow ? "battery-low" : "failed";
  }
  sync();   // a battery that runs out asleep must not take the saves with it
  const int fd = open("/sys/power/state", O_WRONLY | O_CLOEXEC);
  if (fd < 0) return "failed";
  const ssize_t n = static_cast<ssize_t>(o.sleep_state.size());
  bool ok;
  {
    const BacklightsOff dark;
    ok = write(fd, o.sleep_state.data(), n) == n;   // returns once the handheld has woken
  }
  close(fd);
  return ok ? "resumed" : "failed";
}

// A helper command (--wifi, --card) with `verb` as its argument, `body` on its input: what it prints is the
// reply. The command owns the format (docs/05-supervisor-contract.md); one that prints nothing has failed.
std::string helper_request(const std::string& cmd, const std::string& verb, const std::string& body) {
  int in[2], out[2];
  if (pipe2(in, O_CLOEXEC) != 0) return "failed\tinternal";
  if (pipe2(out, O_CLOEXEC) != 0) { close(in[0]); close(in[1]); return "failed\tinternal"; }
  const pid_t pid = fork();
  if (pid == 0) {
    dup2(in[0], STDIN_FILENO);
    dup2(out[1], STDOUT_FILENO);
    execl("/bin/sh", "sh", "-c", (cmd + " " + verb).c_str(), static_cast<char*>(nullptr));
    _exit(127);
  }
  close(in[0]); close(out[1]);
  if (pid < 0) { close(in[1]); close(out[0]); return "failed\tinternal"; }
  // A passphrase is far under a pipe's buffer, so this cannot block on a command that has yet to read.
  const ssize_t w = write(in[1], body.data(), body.size());
  (void)w;
  close(in[1]);
  std::string reply;
  char buf[4096];
  for (;;) {
    const ssize_t n = read(out[0], buf, sizeof buf);
    if (n > 0) { if (reply.size() < kControlMax) reply.append(buf, static_cast<size_t>(n)); continue; }
    if (n < 0 && errno == EINTR) continue;
    break;
  }
  close(out[0]);
  int status = 0;
  while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
  if (reply.size() > kControlMax) reply.resize(kControlMax);
  while (!reply.empty() && reply.back() == '\n') reply.pop_back();
  return reply.empty() ? "failed\tinternal" : reply;
}

// One request on the control socket (docs/contract.md); false once DSperate's end has closed.
bool serve_control(const Options& o, int control) {
  char msg[1024];
  const ssize_t n = recv(control, msg, sizeof msg - 1, 0);
  if (n <= 0) return n < 0 && errno == EINTR;
  msg[n] = 0;
  const std::string all(msg, static_cast<size_t>(n));
  const size_t nl = all.find('\n');
  const std::string req = all.substr(0, nl);
  const std::string body = nl == std::string::npos ? std::string() : all.substr(nl + 1);
  std::string reply = "unknown";
  if (!o.wifi.empty() && (req == "wifi-scan" || req == "wifi-join" || req == "wifi-status")) {
    // The passphrase is in the body: neither it nor the reply goes to the log.
    if (req == "wifi-join") say(o, "joining a Wi-Fi network");
    reply = helper_request(o.wifi, req.substr(5), body);
    if (req == "wifi-join") say(o, "Wi-Fi: %s", reply.substr(0, reply.find('\t')));
  }
  if (!o.card.empty() && (req == "card-status" || req == "card-eject")) {
    reply = helper_request(o.card, req.substr(5), body);
    if (req == "card-eject") say(o, "second card: %s", reply.substr(0, reply.find('\t')));
  }
  if (req == "suspend") {
    say(o, "suspending");
    reply = suspend_now(o);
    say(o, "%s", reply == "resumed" ? "resumed" : reply == "failed" ? "suspend failed" : "resumed, the battery low");
  }
  send(control, reply.data(), reply.size(), MSG_NOSIGNAL);
  return true;
}

// Waits for `pid`, answering its control requests. A quit signal is passed on; after 10 s it is killed.
Ending wait_for(const Options& o, pid_t pid, int control) {
  int status = 0;
  double asked_at = -1;
  for (;;) {
    const pid_t r = waitpid(pid, &status, WNOHANG);
    if (r == pid) break;
    if (r < 0 && errno != EINTR) return Ending{true, SIGKILL};
    if (g_quit_signal) {
      if (asked_at < 0) { kill(pid, g_quit_signal); asked_at = now_s(); }
      else if (now_s() - asked_at > 10.0) kill(pid, SIGKILL);
    }
    pollfd p{control, POLLIN, 0};
    if (control >= 0 && poll(&p, 1, 100) > 0) {
      if ((p.revents & POLLIN) && serve_control(o, control)) continue;
      close(control);   // DSperate's end is gone: only its exit is left to wait for
      control = -1;
    } else if (control < 0) {
      usleep(50000);
    }
  }
  if (control >= 0) close(control);
  if (WIFSIGNALED(status)) return Ending{true, WTERMSIG(status)};
  return Ending{false, WIFEXITED(status) ? WEXITSTATUS(status) : 1};
}

int run_shell(const std::string& cmd) {
  const pid_t pid = fork();
  if (pid == 0) { execl("/bin/sh", "sh", "-c", cmd.c_str(), static_cast<char*>(nullptr)); _exit(127); }
  int status = 0;
  while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
  return WIFEXITED(status) ? WEXITSTATUS(status) : 1;
}

const char* kUsage =
    "usage: osperate-supervisor [options] -- /path/to/dsperate ARGS...\n"
    "  --run-dir DIR    where DSperate hands over the next command (default /run/osperate)\n"
    "  --log FILE       DSperate's output, appended (rotated past 1 MiB; default: ours)\n"
    "  --poweroff CMD   run to power off (default poweroff)\n"
    "  --reboot CMD     run to reboot (default reboot)\n"
    "  --pad            the RG DS+'s buttons, stick and home key as one gamepad (uinput)\n"
    "  --suspend CMD    run to sleep, returning on wake; exit 3: the battery is low (default: sync, then the sleep state into /sys/power/state)\n"
    "  --wifi CMD       run as CMD scan|join|status for the wifi-* requests, the request's body on its input, its output the reply\n"
    "  --card CMD       run as CMD status|eject for the card-* requests (the second card slot), its output the reply\n"
    "  --sleep-state S  what goes into /sys/power/state: mem (default; deep or s2idle as mem_sleep says) or\n"
    "                   freeze (s2idle: shallower, but any wake source wakes it, such as a lid switch on a GPIO\n"
    "                   that deep sleep powers down)\n";

} // namespace

int main(int argc, char** argv) {
  Options o;
  int i = 1;
  for (; i < argc; ++i) {
    const std::string a = argv[i];
    auto value = [&]() -> std::string { if (i + 1 >= argc) { std::fputs(kUsage, stderr); std::exit(2); } return argv[++i]; };
    if (a == "--") { ++i; break; }
    else if (a == "--run-dir") o.run_dir = value();
    else if (a == "--log") o.log = value();
    else if (a == "--poweroff") o.poweroff = value();
    else if (a == "--reboot") o.reboot = value();
    else if (a == "--suspend") o.suspend = value();
    else if (a == "--sleep-state") o.sleep_state = value();
    else if (a == "--wifi") o.wifi = value();
    else if (a == "--card") o.card = value();
    else if (a == "--pad") o.pad = true;
    else if (a == "--help") { std::fputs(kUsage, stdout); return 0; }
    else { std::fprintf(stderr, "osperate: unknown option %s\n%s", a.c_str(), kUsage); return 2; }
  }
  for (; i < argc; ++i) o.command.emplace_back(argv[i]);
  if (o.command.empty()) { std::fputs(kUsage, stderr); return 2; }

  struct sigaction sa{};
  sa.sa_handler = on_quit;   // no SA_RESTART: waitpid must come back to pass the signal on
  sigaction(SIGTERM, &sa, nullptr);
  sigaction(SIGINT, &sa, nullptr);
  mkdir(o.run_dir.c_str(), 0755);
  if (o.pad) {
    std::string ignore, report;
    if (osperate::pad_start(ignore, report)) setenv("SDL_GAMECONTROLLER_IGNORE_DEVICES", ignore.c_str(), 1);
    say(o, "%s", report);
  }

  Backoff backoff;
  std::vector<std::string> argv_next = o.command;
  while (!g_quit_signal) {
    const double started = now_s();
    int control = -1;
    const pid_t pid = start(o, argv_next, control);
    if (pid < 0) { say(o, "cannot fork: %s", std::strerror(errno)); wait_s(5); continue; }
    const Ending e = wait_for(o, pid, control);
    if (g_quit_signal) { say(o, "stopping: dsperate %s", describe(e)); break; }
    const Next next = decide(e);
    argv_next = o.command;
    switch (next) {
    case Next::PowerOff:
    case Next::Reboot: {
      const std::string& cmd = next == Next::PowerOff ? o.poweroff : o.reboot;
      say(o, "%s", next == Next::PowerOff ? "powering off" : "rebooting");
      if (run_shell(cmd) == 0) {
        // init takes it from here and will signal us; starting DSperate again would race the shutdown.
        while (!g_quit_signal) pause();
        return 0;
      }
      say(o, "%s failed; back to the menu", cmd);
      break;
    }
    case Next::Relaunch: {
      std::vector<std::string> args = take_next(o);
      if (!args.empty()) { argv_next.resize(1); argv_next.insert(argv_next.end(), args.begin(), args.end()); }
      break;
    }
    case Next::Recover:
      say(o, "dsperate stopped (%s); back to the menu", describe(e));
      break;
    }
    if (const int w = backoff.after_run(started, now_s(), next == Next::Recover)) {
      say(o, "failing repeatedly; waiting %s s", std::to_string(w));
      wait_s(w);
    }
  }
  return 0;
}
