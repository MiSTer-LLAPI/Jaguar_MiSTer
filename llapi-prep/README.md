# Jaguar LLAPI / SNAC preparation

This directory contains preparatory RTL and digital simulations for
`MiSTer-devel/Jaguar_MiSTer` at commit
`43a761d77751bd1f84ca5e13d67c47838877539b` (tree
`a1515a9f89c5876fdc9c0f201b03eaf8773499ec`). The modules have not been
connected to the core, its QIP files or its menu. No Jaguar LLAPI RBF,
Quartus result, timing acceptance or hardware validation is claimed.

## Prepared modules

`rtl/jaguar_input_frontend.sv` selects USB or an external, already-normalized
Jaguar input snapshot independently for each port. External input requires
both enable and validity; otherwise USB is used. Composition retains the
upstream order: source selection, player swap, PC keyboard, Numstick and
shared pause. Analogue inputs follow source selection and player swap;
spinners retain their USB path. The external vectors are not raw Bliss-Box
reports. A verified profile decoder, timeout handling and coherent clock
domain transfer must precede this module.

`rtl/jaguar_user_port_owner.sv` selects one USER port owner: JagLink, LLAPI,
SNAC or idle. Reset and mode changes release all pins; transitions between
active owners include a full idle clock cycle. Inactive readers receive idle
levels. JagLink TX/RX remain on USER pins 1/2. The requested mode must already
be coherent in the 50 MHz domain. Reader enables/resets are not integrated.
The platform's `sys_top.v` can override USER pins 2/4/5 for HDMI audio when
SW[1] is set; this module alone cannot prevent that override.

The original controller matrix defines the normalized button order:
Right/Left/Down/Up at bits 0–3, A/B/C at 4–6, Option/Pause at 7–8, and
1–9, 0, Star, Hash at 9–20. The upper bits remain intact.

## Reproduce the preparation checks

Use Python 3, Icarus Verilog and `vvp`. Keep a separate clean checkout of the
pinned upstream so the reference really is the unmodified core:

```sh
git clone https://github.com/MiSTer-devel/Jaguar_MiSTer ../jaguar-upstream
git -C ../jaguar-upstream checkout --detach 43a761d77751bd1f84ca5e13d67c47838877539b
python3 llapi-prep/run_checks.py --source ../jaguar-upstream \
  --output ../jaguar-checks
```

`--iverilog` and `--vvp` may specify tool paths when they are not on `PATH`.
The source checkout and output directory may be outside this repository.
The runner requires the exact upstream HEAD and unchanged tracked files.
It extracts the reference composition and the original P2 pause expression
from that source, then exercises the original `jag_controller_mux.v`.
No game ROM or BIOS is required.

The recorded preparatory run passed **2,466 input vectors**, **24,660 original
matrix checks**, and **578 USER port checks** including all 16 ownership
transitions and 256 rapid-change cycles. See `VALIDATION.json` for identities
and scope. These are digital simulation results, not FPGA timing margins or
physical controller tests. Existing timescale warnings in combinational
modules remain recorded in the original local evidence.

## Integration still required

- Confirm the real adapter firmware/profile, controller ID and raw payload
  mapping, including all twelve keypad/symbol keys. The primary button-layout
  table contains different firmware mappings and an unresolved duplicate
  Star assignment. No guessed mapping or automatic alias is implemented.
- Integrate the accepted LLAPI 1.2 driver, profile validity and disconnect
  fallback, with coherent snapshots between 50 MHz and the Jaguar clock.
- Define the supported SNAC adapter and pinout. The preparatory port selector
  is not a native Jaguar controller reader.
- Allocate Enhanced 2.1 menu fields without colliding with Jaguar settings;
  retain Numstick, keyboard, Team Tap, mouse, spinner, saves and both SDRAM
  projects. Keep A/B/C manual by default and keypad, Pause and Option outside
  autofire. Do not transplant an arcade Start shortcut onto Pause implicitly.
- Validate the integrated source and both FPGA projects. Publication requires
  complete, finite, nonnegative setup, hold, recovery, removal and minimum
  pulse-width margins, tied to the actual accepted source/run/attempt/seed,
  original STA/QSF/logs and packaged RBF. Hardware testing remains pending.

Upstream credits and GPL notices are preserved. The console core, CPU,
video/audio, clocks, constraints, QIP files and upstream top are unchanged by
this preparation directory.
