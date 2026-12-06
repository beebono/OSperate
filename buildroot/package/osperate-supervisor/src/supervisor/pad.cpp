// SPDX-License-Identifier: GPL-3.0-or-later
// One gamepad from the RG DS+'s control devices (pad.h).
#include "pad.h"

#include <cerrno>
#include <cstdio>
#include <cstring>
#include <ctime>
#include <fstream>
#include <thread>
#include <vector>
#include <dirent.h>
#include <fcntl.h>
#include <linux/input.h>
#include <linux/uinput.h>
#include <poll.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <unistd.h>

namespace osperate {
namespace {

constexpr int kBits = 8 * sizeof(unsigned long);
bool bit(const unsigned long* b, int n) { return (b[n / kBits] >> (n % kBits)) & 1; }

// /dev/input/eventN of the input device with this name, or "".
std::string find_event(const std::string& name) {
  DIR* d = opendir("/sys/class/input");
  if (!d) return {};
  std::string found;
  while (dirent* e = readdir(d)) {
    if (std::strncmp(e->d_name, "event", 5) != 0) continue;
    std::ifstream in(std::string("/sys/class/input/") + e->d_name + "/device/name");
    std::string n;
    if (std::getline(in, n) && n == name) { found = std::string("/dev/input/") + e->d_name; break; }
  }
  closedir(d);
  return found;
}

enum class Role { Buttons, Stick, Home };
struct Source {
  Role role;
  int fd = -1;
  unsigned short vendor = 0, product = 0;
};

struct AxisFlip { int min, max; };   // the stick's Y, turned over: up is the low end, as evdev has it

void emit(int ui, unsigned short type, unsigned short code, int value) {
  input_event ev{};
  ev.type = type;
  ev.code = code;
  ev.value = value;
  if (write(ui, &ev, sizeof ev) < 0) {}   // a full queue drops the event, as the kernel's own devices do
}

void pump(std::vector<Source> src, int ui, AxisFlip y) {
  std::vector<pollfd> p;
  for (const Source& s : src) p.push_back({s.fd, POLLIN, 0});
  input_event ev[64];
  for (;;) {
    if (poll(p.data(), p.size(), -1) < 0) { if (errno == EINTR) continue; return; }
    for (size_t i = 0; i < p.size(); ++i) {
      if (p[i].revents & (POLLERR | POLLHUP | POLLNVAL)) { p[i].fd = -1; continue; }   // gone: the rest go on
      if (!(p[i].revents & POLLIN)) continue;
      const ssize_t n = read(p[i].fd, ev, sizeof ev);
      if (n <= 0) continue;
      for (size_t k = 0; k < static_cast<size_t>(n) / sizeof ev[0]; ++k) {
        const input_event& e = ev[k];
        if (e.type == EV_KEY) {
          emit(ui, EV_KEY, src[i].role == Role::Home && e.code == BTN_BACK ? BTN_MODE : e.code, e.value);
        } else if (e.type == EV_ABS && src[i].role == Role::Stick) {
          emit(ui, EV_ABS, e.code, e.code == ABS_Y ? y.min + y.max - e.value : e.value);
        } else if (e.type == EV_SYN && e.code == SYN_REPORT) {
          emit(ui, EV_SYN, SYN_REPORT, 0);
        }
      }
    }
  }
}

// Until udev has described the new device (/run/udev/data/c13:MINOR), which SDL needs to see it.
void wait_for_udev(int ui) {
  char sys[64] = {};
  if (ioctl(ui, UI_GET_SYSNAME(sizeof sys), sys) < 0) return;
  const std::string dir = std::string("/sys/devices/virtual/input/") + sys;
  for (int t = 0; t < 40; ++t) {   // 2 s at most
    if (DIR* d = opendir(dir.c_str())) {
      std::string ev;
      while (dirent* e = readdir(d)) if (std::strncmp(e->d_name, "event", 5) == 0) ev = e->d_name;
      closedir(d);
      struct stat st{};
      if (!ev.empty() && stat(("/dev/input/" + ev).c_str(), &st) == 0) {
        char data[64];
        std::snprintf(data, sizeof data, "/run/udev/data/c%u:%u", major(st.st_rdev), minor(st.st_rdev));
        if (access(data, F_OK) == 0) return;
      }
    }
    timespec ts{0, 50 * 1000 * 1000};
    nanosleep(&ts, nullptr);
  }
}

}  // namespace

bool pad_start(std::string& sdl_ignore, std::string& report) {
  static const struct { const char* name; Role role; } kSources[] = {
      {"gpio-keys-control", Role::Buttons}, {"adc-joystick", Role::Stick}, {"adc-keys-home", Role::Home}};
  std::vector<Source> src;
  for (const auto& k : kSources) {
    const std::string path = find_event(k.name);
    const int fd = path.empty() ? -1 : open(path.c_str(), O_RDONLY | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) {
      if (k.role == Role::Buttons) { for (Source& s : src) close(s.fd); report = "no gpio-keys-control"; return false; }
      continue;
    }
    input_id id{};
    ioctl(fd, EVIOCGID, &id);
    src.push_back({k.role, fd, id.vendor, id.product});
  }

  const int ui = open("/dev/uinput", O_WRONLY | O_NONBLOCK | O_CLOEXEC);
  if (ui < 0) { for (Source& s : src) close(s.fd); report = std::string("/dev/uinput: ") + std::strerror(errno); return false; }
  ioctl(ui, UI_SET_EVBIT, EV_KEY);
  ioctl(ui, UI_SET_EVBIT, EV_SYN);
  AxisFlip y{0, 0};
  bool stick = false;
  for (const Source& s : src) {
    if (s.role == Role::Buttons) {
      unsigned long keys[(KEY_MAX + kBits) / kBits] = {};
      ioctl(s.fd, EVIOCGBIT(EV_KEY, sizeof keys), keys);
      for (int k = 0; k < KEY_MAX; ++k) if (bit(keys, k)) ioctl(ui, UI_SET_KEYBIT, k);
    } else if (s.role == Role::Home) {
      ioctl(ui, UI_SET_KEYBIT, BTN_MODE);
    } else {
      for (int code : {ABS_X, ABS_Y}) {
        uinput_abs_setup a{};
        a.code = static_cast<unsigned short>(code);
        if (ioctl(s.fd, EVIOCGABS(code), &a.absinfo) < 0) continue;
        if (code == ABS_Y) {
          y = {a.absinfo.minimum, a.absinfo.maximum};
          a.absinfo.value = y.min + y.max - a.absinfo.value;
        }
        if (!stick) ioctl(ui, UI_SET_EVBIT, EV_ABS);
        stick = true;
        ioctl(ui, UI_SET_ABSBIT, code);
        ioctl(ui, UI_ABS_SETUP, &a);
      }
    }
  }
  uinput_setup u{};
  u.id.bustype = BUS_VIRTUAL;
  u.id.version = 1;
  std::snprintf(u.name, sizeof u.name, "OSperate pad");
  if (ioctl(ui, UI_DEV_SETUP, &u) < 0 || ioctl(ui, UI_DEV_CREATE) < 0) {
    report = std::string("uinput: ") + std::strerror(errno);
    close(ui);
    for (Source& s : src) close(s.fd);
    return false;
  }
  // The originals to us alone: what they send now comes from the pad.
  for (const Source& s : src) ioctl(s.fd, EVIOCGRAB, 1);
  wait_for_udev(ui);

  char ids[64];
  std::snprintf(ids, sizeof ids, "0x%04x/0x%04x", src[0].vendor, src[0].product);
  sdl_ignore = ids;
  report = std::string("pad: buttons") + (stick ? ", stick" : "") +
           (src.back().role == Role::Home ? ", home" : "") + " as one gamepad";
  std::thread(pump, src, ui, y).detach();
  return true;
}

}  // namespace osperate
