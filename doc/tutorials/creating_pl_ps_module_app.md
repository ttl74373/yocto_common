# Creating a PL/PS module app

This tutorial is for FPGA engineers who want to connect their own PL logic to
Linux userspace with C++ and the device tree. You do not need much C++
experience: we will start from the existing `example_vhdl_module`, add one
register, and use the repo's `mpsoc_` commands to build, boot, and test it.

What you will end up with:

- A VHDL register that is a free-running counter at the PL clock rate, readable
  and loadable over AXI-Lite.
- A device-tree description so Linux binds the block to the standard UIO
  driver (`uio_pdrv_genirq`) instead of hard-coding its address.
- A small C++ program, `mpsoc-counter`, that mmaps the UIO device, loads a new
  counter value, and prints counter reads in a loop.
- A counter debug section in the existing browser GUI (`mpsoc-webserver`).
- A repeatable build-and-test flow using the `mpsoc_` commands.

## 0. Files used in this tutorial

| Purpose | File |
| --- | --- |
| Shared AXI-Lite VHDL module | `mpsoc/pl/common/rtl/example_vhdl_module.vhd` |
| Device-tree overlay | `mpsoc/pl/common/dts/example_vhdl_module.dtso` |
| C++ counter example | `mpsoc/ps/common/apps/mpsoc-counter/mpsoc-counter.cpp` |
| C++ Yocto recipe | `mpsoc/ps/common/meta-mpsoc/recipes-apps/mpsoc-counter/mpsoc-counter_1.0.bb` |
| Host SSH helper | `mpsoc/ps/common/scripts/counter.sh` |
| UIO modprobe config | `mpsoc/ps/common/meta-mpsoc/recipes-kernel/mpsoc-uio/` |
| Python register helper | `mpsoc/ps/python/example_vhdl_module.py` |
| Webserver + GUI | `mpsoc/ps/python/mpsoc_webserver.py`, `mpsoc/ps/python/static/` |
| Yocto image package list | `mpsoc/ps/common/conf/mpsoc-common.conf.in` |

Follow the steps below to add the counter implementation to your checkout; use
the same places when you add your own register.

## 1. Start from the existing AXI-Lite module

`example_vhdl_module.vhd` is a simple AXI4-Lite slave. It has one read/write
address channel and one read address channel. Linux talks to it through
memory-mapped register reads and writes: the kernel UIO driver (`uio_pdrv_genirq`)
binds the device from the device tree and exposes the register region as a
device node (`/dev/uioN`). Userspace then `mmap()`s that node and reads/writes
32-bit registers. This is safer than mapping arbitrary physical memory with
`/dev/mem`: the kernel owns the device region, the mapping is scoped to the
device, and permissions/udev can be managed normally. `/dev/mem` remains only
as a debug fallback during bring-up.

Register map before this tutorial:

| Index | Byte offset | Access | Meaning |
| --- | --- | --- | --- |
| 0 | `0x00` | read-only | Magic block ID `0x4D50534F` |
| 1..7 | `0x04`..`0x1C` | read/write | Scratch registers with readback |

The PL clock `s_axi_aclk` on KR260 is about 100 MHz (99.999 MHz). The AXI-Lite
interface declaration (`X_INTERFACE_PARAMETER` with `FREQ_HZ 99999000`) tells
Vivado that this module runs on that clock.

## 2. Add the new counter register in VHDL

Open `mpsoc/pl/common/rtl/example_vhdl_module.vhd`. We add register index 8 at
byte offset `0x20` as a counter:

1. Increase `NUM_REGS` from 8 to 9 and name the new index.
2. Declare a 32-bit `counter` signal.
3. On every `rising_edge(s_axi_aclk)`, increment the counter, unless a write to
   register 8 loads a new value.
4. On an AXI read of register 8, return the current counter value.
5. On reset, clear the counter to 0.

The key part of the architecture looks like this:

```vhdl
constant NUM_REGS : integer := 9;
constant REG_COUNTER_INDEX : integer := 8;
signal counter : unsigned(31 downto 0) := (others => '0');
```

Inside the existing clocked AXI process:

