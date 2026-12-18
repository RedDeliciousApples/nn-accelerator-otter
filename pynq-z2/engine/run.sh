#!/usr/bin/env bash
# usage (from WSL): pynq-z2/engine/run.sh hw|app|run
#   hw   Vivado: system_bd.tcl + the engine sources -> system.xsa
#   app  Vitis: compile main.c
#   run  load bitstream and program over JTAG, print the serial output
set -euo pipefail
step=${1:?usage: run.sh hw|app|run}
src=$(cd "$(dirname "$0")" && pwd)
tools_win=${AMD_WIN:-'C:\AMDDesignTools\2025.2'}
port=${PORT:-COM4}
base=$(wslpath "$(cd /mnt/c && cmd.exe /c 'echo %USERPROFILE%' | tr -d '\r')")/pynqz2-build
out=${OUT:-$base/engine_board}
mkdir -p "$out"
cp "$src"/{main.c,system_bd.tcl,matvec.sv,matvec_wrapper.v} "$src"/../dma/build.tcl "$src"/../ps/{app.py,run.tcl,serial.ps1} "$out/"
cp -r "$base/ps/board_files" "$out/"
cd "$out"
case $step in
    hw)
        rm -f system.xsa
        cmd.exe /c "$tools_win\\Vivado\\bin\\vivado.bat -mode batch -nojournal -log build.log -source build.tcl" |
            grep -E '^RESULT|^ERROR' || true
        [ -f system.xsa ] || { echo "build failed, see $out/build.log"; exit 1; } ;;
    app)
        printf '%s\n' 'USER_COMPILE_OPTIMIZATION_LEVEL=-O3' 'USER_COMPILE_OTHER_FLAGS=-mfpu=neon' > flags.txt
        rm -rf ws
        cmd.exe /c "$tools_win\\Vitis\\bin\\vitis.bat -s app.py" ;;
    run)
        unzip -p system.xsa '*.bit' > system.bit
        powershell.exe -NoProfile -ExecutionPolicy Bypass -File serial.ps1 -Port "$port" -Seconds 120 > serial.log &
        for _ in $(seq 30); do grep -q listening serial.log 2>/dev/null && break; sleep 1; done
        cmd.exe /c "$tools_win\\Vitis\\bin\\xsdb.bat run.tcl"
        wait
        cat serial.log ;;
    *) echo "unknown step $step" >&2; exit 1 ;;
esac
