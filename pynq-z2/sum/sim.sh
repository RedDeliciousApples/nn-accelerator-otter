#!/usr/bin/env bash
# usage (from WSL): pynq-z2/sum/sim.sh     simulates stream_sum.sv with Vivado's xsim
set -euo pipefail
src=$(cd "$(dirname "$0")" && pwd)
bin=${VIVADO_BIN:-'C:\AMDDesignTools\2025.2\Vivado\bin'}
out=${OUT:-$(wslpath "$(cd /mnt/c && cmd.exe /c 'echo %USERPROFILE%' | tr -d '\r')")/pynqz2-build/sum}
mkdir -p "$out"
cp "$src"/stream_sum.sv "$src"/stream_sum_tb.sv "$out/"
cd "$out"
cmd.exe /c "$bin\\xvlog.bat -sv stream_sum.sv stream_sum_tb.sv && $bin\\xelab.bat stream_sum_tb -s tb && $bin\\xsim.bat tb -R" |
    grep -E '^(ok|FAIL|----)|ERROR|WARNING' || true
