#!/usr/bin/env bash
# usage (from WSL): pynq-z2/engine/sim.sh     simulates matvec.sv with Vivado's xsim
set -euo pipefail
src=$(cd "$(dirname "$0")" && pwd)
bin=${VIVADO_BIN:-'C:\AMDDesignTools\2025.2\Vivado\bin'}
out=${OUT:-$(wslpath "$(cd /mnt/c && cmd.exe /c 'echo %USERPROFILE%' | tr -d '\r')")/pynqz2-build/engine}
mkdir -p "$out"
cp "$src"/matvec.sv "$src"/matvec_tb.sv "$out/"
cd "$out"
cmd.exe /c "$bin\\xvlog.bat -sv matvec.sv matvec_tb.sv && $bin\\xelab.bat matvec_tb -s tb && $bin\\xsim.bat tb -R" |
    grep -E '^(job|FAIL|----)|ERROR|WARNING' || true
