"""Build a firmware source and merge the program into the data image.

usage: python firmware/build.py [source.c]
source.c defaults to main.c (the accelerator firmware); use main_sw.c for the
software baseline.
Needs riscv64-unknown-elf-gcc with an rv32i/ilp32 multilib on PATH.
Reads training-tools/artifacts/firmware/otter_data.mem (from export_firmware_data.py)
writes firmware/build/program.dis and firmware/build/otter_memory.mem, and copies the
.mem into every place Vivado and the simulator load it from (see MEM_TARGETS).
"""
import subprocess
import sys
from pathlib import Path

SOURCE = sys.argv[1] if len(sys.argv) > 1 else "main.c"

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
BUILD = HERE / "build"
DATA_MEM = ROOT / "training-tools" / "artifacts" / "firmware" / "otter_data.mem"
MEM_TARGETS = [
    ROOT / "2022lab8.srcs" / "sources_1" / "imports" / "Downloads" / "otter_memory.mem",
    ROOT / "2022lab8.ip_user_files" / "mem_init_files" / "otter_memory.mem",
    ROOT / "2022lab8.sim" / "sim_1" / "behav" / "xsim" / "otter_memory.mem",
]
MEM_SIZE = 0x10000
MEM_WORDS = MEM_SIZE // 4
CODE_LIMIT = 0x4000
PREFIX = "riscv64-unknown-elf-"


def run(*args):
    subprocess.run([str(a) for a in args], check=True)


BUILD.mkdir(exist_ok=True)
elf, binary = BUILD / "program.elf", BUILD / "program.bin"
run(PREFIX + "gcc", "-march=rv32i", "-mabi=ilp32", "-O2", "-nostdlib", "-ffreestanding",
    "-T", HERE / "link.ld", HERE / "start.S", HERE / SOURCE, "-lgcc", "-o", elf)
run(PREFIX + "objcopy", "-O", "binary", elf, binary)
with open(BUILD / "program.dis", "w") as f:
    subprocess.run([PREFIX + "objdump", "-d", elf], check=True, stdout=f)

program = binary.read_bytes()
assert len(program) <= CODE_LIMIT, f"program is {len(program)} bytes, limit {CODE_LIMIT}"
program += bytes(-len(program) % 4)

words = DATA_MEM.read_text().split()
assert len(words) == MEM_WORDS, (
    f"{DATA_MEM} has {len(words)} words, expected {MEM_WORDS}; "
    "re-run training-tools/export_firmware_data.py to regenerate the full image"
)
program_words = [int.from_bytes(program[i:i + 4], "little") for i in range(0, len(program), 4)]
assert all(int(w, 16) == 0 for w in words[:CODE_LIMIT // 4]), "code area of the data image is not empty"
words[:len(program_words)] = [f"{w:08x}" for w in program_words]
assert len(words) == MEM_WORDS, "merge changed the image length"
image = "\n".join(words) + "\n"
(BUILD / "otter_memory.mem").write_text(image)
print(f"program: {len(program)} bytes -> {BUILD / 'otter_memory.mem'} ({len(words)} words)")
for target in MEM_TARGETS:
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(image)
    print(f"copied -> {target.relative_to(ROOT)}")
