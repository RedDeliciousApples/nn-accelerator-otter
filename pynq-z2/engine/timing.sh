#!/usr/bin/env bash
# usage (from WSL): pynq-z2/engine/timing.sh    does matvec.sv alone make 100 MHz?
set -euo pipefail
src=$(cd "$(dirname "$0")" && pwd)
vivado=${VIVADO_BIN:-'C:\AMDDesignTools\2025.2\Vivado\bin'}
out=${OUT:-$(wslpath "$(cd /mnt/c && cmd.exe /c 'echo %USERPROFILE%' | tr -d '\r')")/pynqz2-build/timing}
mkdir -p "$out"
cp "$src"/matvec.sv "$src"/timing.tcl "$out/"
cd "$out"
rm -f utilization.rpt worst_path.rpt      # never show a previous run's figures
cmd.exe /c "$vivado\\vivado.bat -mode batch -nojournal -log timing.log -source timing.tcl" |
    grep -E '^RESULT|^ERROR|CRITICAL' || true
[ -f worst_path.rpt ] || { echo "build failed, see $out/timing.log"; exit 1; }
grep -E '^\| (Slice LUTs|Slice Registers|DSPs) ' utilization.rpt
grep -E 'Source:|Destination:|Data Path Delay|Logic Levels' worst_path.rpt
echo "full reports in $out"
