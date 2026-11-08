# dsOS

A small, fast, legally shippable operating system for the Anbernic RG DS+, using
mainline Linux and applying the ideas of BaseOS. Status: milestone 3 done. dsOS
0.0.1 boots on the owner's RG DS+ with both panels, the GPU, input, touch, speakers,
Wi-Fi, Bluetooth, adb and SSH working. Not yet tested: headphones, Bluetooth pairing
and the OTG port as a USB host.

## Documents

- `docs/00-stock-survey.md`: what is in the stock firmware image.
- `docs/01-mainline-research.md`: open replacements and what mainline already supports.
- `docs/02-debug-serial.md`: serial adapter choice and how to find the UART pads.
- `docs/03-open-questions.md`: decisions made and decisions still open.
- `docs/04-hardware-reference.md`: what a frontend sees on the RG DS+: displays, GPU, input, audio, Bluetooth, power, LEDs, USB.
- `docs/superpowers/specs/2026-11-01-dsos-mainline-design.md`: the design, approved 2026-11-05.
- `docs/superpowers/plans/2026-11-05-dsos-first-boot.md`: the plan for building and first boot.
- `docs/superpowers/plans/2026-11-05-dsos-hardware.md`: the plan for milestone 3, hardware.

## Building

`make docker` once, then `make image` for the normal image or `make image-dev` for
the dev image with test tools. Images land in `out/`. `make configs` applies both
configs, and `make test` runs the test scripts in the build container.

## Local folders

`stock/` holds the extracted stock image and `work/` holds boot images carved from
it. Both are gitignored and must never ship.
