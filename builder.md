## Using µLind builder to make software for µLind platform

### Build and start the container

Check out this repository next to the other microlind repositories. The parent
directory is mounted in the container as `~/microlind`.

    docker compose build
    docker compose up -d
    docker compose exec devcontainer bash

If your user or group id is not 1000, pass them to the build:

    HOST_UID=$(id -u) HOST_GID=$(id -g) docker compose build

The image build ends with `tests/smoke-test.sh`, which compiles a small source
file with each toolchain. A tool that does not work stops the build there.

### What is installed

| Tool | Version | Used for |
| --- | --- | --- |
| lwtools (`lwasm`, `lwlink`, `lwar`, `lwobjdump`) | 4.26 | 6309 assembly: BIOS, MLOS, Wozmon |
| CMOC | 0.1.102 | C for the 6809/6309 |
| vbcc (`vc`, `vbcchc12`) | latest at build time | alternative C compiler for the 6809/6309 |
| vasm (`vasm6809_std`), vlink | latest at build time | assembler and linker for vbcc |
| ToolShed (`os9`, `decb`, `cecb`, `mamou` and others) | 2.7.0 | OS-9, NitrOS-9 and Disk BASIC disk images |
| `cupl` (WinCUPL's `cupl.exe` 5.0a, run through Wine) | 5.30.4 | GAL logic, `.pld` to `.jed` |
| minipro | 0.7.4 | programming GALs, ROMs and AVRs with a TL866/T48/T56 |
| avr-gcc, avr-libc, avr-gdb | Ubuntu 24.04 | PS/2 and RTC controller |
| gcc, cmake, check, gtest, gcovr, lcov | Ubuntu 24.04 | MLFS library, host tools and tests |

### 6309 software

    cd ~/microlind/microlind-sw/bios
    make

The result is `build/bios.ihex`. To assemble a file by hand:

    lwasm -3 -f ihex -o file.ihex file.asm

To compile C with vbcc, put a linker script named `link.ld` in the current
directory and run `vc`. `tests/link.ld` in this repository is an example.

    vc -o program.srec main.c

vbcc's 6809/6309 code generator is part of its `hc12` target, so the compiler
itself is called `vbcchc12`. `vc` selects the 6309 and writes S-records. Its
settings are in `config/vc.config`. The image has no C library for vbcc.

### Disk images

ToolShed works on OS-9/NitrOS-9 images with `os9` and on Disk BASIC images with
`decb`. An image and a file inside it are separated by a comma:

    os9 format -e -t35 -ss -sd disk.dsk
    os9 copy file.txt disk.dsk,file.txt
    os9 dir disk.dsk

Its FUSE tool, `cocofuse`, is not included.

### GAL logic

    cd ~/microlind/microlind-fw/logic/address-logic
    cupl address-logic.pld

This writes `address-logic.jed` and the `.doc`, `.lst`, `.abs` and `.sim` files
next to the source. Flags for `cupl.exe` go before the file name. For example,
`-kd` turns on the "Demorganize all" option, which the existing MEM-LOGIC fuse
map was made with:

    cupl -kd MEM-LOGIC.PLD

Run `cupl --help` for all flags. `cupl` fails, and removes the old `.jed`, when
the design does not compile.

### AVR firmware

    cd ~/microlind/microlind-fw/PS2-Controller
    cmake -S . -B build
    cmake --build build

### Programming chips

The container can use a TL866, T48 or T56 programmer on the host's USB bus. If
minipro does not have permission to open it, install minipro's udev rules on the
host (`udev/` in the minipro sources); the container's own rules have no effect.

    minipro -L ATF22V10
    minipro -p 'ATF22V10CQZ(UES)' -w address-logic.jed

### Note on WinCUPL

The image build downloads WinCUPL from Microchip. It is free to use, but it is
not open source, so do not push the built image to a public registry.
