#!/usr/bin/env bash
# usage (from WSL): pynq-z2/ps/run.sh hw|app|run
#   hw   Vivado: processing system -> system.xsa
#   app  Vitis: system.xsa + main.c -> app.elf
#   run  load over JTAG and print the serial output
set -euo pipefail
step=${1:?usage: run.sh hw|app|run}
src=$(cd "$(dirname "$0")" && pwd)
tools_win=${AMD_WIN:-'C:\AMDDesignTools\2025.2'}
zip=${BOARD_ZIP:-$src/../../../pynq-z2.zip}
port=${PORT:-COM4}
out=${OUT:-$(wslpath "$(cd /mnt/c && cmd.exe /c 'echo %USERPROFILE%' | tr -d '\r')")/pynqz2-build/ps}

mkdir -p "$out/board_files"
cp "$src"/{hw.tcl,main.c,app.py,run.tcl,serial.ps1} "$out/"
cd "$out"
case $step in
    hw)
        unzip -oq "$zip" -d board_files
        cmd.exe /c "$tools_win\\Vivado\\bin\\vivado.bat -mode batch -nojournal -log hw.log -source hw.tcl" ;;
    app)
        rm -rf ws   # app.py's own cleanup can leave folders behind, which Vitis then rejects
        cmd.exe /c "$tools_win\\Vitis\\bin\\vitis.bat -s app.py" ;;
    run)
        powershell.exe -NoProfile -ExecutionPolicy Bypass -File serial.ps1 -Port "$port" > serial.log &
        for _ in $(seq 30); do grep -q listening serial.log 2>/dev/null && break; sleep 1; done
        cmd.exe /c "$tools_win\\Vitis\\bin\\xsdb.bat run.tcl"
        wait
        cat serial.log ;;
    *) echo "unknown step $step" >&2; exit 1 ;;
esac
