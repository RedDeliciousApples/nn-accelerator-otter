#!/usr/bin/env bash
# usage (from WSL): pynq-z2/dma/run.sh app|run
# Needs system.xsa from build.tcl in the build directory.
#   app  Vitis: compile main.c
#   run  load bitstream and program over JTAG, print the serial output
set -euo pipefail
step=${1:?usage: run.sh app|run}
src=$(cd "$(dirname "$0")" && pwd)
tools_win=${AMD_WIN:-'C:\AMDDesignTools\2025.2'}
port=${PORT:-COM4}
out=${OUT:-$(wslpath "$(cd /mnt/c && cmd.exe /c 'echo %USERPROFILE%' | tr -d '\r')")/pynqz2-build/dma}

cp "$src"/main.c "$src"/../ps/{app.py,run.tcl,serial.ps1} "$out/"
cd "$out"
case $step in
    app)
        rm -rf ws   # app.py's own cleanup can leave folders behind, which Vitis then rejects
        cmd.exe /c "$tools_win\\Vitis\\bin\\vitis.bat -s app.py" ;;
    run)
        unzip -p system.xsa '*.bit' > system.bit
        powershell.exe -NoProfile -ExecutionPolicy Bypass -File serial.ps1 -Port "$port" -Seconds 30 > serial.log &
        for _ in $(seq 30); do grep -q listening serial.log 2>/dev/null && break; sleep 1; done
        cmd.exe /c "$tools_win\\Vitis\\bin\\xsdb.bat run.tcl"
        wait
        cat serial.log ;;
    *) echo "unknown step $step" >&2; exit 1 ;;
esac
