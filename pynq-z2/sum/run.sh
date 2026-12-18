#!/usr/bin/env bash
# usage (from WSL): pynq-z2/sum/run.sh app|run      (board test; sim.sh is the simulation)
set -euo pipefail
step=${1:?usage: run.sh app|run}
src=$(cd "$(dirname "$0")" && pwd)
export OUT=${OUT:-$(wslpath "$(cd /mnt/c && cmd.exe /c 'echo %USERPROFILE%' | tr -d '\r')")/pynqz2-build/sum}
# same build and load steps as dma/run.sh, with this folder's main.c
cp "$src/main.c" "$OUT/"
sed 's|"$src"/main.c |"$src"/../sum/main.c |; s|^src=.*|src='"$src"'/../dma|' "$src/../dma/run.sh" | bash -s -- "$step"
