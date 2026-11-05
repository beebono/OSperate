# Debug serial

## What the port is

From the stock device tree: UART2, 1,500,000 baud, 8N1, on GPIO0_D0 and GPIO0_D1
(the `uart2m0-xfer` pins) in the PMUIO2 domain, supplied by `vcc3v3_pmu`, so 3.3V
logic. The mainline RG DS tree also uses `serial2:1500000n8`.

## Adapters

| | Best: Tigard Protocol Tool | Mid-tier: DSD TECH SH-U09C2 |
| --- | --- | --- |
| Chip | FT2232H | FT232RL |
| Logic | 1.8V to 5.5V | 1.8V, 3.3V or 5V by jumper |
| Extras | JTAG, SWD, SPI, I2C | Serial only |
| Price seen | $49 | $34.99 at one reseller, possibly stale |

Avoid older CP2102 boards and cheap PL2303 clones for this speed.

The owner will clip onto the board and needs to buy an adapter. Also get fine
micro-grabber clips, thin wire with Kapton tape in case the pads are flat, and a
multimeter.

## Finding the pads

No online post documents UART pads on the RG DS or RG DS+ as of 2026-11-01.

1. Open the device and photograph both sides of the board.
2. Look for pads labeled TX, RX or GND.
3. Use a multimeter to find a pad near 3.3V that flickers during boot.
4. Connect adapter RX to that pad and adapter GND to device ground, and look for
   readable boot text at 1,500,000 baud.
5. Add adapter TX to device RX once output is readable.

Do not connect the adapter power pin. Add the pad location here once found.
