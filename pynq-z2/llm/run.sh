#!/usr/bin/env bash
# usage (from WSL): pynq-z2/llm/run.sh ref|app|run
#   ref  build and run on this PC, to get the reference text and token hash
#   app  Vitis: compile for the ARM (uses the ARM-only hardware from ps/run.sh hw)
#   run  load program, model and tokenizer over JTAG, print the serial output
# INT8=1 in front of ref or app builds the int8 version.
# ENGINE=1 in front of app and run uses the FPGA engine (after engine/run.sh hw).
# MODELS must hold stories15M.bin and tokenizer.bin.
set -euo pipefail
step=${1:?usage: run.sh ref|app|run}
if [ -n "${ENGINE:-}" ]; then INT8=1; fi
src=$(cd "$(dirname "$0")" && pwd)
models=${MODELS:-$src/../../../models}
tools_win=${AMD_WIN:-'C:\AMDDesignTools\2025.2'}
port=${PORT:-COM4}
if [ "$step" = ref ]; then
    tmp=$(mktemp -d)
    gcc -O3 -ffast-math -DHOST ${INT8:+-DINT8} "$src/main.c" -o "$tmp/llm" -lm
    (cd "$models" && "$tmp/llm")
    rm -rf "$tmp"
    exit
fi
base=$(wslpath "$(cd /mnt/c && cmd.exe /c 'echo %USERPROFILE%' | tr -d '\r')")/pynqz2-build
xsa=$base/ps/system.xsa
out=${OUT:-$base/llm}
if [ -n "${ENGINE:-}" ]; then
    xsa=$base/engine_board/system.xsa
    out=${OUT:-$base/llm_engine}
fi
mkdir -p "$out"
cp "$src/main.c" "$src/llama_core.h" "$src/quant.h" "$src/engine.h" "$src"/../ps/{app.py,run.tcl,serial.ps1} "$xsa" "$out/"
cd "$out"
if [ -n "${ENGINE:-}" ]; then unzip -p system.xsa '*.bit' > system.bit; fi    # run.tcl loads it
case $step in
    app)
        printf '%s\n' 'USER_COMPILE_OPTIMIZATION_LEVEL=-O3' \
            "USER_COMPILE_OTHER_FLAGS=-ffast-math -mfpu=neon${INT8:+ -DINT8}${ENGINE:+ -DENGINE}" 'USER_LINK_LIBRARIES=m' > flags.txt
        rm -rf ws
        cmd.exe /c "$tools_win\\Vitis\\bin\\vitis.bat -s app.py" ;;
    run)
        cp -u "$models"/{stories15M.bin,tokenizer.bin} .
        printf '%s\n' 'dow -data stories15M.bin 0x10000000' 'dow -data tokenizer.bin 0x14000000' > load.tcl
        powershell.exe -NoProfile -ExecutionPolicy Bypass -File serial.ps1 -Port "$port" -Seconds 900 > serial.log &
        for _ in $(seq 30); do grep -q listening serial.log 2>/dev/null && break; sleep 1; done
        cmd.exe /c "$tools_win\\Vitis\\bin\\xsdb.bat run.tcl"
        wait
        cat serial.log ;;
    *) echo "unknown step $step" >&2; exit 1 ;;
esac