```vhdl
if s_axi_aresetn = '0' then
    counter <= (others => '0');
    -- ... existing reset code ...
else
    counter <= counter + 1;  -- free-running at s_axi_aclk

    -- ... existing AXI-Lite AW/W/B handling ...
    if aw_index_v = REG_COUNTER_INDEX then
        -- A full-word write loads the counter; byte strobes update only
        -- the selected bytes.
        if wstrb_q(0) = '1' then
            counter(7 downto 0) <= unsigned(wdata_q(7 downto 0));
        end if;
        if wstrb_q(1) = '1' then
            counter(15 downto 8) <= unsigned(wdata_q(15 downto 8));
        end if;
        if wstrb_q(2) = '1' then
            counter(23 downto 16) <= unsigned(wdata_q(23 downto 16));
        end if;
        if wstrb_q(3) = '1' then
            counter(31 downto 24) <= unsigned(wdata_q(31 downto 24));
        end if;
    else
        -- existing scratch-register write logic
    end if;

    -- ... existing AXI-Lite AR/R handling ...
    if ar_index_v = REG_COUNTER_INDEX then
        rdata_q <= std_logic_vector(counter);
    elsif ar_index_v < NUM_REGS then
        rdata_q <= regs(ar_index_v);
    else
        rdata_q <= x"DEADBEEF";
    end if;
end if;
```

Why the order matters: the counter increment is assigned first, then a write
load overrides it in the same clock cycle. That keeps the counter running
continuously while still allowing a write to load a new value. A 32-bit counter
at ~100 MHz wraps every ~42.9 seconds, which is fine for a visibility register.

## 3. Describe the register block in the device tree and bind it to UIO

The device tree is the hardware/software contract. The node's `reg` property
gives the AXI-Lite base address and size, and `compatible` lets Linux pick a
driver. We use the in-tree **`uio_pdrv_genirq`** driver via the
`"generic-uio"` compatible string, so we do not have to write a custom kernel
module for a simple register block.

The overlay adds:

- `compatible = "xlnx,example-vhdl-module-1.0", "generic-uio"` — the first
  string keeps the design-specific identity used by existing tooling; the
  second matches `uio_pdrv_genirq`.
- `linux,uio-name = "example_vhdl_module"` — the human-readable name exposed at
  `/sys/class/uio/uioN/name`.
- `xlnx,num-regs = <9>` — register count metadata used by userspace.

Update `mpsoc/pl/common/dts/example_vhdl_module.dtso`:

```dts
/dts-v1/;
/plugin/;

/ {
    fragment@0 {
        target-path = "/pl-bus";

        __overlay__ {
            #address-cells = <2>;
            #size-cells = <2>;

            example_vhdl_module@80020000 {
                compatible = "xlnx,example-vhdl-module-1.0", "generic-uio";
                reg = <0x00 0x80020000 0x00 0x10000>;
                xlnx,num-regs = <9>;
                linux,uio-name = "example_vhdl_module";
            };
        };
    };
};
```

### How the generic UIO driver is enabled

`uio_pdrv_genirq` takes the compatible string to match as a module parameter.
Create a tiny recipe in
`mpsoc/ps/common/meta-mpsoc/recipes-kernel/mpsoc-uio/` that installs:

```text
mpsoc-uio_1.0.bb
files/uio_pdrv_genirq.conf:
options uio_pdrv_genirq of_id=generic-uio
```

```bitbake
SUMMARY = "UIO configuration for example_vhdl_module"
DESCRIPTION = "Configures uio_pdrv_genirq to bind device-tree nodes compatible with generic-uio."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

SRC_URI = "file://uio_pdrv_genirq.conf"

S = "${WORKDIR}"

inherit allarch

do_install() {
    install -d ${D}${sysconfdir}/modprobe.d
    install -m 0644 ${WORKDIR}/uio_pdrv_genirq.conf ${D}${sysconfdir}/modprobe.d/uio_pdrv_genirq.conf
}
```

Update `mpsoc/ps/common/conf/mpsoc-common.conf.in` to add the `mpsoc-uio`
config package and `kernel-module-uio-pdrv-genirq` to `IMAGE_INSTALL:append`,
and add `uio_pdrv_genirq` to `KERNEL_MODULE_AUTOLOAD`. After boot, Linux
creates:

