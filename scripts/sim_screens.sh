#!/usr/bin/env bash
# Full-system screen capture with Icarus Verilog (>= 11): renders every app's OLED frame
# into docs/img/ and checks the btnC reboot. Runs in three parallel parts, ~30 min in all.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/sim

# Icarus rejects the course driver's use of 'state' before its declaration.
# Build a simulation-only copy with the declaration moved up; src/ is not touched.
python3 - <<'PY'
src = open("src/drivers/Oled_Display.v", newline="").read().replace("\r\n", "\n")
decl = "reg [StateWidth-1:0] state;\n"
anchor = "assign sending_pixels = state == SendPixel;"
assert src.count(decl) == 1 and src.count(anchor) == 1
open("build/sim/Oled_Display_sim.v", "w").write(src.replace(decl, "").replace(anchor, decl + anchor))
PY

iverilog -g2005 -o build/sim/screens.vvp -s tb_screens \
    sim/tb_screens.v src/*.v src/drivers/Audio_Capture.v build/sim/Oled_Display_sim.v
# three independent parts in parallel (boot/audio apps, games, the rest + reboot)
for p in 1 2 3; do
    (cd mem && vvp -n ../build/sim/screens.vvp +part=$p > ../build/sim/screens_part$p.log) &
done
wait
cat build/sim/screens_part*.log | tee build/sim/screens.log
python3 scripts/render_screens.py build/sim docs/img
if grep -q "FAILED\|^FAIL" build/sim/screens.log; then echo "screen sim: failures above"; exit 1; fi
