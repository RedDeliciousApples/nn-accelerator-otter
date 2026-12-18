# Test and timing commands

Run these from WSL, in the repository root. Vivado output goes to
`C:\Users\<you>\pynqz2-build\`.

## Simulation tests (no board needed)

| Command | What it tests |
|---|---|
| `pynq-z2/engine/sim.sh` | the matrix-vector engine (`matvec.sv`), 21 jobs |
| `pynq-z2/sum/sim.sh` | `stream_sum.sv` |
| `pynq-z2/run.sh sim` | MNIST system and Z2 top level (needs `firmware/build/otter_memory.mem`) |

## Timing (no board needed)

| Command | What it checks |
|---|---|
| `pynq-z2/engine/timing.sh` | the engine alone at 100 MHz; positive slack passes |
| `pynq-z2/run.sh build` | full MNIST build; stops if timing is not met |

## On the board

Run `pynq-z2/ps/run.sh hw` once first: the `llm` and `engine` builds use its output.

| Command | What it does |
|---|---|
| `pynq-z2/run.sh program` | loads the MNIST design (after `build`) |
| `pynq-z2/engine/run.sh hw`, `app`, then `run` | engine test against the ARM |
| `pynq-z2/sum/run.sh app` then `run` | DMA and `stream_sum` test (needs that bitstream built) |
| `pynq-z2/bench/run.sh app` then `run` | DMA speed sweep, same bitstream |
| `pynq-z2/llm/run.sh ref` | stories15M on the PC, the reference output |
| `pynq-z2/llm/run.sh app` then `run` | stories15M on the ARM |

Put `INT8=1` in front of the `llm` commands for the int8 version, or
`ENGINE=1` in front of `app` and `run` to use the FPGA engine
(build it first with `pynq-z2/engine/run.sh hw`). `ref` only needs `INT8=1`.