```text
/sys/class/uio/uio0/name                -> "example_vhdl_module"
/sys/class/uio/uio0/maps/map0/size      -> mapped register region size
/dev/uio0                               -> mmap()-able device node
```

If there are multiple UIO devices, the number may differ; apps should scan
`/sys/class/uio/uio*/name` for `example_vhdl_module` instead of hard-coding
`/dev/uio0`.

Keep these three things in sync:

- `NUM_REGS` in `example_vhdl_module.vhd` (9).
- `xlnx,num-regs` in `example_vhdl_module.dtso` (9).
- `DEFAULT_REG_COUNT` in `mpsoc/ps/python/example_vhdl_module.py` (9) and
  `kDefaultRegCount` in the C++ apps (9) are fallbacks when the property is
  missing.

Userspace still reads `xlnx,num-regs` from the device tree (or uses the
fallback) to know how many registers to display/test; the base address and the
mmap itself come from the UIO device selected by the kernel driver.

## 4. Keep the existing tests/webserver aware of the counter

The scratch-register tests write a pattern and immediately expect the same
value back. A running counter never returns the same value twice, so update
these existing files to special-case index 8:

- `mpsoc/ps/python/example_vhdl_module.py`: `COUNTER_INDEX = 8`, register names
  (`ID`, `REGn`, `COUNTER`), the simulated backend increments on reads, and
  `selftest_counter()` loads a value and checks it increments.
- `mpsoc/ps/common/apps/mpsoc-hello/mpsoc-hello.cpp`: skips index 8 in the
  scratch-register pattern loop and adds a counter load/increment check.
- `mpsoc/ps/python/mpsoc_webserver.py`: labels index 8 as `COUNTER` and skips
  the exact readback check when loading the counter, because the counter keeps
  incrementing between the write and the readback.

If you add another free-running or special register, update these same places
so the tests do not treat it as a plain scratch register.

## 5. Add a small C++ app that uses the counter

Create the new app at
`mpsoc/ps/common/apps/mpsoc-counter/mpsoc-counter.cpp`. It does four things:

1. Scans `/sys/class/uio/uio*/name` for the entry named `example_vhdl_module`
   (created from the `linux,uio-name` device-tree property). It also reads the
   device-tree node for `xlnx,num-regs` and display/debug base information.
2. Opens the matching `/dev/uioN` and `mmap()`s map 0 (the AXI-Lite register
   region claimed by the kernel driver).
3. Writes a value to register index 8 to load the counter.
4. Reads index 8 in a `for` loop and prints hex and decimal values.

The core access pattern is still a volatile pointer to the mapped registers,
but now the mapping comes from the UIO device node:

```cpp
int fd = open("/dev/uio0", O_RDWR | O_SYNC);
volatile uint32_t* regs =
    reinterpret_cast<volatile uint32_t*>(
        mmap(nullptr, size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0));

uint32_t magic = regs[0];          // ID register
regs[8] = load_value;              // load counter
uint32_t value = regs[8];          // read current counter
```

`mmap()` offset 0 on a UIO device maps `map0`, which starts at the region base
(here `0x80020000`). You do not add the physical base address in your pointer
arithmetic. `volatile` tells the C++ compiler that the hardware can change the
value without the program writing it, so it must perform the read on every
access. The `std::atomic_thread_fence` calls make the read/write order explicit
for the compiler and CPU memory model.

For bring-up or an old image without UIO enabled, the app falls back to
`/dev/mem` and prints a warning; pass `--devmem` to force that fallback
explicitly. The production path taught here is the UIO device.

Run it on the board with:

```text
mpsoc-counter --load 0x1000 --iterations 5 --delay-ms 100
```

Options:

| Option | Default | Meaning |
| --- | --- | --- |
| `--device-tree <dir>` | `/proc/device-tree` | Where to find device-tree metadata |
| `--base <addr>` | from device tree | Manual `/dev/mem` base override |
| `--load <value>` | `0x1000` | Value written to load the counter |
| `--iterations <n>` | `10` | Number of reads printed |
| `--delay-ms <n>` | `100` | Sleep between reads |
| `--devmem` | off | Force `/dev/mem` instead of UIO (debug fallback) |

### Easy edits for trying changes

- Change the default starting value by editing `kDefaultLoad`.
- Change the default loop length or delay by editing `kDefaultIterations` and
  `kDefaultDelayMs`.
