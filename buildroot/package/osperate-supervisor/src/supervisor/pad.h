// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <string>

namespace osperate {

// The RG DS+'s controls are several input devices: the buttons (gpio-keys-control), the stick
// (adc-joystick, axes only) and the home key (adc-keys-home, BTN_BACK). SDL sees only the buttons as a
// gamepad. pad_start grabs them and offers one gamepad in their place through uinput: the buttons as
// they are, the stick as its left stick, the home key as BTN_MODE (DSperate's FUNC button).
//
// On success it returns true, with `sdl_ignore` set to an SDL_GAMECONTROLLER_IGNORE_DEVICES value for
// the grabbed devices (they send nothing now), and forwards their events on a thread for as long as the
// process lives. Without the buttons device there is nothing to merge: false, and nothing is grabbed.
bool pad_start(std::string& sdl_ignore, std::string& report);

}  // namespace osperate
