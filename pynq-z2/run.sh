#!/usr/bin/env bash
# usage (from WSL): pynq-z2/run.sh sim|build|program
# Needs firmware/build/otter_memory.mem (export_firmware_data.py, then build.py --no-copy).
# Vivado runs on Windows, so sources are copied to a Windows directory first.
set -euo pipefail
step=${1:?usage: run.sh sim|build|program}
repo=$(cd "$(dirname "$0")/.." && pwd)
vivado_win=${VIVADO_WIN:-'C:\AMDDesignTools\2025.2\Vivado'}
out=${OUT:-$(wslpath "$(cd /mnt/c && cmd.exe /c 'echo %USERPROFILE%' | tr -d '\r')")/pynqz2-build}

mkdir -p "$out"
cp -r "$repo/2022lab8.srcs" "$repo/pynq-z2" "$out/"
cp "$repo/firmware/build/otter_memory.mem" "$out/"

cd "$out"
cmd.exe /c "$vivado_win\\bin\\vivado.bat -mode batch -nojournal -log $step.log -source pynq-z2\\$step.tcl"
echo "output in $out"