- Read a different register by changing `kCounterIndex` (and keeping the VHDL
  and device tree in sync).
- Add more output or calculations in the loop in `main()`; the hardware access
  is just `map.read(index)` and `map.write(index, value)`.

## 6. Package the app in Yocto

Create the recipe at
`mpsoc/ps/common/meta-mpsoc/recipes-apps/mpsoc-counter/mpsoc-counter_1.0.bb`.
It compiles `mpsoc-counter.cpp` with the Yocto C++ compiler and installs
`/usr/bin/mpsoc-counter`, following the same pattern as `mpsoc-hello`:

```bitbake
SUMMARY = "MPSOC PL/PS counter register example application"
DESCRIPTION = "Small C++ application that locates the example_vhdl_module AXI-Lite register block via the Linux device tree, loads the 32-bit counter register, and prints counter reads in a loop."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

FILESEXTRAPATHS:prepend := "${THISDIR}/../../../apps/mpsoc-counter:"
SRC_URI = "file://mpsoc-counter.cpp"

S = "${WORKDIR}"
B = "${WORKDIR}/build"

do_compile() {
    install -d ${B}
    ${CXX} ${CXXFLAGS} -std=c++17 -O2 -Wall -Wextra \
        ${S}/mpsoc-counter.cpp -o ${B}/mpsoc-counter ${LDFLAGS}
}

do_install() {
    install -d ${D}${bindir}
    install -m 0755 ${B}/mpsoc-counter ${D}${bindir}/mpsoc-counter
}
```

Update `mpsoc/ps/common/conf/mpsoc-common.conf.in` to add `mpsoc-counter`,
`mpsoc-uio`, and `kernel-module-uio-pdrv-genirq` to `IMAGE_INSTALL:append`, and
autoload `uio_pdrv_genirq` in `KERNEL_MODULE_AUTOLOAD`. The `mpsoc-uio` recipe
only installs the modprobe option file that tells the generic UIO driver to
bind nodes with `compatible = "generic-uio"`. When you add a new app of your
own, copy the recipe directory, change the name and source file, and add the
package to `IMAGE_INSTALL`.

## 7. Build and verify on the board

The normal development loop uses network boot so you do not need to reflash the
SD card for every PL/software change (see [Boot options](../boot.md) for the
full boot-mode guide).

```bash
source setupProj.sh
mpsoc_status kr260
```

If the board is not already set up for network boot:

```bash
export MPSOC_HOST_TFTP_IP=<your-host-ip>
mpsoc_pxe_server kr260
mpsoc_boot kr260 netboot /dev/sdX     # seed card once; use your SD device
```

For a new PL design + new device tree + new C++ app:

```bash
mpsoc_pl kr260              # rebuild XSA and PL bitstream
mpsoc_configure kr260       # refresh Yocto config (includes new package list)
mpsoc_yocto_build kr260     # rebuild image, DTB, boot scripts, publish artifacts
```

If you also changed the QSPI boot firmware inputs (FSBL/PMUFW/U-Boot or you want
an offline SD-only deployment), also stage QSPI:

```bash
mpsoc_bootbin kr260
mpsoc_boot kr260 qspi /media/$USER/boot
```

Power-cycle the board (with network boot it fetches the new `system.bit`,
`Image`, and `system.dtb` from TFTP and the new rootfs from NFS). Then from the
host:

```bash
mpsoc_counter kr260 --load 0x1000 --iterations 5
```

`mpsoc_counter` SSHes to the board and runs `mpsoc-counter` there. Expected
output looks like:

```text
>>> mpsoc-counter
    base=0x80020000 count=9
    device tree node: /proc/device-tree/pl-bus/example_vhdl_module@80020000
    backend: UIO /dev/uio0
    loaded counter with 0x00001000
    read[0] = 0x00001003 (4099)
    read[1] = 0x000a7a2f (686639)
    read[2] = 0x0014e45b (1369179)
    ...
RESULT: PASS
```

The exact values depend on how many PL clocks passed between the load and each
read. With `--delay-ms 100` and a 100 MHz clock you should see the value increase
by roughly 10,000,000 between reads.

Also verify the rest of the PL software still works:

```bash
mpsoc_hello kr260
mpsoc_webserver_test kr260
```

`mpsoc_hello` runs the original AXI-Lite scratch-register test plus the counter
check; `mpsoc_webserver_test` runs the Python write/read/verify test.

## 8. Debug the counter from the webserver

The GUI now has a **Counter register** section at the top (in addition to the
full register table). Open it from the host:

```bash
mpsoc_webserver kr260 --open
# or browse to http://<board-ip>:8080/
```

The GUI uses the same UIO device for reads/writes (and shows the backend in the
Source card, e.g. `uio:/dev/uio0 (device-tree:...)`), with `/dev/mem` only as a
`--devmem` debug fallback.

In the Counter register section:

- **Current value** shows the latest counter read in hex and decimal.
- **Load value** lets you type a new 32-bit value and click **Load counter**
  (or press Enter). The board writes index 8 over AXI-Lite.
- **Read once** refreshes immediately; enable **Auto refresh** in the Registers
  panel to poll every second.
- The message line confirms the loaded value and the first readback.

You can also use the JSON API directly:

```bash
# read all registers (counter is the entry with "kind": "counter")
curl http://<board-ip>:8080/api/registers

# load the counter with 0x1000
curl -X POST -H 'Content-Type: application/json' \
  -d '{"value":"0x1000"}' \
  http://<board-ip>:8080/api/registers/8
```

On the board itself, the same test is available as:

```bash
test-example-vhdl-module
```

## 9. Common problems

- **`FAIL: device tree reports 8 registers; ... expected xlnx,num-regs >= 9`**:
  the DTB still has the old overlay. Check `xlnx,num-regs = <9>` in
  `example_vhdl_module.dtso`, run `mpsoc_yocto_build kr260`, and make sure the
  board booted the new `system.dtb` (power-cycle with netboot, or reflash/update
  the SD card).
- **Magic mismatch / `SError` / hang when probing PL**: the running bitstream
  and device tree do not match. Rebuild PL and Yocto from the same XSA:
  `mpsoc_pl kr260` then `mpsoc_yocto_build kr260`; rebuild/stage QSPI if you
  changed boot firmware inputs.
- **Counter does not increment**: check the RTL actually has the
  `counter <= counter + 1` assignment and `NUM_REGS = 9`, then confirm the new
  bitstream is loaded (`system.bit` in the boot partition or TFTP directory) and
  matches the DTB.
- **Counter only changes when you write it**: you are reading scratch register
  index 7 or the DTB reports fewer than 9 registers; verify the counter is at
  offset `0x20` (index 8).
- **`backend: /dev/mem (UIO device not found)`**: the image or DTB does not have
  UIO configured yet. Re-run `mpsoc_configure kr260` and
  `mpsoc_yocto_build kr260` so the rebuild includes `mpsoc-uio`,
  `kernel-module-uio-pdrv-genirq`, and the overlay's `generic-uio` compatible;
  then power-cycle with the new DTB/kernel/rootfs. Check on the board:
  `ls /sys/class/uio`, `cat /sys/class/uio/uio*/name`, `ls -l /dev/uio*`, and
  `modprobe uio_pdrv_genirq of_id=generic-uio`. If UIO fails on an old image,
  the app still falls back to `/dev/mem` as a temporary debug path.
- **UIO device permission denied**: `/dev/uioN` is normally root-owned. Run the
  apps/webserver as root or add a udev rule granting the development user
  access. The image's webserver service already runs as root.
- **`/dev/mem` permission denied**: only relevant when using the `--devmem`
  fallback; run as root.
- **`register base must be page aligned`**: only relevant to the `/dev/mem`
  fallback; the UIO mapping starts at the kernel's page-aligned map 0 base, and
  the KR260 block at `0x80020000` is aligned.

## 10. Next steps

- Add another register following the same four-step recipe: VHDL write/read
  logic, `NUM_REGS` and overlay update, software register metadata, and a small
  loop in `mpsoc-counter.cpp`.
- Change the counter to count events from your own PL logic instead of every
  clock (for example an enable input or a pulse from another module).
- Explore [DMA tests](../apps_dma.md) for high-bandwidth PL/PS transfers and
  [Apps](../apps.md) for the webserver and test helpers.
