# Creating a PL/PS module app

- This tutorial is for FPGA engineers who want to connect their own PL logic
- to Linux userspace with C++ and the device tree.
- You do not need much C++ experience:
- we will copy the existing `example_vhdl_module` as a starting template,
- rename the tutorial module to **`my_module`**, add one register,
- and use the repo's `mpsoc_` commands to build, boot, and test it.

- What you will end up with:

- A VHDL register that is a free-running counter at the PL clock rate,
- readable and loadable over AXI-Lite.
- A device-tree description so Linux binds the block to the standard UIO driver
- (`uio_pdrv_genirq`) instead of hard-coding its address.
- A small C++ program, `mpsoc-counter`, that mmaps the UIO device,
- loads a new counter value, and prints counter reads in a loop.
- A counter debug section in the existing browser GUI (`mpsoc-webserver`).
- A repeatable build-and-test flow using the `mpsoc_` commands.

## 0. Files used in this tutorial

| Purpose | File |
| --- | --- |
| Tutorial module (copied from `example_vhdl_module`) | `mpsoc/pl/modules/my_module/` |
| Tutorial AXI-Lite VHDL module | `mpsoc/pl/modules/my_module/src/my_module.vhd` |
| Tutorial device-tree overlay | `mpsoc/pl/modules/my_module/dts/my_module.dtso` |
| Tutorial GHDL simulation | `mpsoc/pl/modules/my_module/sim/run_ghdl.sh` |
| C++ counter example | `mpsoc/ps/common/apps/mpsoc-counter/mpsoc-counter.cpp` |
| C++ Yocto recipe | `mpsoc/ps/common/meta-mpsoc/recipes-apps/mpsoc-counter/mpsoc-counter_1.0.bb` |
| Host SSH helper | `mpsoc/ps/common/scripts/counter.sh` |
| UIO modprobe config | `mpsoc/ps/common/meta-mpsoc/recipes-kernel/mpsoc-uio/` |
| Python register helper | `mpsoc/ps/python/example_vhdl_module.py` |
| Webserver + GUI | `mpsoc/ps/python/mpsoc_webserver.py`, `mpsoc/ps/python/static/` |
| Yocto image package list | `mpsoc/ps/common/conf/mpsoc-common.conf.in` |

- Follow the steps below to add the counter implementation to your checkout;
- use the same places when you add your own register.
- [Appendix A](#appendix-a-detailed-source-change-checklist) contains the exact
- file-by-file change checklist, including complete source for every new file
- and the full modification details for existing files.

## 1. Start from the existing AXI-Lite module

- The copied `my_module.vhd` (originally `example_vhdl_module.vhd`) is
- a simple AXI4-Lite slave.
- It has one read/write address channel and one read address channel.
- Linux talks to it through memory-mapped register reads and writes:
- the kernel UIO driver (`uio_pdrv_genirq`) binds the device from the device
- tree and exposes the register region as a device node (`/dev/uioN`).
- Userspace then `mmap()`s that node and reads/writes 32-bit registers.
- This is safer than mapping arbitrary physical memory with `/dev/mem`:
- the kernel owns the device region, the mapping is scoped to the device,
- and permissions/udev can be managed normally.
- `/dev/mem` remains only as a debug fallback during bring-up.

### 1.1 Copy and rename `example_vhdl_module` to `my_module`

- The tutorial module will be called **`my_module`**.
- Keep the original `example_vhdl_module` intact as the canonical reference
- and copy it to a new module directory:

```bash
cd mpsoc/pl/modules
cp -r example_vhdl_module my_module
mv my_module/src/example_vhdl_module.vhd my_module/src/my_module.vhd
mv my_module/dts/example_vhdl_module.dtso my_module/dts/my_module.dtso
mv my_module/sim/tb_example_vhdl_module.vhd my_module/sim/tb_my_module.vhd
```

- Then rename the identifiers and paths in the copied files:

- `mpsoc/pl/modules/my_module/src/my_module.vhd`: rename the VHDL entity
- and architecture references from `example_vhdl_module` to `my_module`
- (`entity my_module is`, `end entity my_module;`,
- `architecture rtl of my_module is`).
- `mpsoc/pl/modules/my_module/dts/my_module.dtso`:
- rename the node to `my_module@80020000`,
- the compatible string to `"xlnx,my-module-1.0"`, and set
- `linux,uio-name = "my_module"` (you will add the UIO properties in section 3).
- Update the file header comments to refer to `my_module`.
- `mpsoc/pl/modules/my_module/sim/tb_my_module.vhd`:
- rename the testbench entity to `tb_my_module`
- and instantiate `entity work.my_module`.
- `mpsoc/pl/modules/my_module/sim/run_ghdl.sh`:
- set `RTL="${MODULE_DIR}/src/my_module.vhd"`,
- `TB="${SCRIPT_DIR}/tb_my_module.vhd"`,
- use `tb_my_module` in the `ghdl -e` and `ghdl -r` commands,
- and change the VCD/file names to `tb_my_module.vcd`.
- Update `sim/README.md` similarly if desired.
- `mpsoc/pl/kr260/scripts/syn_par.tcl`:
- change the RTL path to `$pl_modules_dir/my_module/src/my_module.vhd`
- and change the block-design module reference
- from `create_bd_cell -type module -reference example_vhdl_module ...`
- to `create_bd_cell -type module -reference my_module ...`.
- The cell/instance name `example_vhdl_module_0` can stay unchanged
- so existing connection lines keep working.
- `mpsoc/ps/common/meta-mpsoc/recipes-bsp/device-tree/device-tree.bbappend`:
- point it at the new overlay directory and names:

```bitbake
FILESEXTRAPATHS:prepend := "${THISDIR}/../../../../../pl/modules/my_module/dts:"
EXTRA_DT_FILES += "my_module.dtso"
```

- replace the compiled overlay path `example_vhdl_module.dtbo` with
- `my_module.dtbo` in the bbappend (and in its warning message).
- Software discovery: the existing Python helper file is still named
- `example_vhdl_module.py`; update its discovery lists plus the C++ apps
- to find `my_module` / `xlnx,my-module` as described in section 4
- and Appendix A (A.5, A.9-A.11).

- After this step, `mpsoc/pl/modules/example_vhdl_module/` remains untouched and
- all subsequent edits in this tutorial apply to `mpsoc/pl/modules/my_module/`.

- Register map before this tutorial:

| Index | Byte offset | Access | Meaning |
| --- | --- | --- | --- |
| 0 | `0x00` | read-only | Magic block ID `0x4D50534F` |
| 1..7 | `0x04`..`0x1C` | read/write | Scratch registers with readback |

- The PL clock `s_axi_aclk` on KR260 is about 100 MHz (99.999 MHz).
- The AXI-Lite interface declaration
- (`X_INTERFACE_PARAMETER` with `FREQ_HZ 99999000`) tells Vivado
- that this module runs on that clock.

## 2. Add the new counter register in VHDL

- Open `mpsoc/pl/modules/my_module/src/my_module.vhd`.
- We add register index 8 at byte offset `0x20` as a counter:

1. Increase `NUM_REGS` from 8 to 9 and name the new index.
2. Declare a 32-bit `counter` signal.
3. On every `rising_edge(s_axi_aclk)`, increment the counter, unless a write to register 8 loads a new value.
4. On an AXI read of register 8, return the current counter value.
5. On reset, clear the counter to 0.

- The key part of the architecture looks like this:

```vhdl
constant NUM_REGS : integer := 9;
constant REG_COUNTER_INDEX : integer := 8;
signal counter : unsigned(31 downto 0) := (others => '0');
```

- Inside the existing clocked AXI process:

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

- Why the order matters: the counter increment is assigned first,
- then a write load overrides it in the same clock cycle.
- That keeps the counter running continuously
- while still allowing a write to load a new value.
- A 32-bit counter at ~100 MHz wraps every ~42.9 seconds,
- which is fine for a visibility register.

- Run the GHDL simulation to check the AXI-Lite interface before building Vivado
- or booting the board:

```bash
cd mpsoc/pl/modules/my_module/sim
./run_ghdl.sh          # add --wave to write tb_my_module.vcd
```

- The bundled testbench checks the magic register, scratch write/readback,
- byte write strobes, read-only register 0, and out-of-range reads.
- Extend it with a counter load/increment check after adding register 8.

## 3. Describe the register block in the device tree and bind it to UIO

- The device tree is the hardware/software contract.
- The node's `reg` property gives the AXI-Lite base address and size,
- and `compatible` lets Linux pick a driver.
- That is a real improvement over a simple `/dev/mem` approach
- where each app hard-codes a physical address:
- with the device tree the kernel discovers and claims the region,
- exposes it through a standard device node (here UIO),
- and the same userspace code keeps working if the address moves
- or a board contains multiple register blocks.
- We use the in-tree **`uio_pdrv_genirq`** driver
- via the `"generic-uio"` compatible string,
- so we do not have to write a custom kernel module for a simple register block.

- **What is a node?** A device-tree node is one hardware object in that tree,
- written as a named block with braces:

```dts
my_module@80020000 {     /* node name: type@unit-address */
    compatible = "xlnx,my-module-1.0", "generic-uio"; /* string list */
    reg = <0x00 0x80020000 0x00 0x10000>;                      /* integer cells */
    xlnx,num-regs = <9>;                                       /* custom property */
    status = "okay";                                           /* string property */
};
```

- The name before `@` identifies the device type
- and the part after `@` is its unit address (`0x80020000`).
- Inside the braces, properties are key/value pairs:
- `compatible` (which driver matches it),
- `reg` (address and size of its registers), `status` (`"okay"`/`"disabled"`),
- and our custom `xlnx,num-regs`.
- Nodes can contain child nodes for buses and sub-devices,
- and at runtime Linux exposes the tree under `/proc/device-tree`
- as directories (nodes) and files (properties).

- **Device tree vs. device-tree overlay:**
- the device tree (compiled to a `.dtb`) is the complete hardware description
- Linux receives at boot, including the PS, clocks, memory,
- and the PL nodes generated from the XSA.
- A device-tree overlay (a `.dtso` compiled to a `.dtbo`) is a small fragment
- applied on top of that base DTB to add or modify nodes
- and properties without editing the generated base tree.
- Here the XSA generator emits the base `my_module` node
- and the overlay enriches it with `xlnx,num-regs`,
- the `generic-uio` compatible string, and `linux,uio-name`
- (and can also provide the node itself if a future flow does not generate it).

- **Advantage of using an overlay:**
- the base DTB is regenerated automatically from the XSA on every PL build,
- so hand edits to it would be overwritten.
- The overlay is a separate source-controlled file
- that is applied after the base DTB is generated;
- it keeps our software-specific properties
- (`xlnx,num-regs`, `generic-uio`, `linux,uio-name`) in this repo,
- survives XSA regeneration,
- makes the hardware/software contract easy to review,
- and can be reused or compiled
- for multiple boards without modifying the Xilinx-generated device tree.

- The overlay adds:

- `compatible = "xlnx,my-module-1.0", "generic-uio"` — the first string keeps
- the design-specific identity used by existing tooling;
- the second matches `uio_pdrv_genirq`.
- `linux,uio-name = "my_module"` — the human-readable name exposed
- at `/sys/class/uio/uioN/name`.
- `xlnx,num-regs = <9>` — register count metadata used by userspace.

- Update `mpsoc/pl/modules/my_module/dts/my_module.dtso`:

```dts
/dts-v1/;                                                /* Device-tree source version 1 */
/plugin/;                                                /* This file is an overlay, not a full DTB */
/ {                                                      /* Root of the overlay */
    fragment@0 {                                         /* First overlay fragment */
        target-path = "/pl-bus";                         /* Apply the overlay under /pl-bus */
        __overlay__ {                                    /* Nodes and properties added to the target */
            #address-cells = <2>;                        /* Child reg addresses use 2 cells (64-bit) */
            #size-cells = <2>;                           /* Child reg sizes use 2 cells (64-bit) */
            my_module@80020000 {               /* AXI-Lite register block node at 0x80020000 */
                compatible = "xlnx,my-module-1.0", "generic-uio"; /* Design identity + UIO driver match */
                reg = <0x00 0x80020000 0x00 0x10000>;    /* Base address 0x80020000, size 64 KiB */
                xlnx,num-regs = <9>;                     /* 9 registers: ID, 7 scratch, counter */
                linux,uio-name = "my_module";  /* Name exposed at /sys/class/uio/uioN/name */
            };                                           /* End my_module node */
        };                                               /* End __overlay__ */
    };                                                   /* End fragment@0 */
};                                                       /* End overlay root */
```

### How the generic UIO driver is enabled

- `uio_pdrv_genirq` takes the compatible string to match as a module parameter.
- Create a tiny recipe in `mpsoc/ps/common/meta-mpsoc/recipes-kernel/mpsoc-uio/`
- that installs:

```text
mpsoc-uio_1.0.bb
files/uio_pdrv_genirq.conf:
options uio_pdrv_genirq of_id=generic-uio
```

```bitbake
SUMMARY = "UIO configuration for my_module"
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

- Update `mpsoc/ps/common/conf/mpsoc-common.conf.in` to add the `mpsoc-uio`
- config package and `kernel-module-uio-pdrv-genirq` to `IMAGE_INSTALL:append`,
- and add `uio_pdrv_genirq` to `KERNEL_MODULE_AUTOLOAD`.
- After boot, Linux creates:

```text
/sys/class/uio/uio0/name                -> "my_module"
/sys/class/uio/uio0/maps/map0/size      -> mapped register region size
/dev/uio0                               -> mmap()-able device node
```

- If there are multiple UIO devices, the number may differ;
- apps should scan `/sys/class/uio/uio*/name` for `my_module` instead
- of hard-coding `/dev/uio0`.

- Keep these three things in sync:

- `NUM_REGS` in `my_module.vhd` (9).
- `xlnx,num-regs` in `my_module.dtso` (9).
- `DEFAULT_REG_COUNT` in `mpsoc/ps/python/example_vhdl_module.py` (9)
- and `kDefaultRegCount` in the C++ apps (9) are fallbacks
- when the property is missing.

- Userspace still reads `xlnx,num-regs` from the device tree
- (or uses the fallback) to know how many registers to display/test;
- the base address and the mmap itself come from the UIO device selected
- by the kernel driver.

## 4. Keep the existing tests/webserver aware of the counter

- The scratch-register tests write a pattern
- and immediately expect the same value back.
- A running counter never returns the same value twice,
- so update these existing files
- to special-case index 8 (details and code are in A.5-A.10):

- `mpsoc/ps/python/example_vhdl_module.py`:
- `COUNTER_INDEX = 8`, register names (`ID`, `REGn`, `COUNTER`),
- `my_module` / `xlnx,my-module` discovery names,
- the simulated backend increments on reads,
- and `selftest_counter()` loads a value and checks it increments.
- `mpsoc/ps/common/apps/mpsoc-hello/mpsoc-hello.cpp`:
- `my_module` / `xlnx,my-module` discovery names,
- skips index 8 in the scratch-register pattern loop,
- and adds a counter load/increment check.
- `mpsoc/ps/python/mpsoc_webserver.py`: labels index 8 as `COUNTER`
- and skips the exact readback check when loading the counter,
- because the counter keeps incrementing between the write and the readback.

- If you add another free-running or special register, update these same places
- so the tests do not treat it as a plain scratch register.

## 5. Add a small C++ app that uses the counter

- Create the new app at `mpsoc/ps/common/apps/mpsoc-counter/mpsoc-counter.cpp`
- (complete source is in A.11).
- It does four things:

1. Scans `/sys/class/uio/uio*/name` for the entry named `my_module` (created from the `linux,uio-name` device-tree property). It also reads the device-tree node for `xlnx,num-regs` and display/debug base information.
2. Opens the matching `/dev/uioN` and `mmap()`s map 0 (the AXI-Lite register region claimed by the kernel driver).
3. Writes a value to register index 8 to load the counter.
4. Reads index 8 in a `for` loop and prints hex and decimal values.

- The core access pattern is still a volatile pointer to the mapped registers,
- but now the mapping comes from the UIO device node:

```cpp
int fd = open("/dev/uio0", O_RDWR | O_SYNC);
volatile uint32_t* regs =
    reinterpret_cast<volatile uint32_t*>(
        mmap(nullptr, size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0));

uint32_t magic = regs[0];          // ID register
regs[8] = load_value;              // load counter
uint32_t value = regs[8];          // read current counter
```

- `mmap()` offset 0 on a UIO device maps `map0`,
- which starts at the region base (here `0x80020000`).
- You do not add the physical base address in your pointer arithmetic.
- `volatile` tells the C++ compiler
- that the hardware can change the value without the program writing it,
- so it must perform the read on every access.
- The `std::atomic_thread_fence` calls make the read/write order explicit
- for the compiler and CPU memory model.

- For bring-up or an old image without UIO enabled,
- the app falls back to `/dev/mem` and prints a warning;
- pass `--devmem` to force that fallback explicitly.
- The production path taught here is the UIO device.

- Run it on the board with:

```text
mpsoc-counter --load 0x1000 --iterations 5 --delay-ms 100
```

- Options:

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
- Change the default loop length or delay by editing `kDefaultIterations`
- and `kDefaultDelayMs`.
- Read a different register
- by changing `kCounterIndex` (and keeping the VHDL and device tree in sync).
- Add more output or calculations in the loop in `main()`;
- the hardware access is just `map.read(index)` and `map.write(index, value)`.

## 6. Package the app in Yocto

- Create the recipe at
- `mpsoc/ps/common/meta-mpsoc/recipes-apps/mpsoc-counter/mpsoc-counter_1.0.bb`
- (also listed in A.12), and create the host helper `counter.sh` plus the
- shell wiring in A.13/A.14.
- It compiles `mpsoc-counter.cpp` with the Yocto C++ compiler
- and installs `/usr/bin/mpsoc-counter`,
- following the same pattern as `mpsoc-hello`:

```bitbake
SUMMARY = "MPSOC PL/PS counter register example application"
DESCRIPTION = "Small C++ application that locates the my_module AXI-Lite register block via the Linux device tree, loads the 32-bit counter register, and prints counter reads in a loop."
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

- Update `mpsoc/ps/common/conf/mpsoc-common.conf.in` to add `mpsoc-counter`,
- `mpsoc-uio`, and `kernel-module-uio-pdrv-genirq` to `IMAGE_INSTALL:append`,
- and autoload `uio_pdrv_genirq` in `KERNEL_MODULE_AUTOLOAD`.
- The `mpsoc-uio` recipe only installs the modprobe option file that tells the
- generic UIO driver to bind nodes with `compatible = "generic-uio"`.
- When you add a new app of your own, copy the recipe directory,
- change the name and source file, and add the package to `IMAGE_INSTALL`.

## 7. Build and verify on the board

- The normal development loop uses network boot
- so you do not need to reflash the SD card for every PL/software change
- (see [Boot options](../boot.md) for the full boot-mode guide).

```bash
source setupProj.sh
mpsoc_status kr260
```

- If the board is not already set up for network boot:

```bash
export MPSOC_HOST_TFTP_IP=<your-host-ip>
mpsoc_pxe_server kr260
mpsoc_boot kr260 netboot /dev/sdX     # seed card once; use your SD device
```

- For a new PL design + new device tree + new C++ app:

```bash
mpsoc_pl kr260              # rebuild XSA and PL bitstream
mpsoc_configure kr260       # refresh Yocto config (includes new package list)
mpsoc_yocto_build kr260     # rebuild image, DTB, boot scripts, publish artifacts
```

- If you also changed the QSPI boot firmware inputs
- (FSBL/PMUFW/U-Boot or you want an offline SD-only deployment),
- also stage QSPI:

```bash
mpsoc_bootbin kr260
mpsoc_boot kr260 qspi /media/$USER/boot
```

- Power-cycle the board.
- With network boot, it fetches new `system.bit`, `Image`, and `system.dtb`
- from TFTP and mounts the new rootfs from NFS.
- Then from the host:

```bash
mpsoc_counter kr260 --load 0x1000 --iterations 5
```

- `mpsoc_counter` SSHes to the board and runs `mpsoc-counter` there.
- Expected output looks like:

```text
>>> mpsoc-counter
    base=0x80020000 count=9
    device tree node: /proc/device-tree/pl-bus/my_module@80020000
    backend: UIO /dev/uio0
    loaded counter with 0x00001000
    read[0] = 0x00001003 (4099)
    read[1] = 0x000a7a2f (686639)
    read[2] = 0x0014e45b (1369179)
    ...
RESULT: PASS
```

- The exact values depend on how many PL clocks passed between the load
- and each read. With `--delay-ms 100` and a 100 MHz clock you should see the
- value increase by roughly 10,000,000 between reads.

- Also verify the rest of the PL software still works:

```bash
mpsoc_hello kr260
mpsoc_webserver_test kr260
```

- `mpsoc_hello` runs the original AXI-Lite scratch-register test plus the
- counter check; `mpsoc_webserver_test` runs the Python write/read/verify test.

## 8. Debug the counter from the webserver

- The GUI now has a **Counter register** section
- at the top (in addition to the full register table).
- Open it from the host:

```bash
mpsoc_webserver kr260 --open
# or browse to http://<board-ip>:8080/
```

- The GUI uses the same UIO device for reads and writes.
- The Source card shows the backend, e.g. `uio:/dev/uio0 (device-tree:...)`.
- `/dev/mem` is only the `--devmem` debug fallback.

- In the Counter register section:

- **Current value** shows the latest counter read in hex and decimal.
- **Load value** lets you type a new 32-bit value
- and click **Load counter** (or press Enter).
- The board writes index 8 over AXI-Lite.
- **Read once** refreshes immediately;
- enable **Auto refresh** in the Registers panel to poll every second.
- The message line confirms the loaded value and the first readback.

- You can also use the JSON API directly:

```bash
# read all registers (counter is the entry with "kind": "counter")
curl http://<board-ip>:8080/api/registers

# load the counter with 0x1000
curl -X POST -H 'Content-Type: application/json' \
  -d '{"value":"0x1000"}' \
  http://<board-ip>:8080/api/registers/8
```

- On the board itself, the same test is available as:

```bash
test-example-vhdl-module
```

## 9. Common problems

- **`FAIL: device tree reports 8 registers; ... expected xlnx,num-regs >= 9`**:
- the DTB still has the old overlay.
- Check `xlnx,num-regs = <9>` in `my_module.dtso`,
- run `mpsoc_yocto_build kr260`, and make sure the board booted the new
- `system.dtb` (power-cycle with netboot, or reflash/update the SD card).
- **Magic mismatch / `SError` / hang when probing PL**:
- the running bitstream and device tree do not match.
- Rebuild PL and Yocto from the same XSA:
- `mpsoc_pl kr260` then `mpsoc_yocto_build kr260`;
- rebuild/stage QSPI if you changed boot firmware inputs.
- **Counter does not increment**:
- check the RTL actually has the `counter <= counter + 1` assignment
- and `NUM_REGS = 9`, then confirm the new bitstream is loaded
- (`system.bit` in the boot partition or TFTP directory) and matches the DTB.
- **Counter only changes when you write it**:
- you are reading scratch register index 7
- or the DTB reports fewer than 9 registers;
- verify the counter is at offset `0x20` (index 8).
- **`backend: /dev/mem (UIO device not found)`**:
- the image or DTB does not have UIO configured yet.
- Re-run `mpsoc_configure kr260` and `mpsoc_yocto_build kr260`
- so the rebuild includes `mpsoc-uio`, `kernel-module-uio-pdrv-genirq`,
- and the overlay's `generic-uio` compatible;
- then power-cycle with the new DTB/kernel/rootfs.
- Check on the board: `ls /sys/class/uio`, `cat /sys/class/uio/uio*/name`,
- `ls -l /dev/uio*`, and `modprobe uio_pdrv_genirq of_id=generic-uio`.
- If UIO fails on an old image,
- the app still falls back to `/dev/mem` as a temporary debug path.
- **UIO device permission denied**: `/dev/uioN` is normally root-owned.
- Run the apps/webserver as root
- or add a udev rule granting the development user access.
- The image's webserver service already runs as root.
- **`/dev/mem` permission denied**:
- only relevant when using the `--devmem` fallback; run as root.
- **`register base must be page aligned`**:
- only relevant to the `/dev/mem` fallback;
- the UIO mapping starts at the kernel's page-aligned map 0 base,
- and the KR260 block at `0x80020000` is aligned.

## 10. Next steps

- Add another register following the same four-step recipe:
- VHDL write/read logic, `NUM_REGS` and overlay update,
- software register metadata, and a small loop in `mpsoc-counter.cpp`.
- Change the counter to count events from your own PL logic instead
- of every clock (for example an enable input or a pulse from another module).
- Explore [DMA tests](../apps_dma.md) for high-bandwidth PL/PS transfers
- and [Apps](../apps.md) for the webserver and test helpers.

## Appendix A. Detailed source change checklist

- This appendix lists every source change required to complete the tutorial
- from the pre-tutorial baseline.
- Work through the steps above and use this checklist to verify each file.
- For reference, the original completed tutorial changes are preserved in git
- history as commits `62be409` (modified files) and `da2e4e3` (new files),
- so you can compare your work with `git diff` or `git show`.

### A.0 Copy and rename the example module to `my_module`

- Start with the copy/rename commands from section 1.1:

```bash
cd mpsoc/pl/modules
cp -r example_vhdl_module my_module
mv my_module/src/example_vhdl_module.vhd my_module/src/my_module.vhd
mv my_module/dts/example_vhdl_module.dtso my_module/dts/my_module.dtso
mv my_module/sim/tb_example_vhdl_module.vhd my_module/sim/tb_my_module.vhd
```

- Then rename the copied module identifiers and build references:

- In `my_module/src/my_module.vhd`:
- `example_vhdl_module` -> `my_module` for the entity and architecture names.
- In `my_module/dts/my_module.dtso`:
- node `example_vhdl_module@80020000` -> `my_module@80020000`,
- compatible `xlnx,example-vhdl-module-1.0` -> `xlnx,my-module-1.0`,
- `linux,uio-name` -> `"my_module"`, and update header comments.
- In `my_module/sim/tb_my_module.vhd`:
- entity `tb_example_vhdl_module` -> `tb_my_module`,
- dut instance `entity work.my_module`.
- In `my_module/sim/run_ghdl.sh`: RTL `src/my_module.vhd`,
- TB `tb_my_module.vhd`, entities `tb_my_module`, VCD `tb_my_module.vcd`.
- In `mpsoc/pl/kr260/scripts/syn_par.tcl`:
- RTL path `$pl_modules_dir/my_module/src/my_module.vhd`;
- change the block-design cell reference to `-reference my_module`
- (keeping the existing instance name `example_vhdl_module_0` is fine).
- In `mpsoc/ps/common/meta-mpsoc/recipes-bsp/device-tree/device-tree.bbappend`:
- `FILESEXTRAPATHS:prepend` ->
- `${THISDIR}/../../../../../pl/modules/my_module/dts:`,
- `EXTRA_DT_FILES += "my_module.dtso"`,
- and overlay path `my_module.dtbo` (also in the warning message).
- In `mpsoc/ps/python/example_vhdl_module.py`:
- add `"my_module"` to `NODE_NAME_PREFIXES`
- and `"xlnx,my-module"` to `COMPATIBLE_PREFIXES` (plus `UIO_NAMES` in A.5).
- In `mpsoc-hello.cpp` and `mpsoc-counter.cpp`:
- add `"my_module"` / `"xlnx,my-module"` to their discovery prefix arrays.

### A.1 Modify `mpsoc/pl/modules/my_module/src/my_module.vhd`

- In the architecture declarations:

- Change `NUM_REGS` from `8` to `9`
- and add `constant REG_COUNTER_INDEX : integer := 8;`.
- Add `signal counter : unsigned(31 downto 0) := (others => '0');`.

- In `p_axi_lite`:

- In the reset branch (`s_axi_aresetn = '0'`),
- add `counter <= (others => '0');`.
- At the beginning of the `else` branch, before the AXI-Lite handshake code,
- add `counter <= counter + 1;` so the counter runs every `s_axi_aclk` edge.
- In the write commit branch
- (`aw_done = '1' and w_done = '1' and bvalid_q = '0'`),
- split the existing `if wstrb_q(...)` scratch-register writes:

```vhdl
if aw_index_v = REG_COUNTER_INDEX then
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
    -- keep the original regs(aw_index_v)(...) writes here
end if;
```

- In the read branch (`s_axi_arvalid = '1' and rvalid_q = '0'`),
- read the counter before the scratch-register `regs(ar_index_v)` read:

```vhdl
if ar_index_v = REG_COUNTER_INDEX then
    rdata_q <= std_logic_vector(counter);
elsif ar_index_v < NUM_REGS then
    rdata_q <= regs(ar_index_v);
else
    rdata_q <= x"DEADBEEF";
end if;
```

### A.2 Modify `mpsoc/pl/modules/my_module/dts/my_module.dtso`

- Change the node to the final version shown in section 3 above.
- The important property changes are:

- Add the second compatible string `"generic-uio"`:
- `compatible = "xlnx,my-module-1.0", "generic-uio";`
- Change `xlnx,num-regs` from `<8>` to `<9>`.
- Add `linux,uio-name = "my_module";`.
- Update the comment's register map to include `0x20 COUNTER`.

### A.3 Create the UIO config recipe

- Create the UIO config file at:

```text
mpsoc/ps/common/meta-mpsoc/recipes-kernel/mpsoc-uio/files/uio_pdrv_genirq.conf
```

- with contents:

```text
options uio_pdrv_genirq of_id=generic-uio
```

- Create `mpsoc/ps/common/meta-mpsoc/recipes-kernel/mpsoc-uio/mpsoc-uio_1.0.bb`:

```bitbake
SUMMARY = "UIO configuration for my_module"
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

### A.4 Modify `mpsoc/ps/common/conf/mpsoc-common.conf.in`

- Update these two lines:

```bitbake
IMAGE_INSTALL:append = " python3 python3-pip devmem2 nfs-utils mtd-utils mpsoc-hello mpsoc-counter mpsoc-dma mpsoc-uio kernel-module-uio-pdrv-genirq mpsoc-webserver avahi-daemon avahi-utils"
KERNEL_MODULE_AUTOLOAD += "mpsoc_dma uio_pdrv_genirq"
```

- The additions are `mpsoc-counter`, `mpsoc-uio`,
- `kernel-module-uio-pdrv-genirq`, and `uio_pdrv_genirq`.

### A.5 Modify `mpsoc/ps/python/example_vhdl_module.py`

- Make these changes:

1. Constants and helpers:

```python
DEFAULT_REG_COUNT = 9
DEFAULT_DT_ROOT = "/proc/device-tree"
DEFAULT_UIO_SYSFS = "/sys/class/uio"
DEFAULT_DEV_ROOT = "/dev"
MAGIC = 0x4D50534F
COUNTER_INDEX = 8
UIO_NAMES = (
    "my_module",
    "example_vhdl_module",
    "mpsoc_axi_regs",
)
```

- Also add `"my_module"` to `NODE_NAME_PREFIXES`
- and `"xlnx,my-module"` to `COMPATIBLE_PREFIXES` (keeping the existing entries)
- so device-tree discovery finds the copied module node.

- Add `register_name(index)` returning `"ID"` for 0,
- `"COUNTER"` for `COUNTER_INDEX`, otherwise `f"REG{index}"`,
- and `register_kind(index)` returning `"id"`, `"counter"`, or `"register"`.

2. Add UIO discovery and mapping backend:

```python
@dataclass(frozen=True)
class UioDevice:
    name: str
    path: Path
    map_size: int | None = None


def _read_uio_map_size(entry: Path) -> int | None:
    try:
        text = (entry / "maps" / "map0" / "size").read_text().strip()
    except OSError:
        return None
    try:
        value = int(text, 0)
    except ValueError:
        return None
    return value if value > 0 else None


def find_uio_device(
    sysfs_root: str | os.PathLike[str] = DEFAULT_UIO_SYSFS,
    dev_root: str | os.PathLike[str] = DEFAULT_DEV_ROOT,
) -> UioDevice | None:
    root = Path(sysfs_root)
    if not root.is_dir():
        return None
    for entry in sorted(root.glob("uio*")):
        try:
            name = (entry / "name").read_text().strip()
        except OSError:
            continue
        if not any(name == prefix or name.startswith(prefix) for prefix in UIO_NAMES):
            continue
        dev_path = Path(dev_root) / entry.name
        if not dev_path.exists():
            continue
        return UioDevice(name=name, path=dev_path, map_size=_read_uio_map_size(entry))
    return None


class UioBackend:
    """mmap a UIO device (/dev/uioN) map0 for register access."""

    def __init__(self, dev_path: str | os.PathLike[str], size: int = 0x1000):
        self.dev_path = Path(dev_path)
        self.name = f"uio:{self.dev_path}"
        self.size = size
        self._fd: int | None = None
        self._map: mmap.mmap | None = None

        page_size = os.sysconf("SC_PAGE_SIZE")
        map_size = max(size, page_size)
        try:
            self._fd = os.open(str(self.dev_path), os.O_RDWR | os.O_SYNC)
            self._map = mmap.mmap(
                self._fd,
                map_size,
                flags=mmap.MAP_SHARED,
                prot=mmap.PROT_READ | mmap.PROT_WRITE,
                offset=0,
            )
        except OSError as exc:
            if self._fd is not None:
                os.close(self._fd)
                self._fd = None
            raise RegisterError(
                f"cannot map UIO device {self.dev_path}: {exc}"
            ) from exc

    def _check_offset(self, index: int) -> int:
        offset = index * 4
        if offset < 0 or offset + 4 > self.size:
            raise RegisterError(f"register index {index} is out of range")
        return offset

    def read(self, index: int) -> int:
        assert self._map is not None
        offset = self._check_offset(index)
        return struct.unpack_from("<I", self._map, offset)[0]

    def write(self, index: int, value: int) -> None:
        assert self._map is not None
        offset = self._check_offset(index)
        struct.pack_into("<I", self._map, offset, value & 0xFFFFFFFF)

    def close(self) -> None:
        if self._map is not None:
            self._map.close()
            self._map = None
        if self._fd is not None:
            os.close(self._fd)
            self._fd = None

    def __enter__(self) -> "UioBackend":
        return self

    def __exit__(self, *_exc: object) -> None:
        self.close()
```

- Add `self.name = "devmem"` to `DevMemBackend.__init__`
- and `self.name = "simulated"` to `SimulatedBackend.__init__`.
- Add `self.backend_name = getattr(backend, "name", type(backend).__name__)`
- to `RegisterBank.__init__`.

3. Model the counter in `SimulatedBackend`:

```python
def __init__(self, count: int = DEFAULT_REG_COUNT):
    if count < 1:
        raise RegisterError("register count must be at least 1")
    self.name = "simulated"
    self._regs = [0] * count
    self._regs[0] = MAGIC
    self._counter = 0

def read(self, index: int) -> int:
    if not 0 <= index < len(self._regs):
        raise RegisterError(f"register index {index} is out of range")
    if index == COUNTER_INDEX:
        value = self._counter & 0xFFFFFFFF
        self._counter = (self._counter + 1) & 0xFFFFFFFF
        return value
    return self._regs[index]

def write(self, index: int, value: int) -> None:
    if not 0 <= index < len(self._regs):
        raise RegisterError(f"register index {index} is out of range")
    if index == 0:
        return
    if index == COUNTER_INDEX:
        self._counter = value & 0xFFFFFFFF
        return
    self._regs[index] = value & 0xFFFFFFFF
```

4. Update `make_register_bank` with UIO options. Its signature becomes:

```python
def make_register_bank(
    *,
    base_override: int | None = None,
    dt_root: str | os.PathLike[str] = DEFAULT_DT_ROOT,
    count: int | None = None,
    simulate: bool = False,
    use_uio: bool = True,
    uio_device: str | os.PathLike[str] | None = None,
    uio_sysfs: str | os.PathLike[str] = DEFAULT_UIO_SYSFS,
    dev_root: str | os.PathLike[str] = DEFAULT_DEV_ROOT,
) -> tuple[RegisterBank, DeviceTreeRegisterBlock]:
```

- After `discover_register_block(...)`, add the UIO selection and fallback:

```python
if use_uio:
    uio: UioDevice | None = None
    if uio_device is not None:
        path = Path(uio_device)
        if not path.exists():
            raise RegisterError(f"UIO device not found: {path}")
        uio = UioDevice(name=path.name, path=path)
    else:
        uio = find_uio_device(uio_sysfs, dev_root)
    if uio is not None:
        size = max(uio.map_size or 0, info.size)
        backend = UioBackend(uio.path, size)
        return RegisterBank(backend, info.base, info.count), info

backend = DevMemBackend(info.base, info.size)
return RegisterBank(backend, info.base, info.count), info
```

5. Update `selftest` to skip/restore the counter and call a new `selftest_counter`:

```python
saved: dict[int, int] = {}
for index in range(1, bank.count):
    if index != COUNTER_INDEX:
        saved[index] = bank.read(index)
counter_saved = (
    bank.read(COUNTER_INDEX) if bank.count > COUNTER_INDEX else None
)
...
for index in range(1, bank.count):
    if index == COUNTER_INDEX:
        continue
    ...
if bank.count > COUNTER_INDEX:
    failures.extend(selftest_counter(bank))
...
# in finally, after restoring saved scratch registers:
if counter_saved is not None:
    try:
        bank.write(COUNTER_INDEX, counter_saved)
    except RegisterError as exc:
        failures.append(f"restore counter failed: {exc}")
```

```python
def selftest_counter(bank: RegisterBank, load_value: int = 0x10000000) -> list[str]:
    """Load the counter and verify it reads back near the load value and increments."""
    failures: list[str] = []
    bank.write(COUNTER_INDEX, load_value)
    first = bank.read(COUNTER_INDEX)
    second = bank.read(COUNTER_INDEX)
    delta = (first - load_value) & 0xFFFFFFFF
    step = (second - first) & 0xFFFFFFFF
    if delta > 0x80000000:
        failures.append(
            f"counter: loaded {format_hex(load_value)}, read {format_hex(first)}"
        )
    if step == 0 or step > 0x80000000:
        failures.append(
            f"counter not incrementing: {format_hex(first)} -> {format_hex(second)}"
        )
    return failures
```

### A.6 Modify `mpsoc/ps/python/test_example_vhdl_module.py`

- Add `--uio-dev` and `--devmem` arguments, pass them to `make_register_bank`:

```python
parser.add_argument(
    "--uio-dev",
    default=None,
    help="explicit UIO device path (e.g. /dev/uio0); default: find by name",
)
parser.add_argument(
    "--devmem",
    action="store_true",
    help="use /dev/mem instead of the UIO device (debug fallback)",
)
...
bank, info = make_register_bank(
    base_override=args.base,
    dt_root=args.device_tree,
    count=args.count,
    simulate=args.simulate,
    use_uio=not args.devmem,
    uio_device=args.uio_dev,
)
```

- Change the help for `--simulate` to say "instead of hardware",
- print `backend={bank.backend_name}` in the status line,
- and update the final pass message to:

```python
print(f"PASS: AXI-Lite register block verified ({bank.count} registers, including counter)")
```

### A.7 Modify `mpsoc/ps/python/mpsoc_webserver.py`

- Import `COUNTER_INDEX`, `register_kind`,
- and `register_name` from `example_vhdl_module`.
- In `register_json`, use `"name": register_name(index)`
- and add `"kind": register_kind(index)`.
- In `info_json`, add `"counter_index": COUNTER_INDEX`.
- In `_handle_write`, skip the exact readback mismatch error for the counter
- and return:

```python
if index == COUNTER_INDEX:
    self._send_json(
        HTTPStatus.OK,
        {
            "ok": True,
            "loaded": value,
            "loaded_hex": format_hex(value),
            "register": payload,
        },
    )
    return
```

- Add `use_uio: bool = True`
- and `uio_device: str | os.PathLike[str] | None = None` parameters
- to `make_server`, pass them to `make_register_bank`, and build `source` as:

```python
if simulate:
    source = "simulated"
else:
    dt_source = (
        f"device-tree:{info.node_path}" if info.node_path is not None else "override"
    )
    source = f"{bank.backend_name} ({dt_source})"
```

- Add CLI flags `--uio-dev` and `--devmem`, update `--simulate` help
- to "use an in-memory register block instead of hardware",
- and pass `use_uio=not args.devmem, uio_device=args.uio_dev` to `make_server`.

### A.8 Modify the webserver GUI files

- `mpsoc/ps/python/static/index.html`:
- add the Counter section between the `info-grid` section
- and the Registers panel:

```html
    <section class="panel counter-panel" aria-label="Counter register debug section">
      <div class="toolbar">
        <div>
          <h2>Counter register</h2>
          <p class="hint">Free-running 32-bit counter (offset 0x20). Load a new starting value and poll it to verify the PL clock is running.</p>
        </div>
        <div class="toolbar-actions">
          <button class="btn secondary" id="counter-read-button" type="button">Read once</button>
        </div>
      </div>
      <div class="info-grid">
        <div class="info-card">
          <span class="label">Address</span>
          <span class="value" id="counter-address">-</span>
        </div>
        <div class="info-card">
          <span class="label">Current value</span>
          <span class="value" id="counter-value">-</span>
        </div>
        <div class="info-card">
          <span class="label">Decimal</span>
          <span class="value small" id="counter-decimal">-</span>
        </div>
      </div>
      <div class="counter-load-row">
        <label for="counter-load">Load value</label>
        <input type="text" id="counter-load" value="0x00001000" spellcheck="false">
        <button class="btn" id="counter-load-button" type="button">Load counter</button>
      </div>
      <div class="message-area" id="counter-message" role="status" aria-live="polite"></div>
    </section>
```

- `mpsoc/ps/python/static/style.css`: add:

```css
.counter-panel {
  margin-bottom: 1.25rem;
}

.counter-load-row {
  display: flex;
  align-items: center;
  gap: 0.7rem;
  flex-wrap: wrap;
  color: var(--muted);
  font-size: 0.85rem;
}
```

- `mpsoc/ps/python/static/app.js`:

- Add the counter element references to `els`: `counterAddress`, `counterValue`,
- `counterDecimal`, `counterLoad`, `counterLoadButton`, `counterReadButton`,
- `counterMessage`, and add `let counterRegister = null;`.
- Add `setCounterMessage(text, kind)` and `updateCounter(payload)`.
- The latter finds the register
- with `item.kind === "counter"` (or index matching `payload.counter_index`)
- and updates the address, hex value, and decimal text;
- if missing it resets them to `-`.
- Call `updateCounter(payload)` inside `refresh()` after `renderRegisters`.
- Add `loadCounter()` which parses the input with `parseValue`,
- POSTs to `/api/registers/<counterRegister.index>`, updates `counterRegister`,
- calls `updateRow(reg)`, updates the counter display cells,
- and reports `"COUNTER loaded ...; read back ..."` in the counter message area.
- At the bottom, register listeners:

```javascript
els.counterLoadButton.addEventListener("click", loadCounter);
els.counterReadButton.addEventListener("click", refresh);
els.counterLoad.addEventListener("keydown", (event) => {
  if (event.key === "Enter") {
    loadCounter();
  }
});
```

### A.9 Modify `mpsoc/ps/python/tests/test_webserver.py`

- Import `UioBackend` and `find_uio_device`.
- Add `test_find_uio_device`:
- create a temporary `sys/uio/uio0` with `name` = `my_module\n`
- and `maps/map0/size` = `0x10000\n`, create an empty temp `dev/uio0`,
- and assert `find_uio_device` returns the device, path, and map size.
- Add `test_uio_backend_mmap`:
- create a temporary 8192-byte file, open it with `UioBackend(path, 0x1000)`,
- write/read register index 1, and close it.
- In `test_serves_gui_assets`, assert `b"Counter register"` is in the page.
- In `test_info_and_register_listing`,
- assert register 8 has `name == "COUNTER"`, `kind == "counter"`,
- `writable == True`, and `info["counter_index"] == 8`.
- Add `test_counter_load_and_increment`:
- POST `{"value": "0x1000"}` to `/api/registers/8`,
- assert `loaded_hex == "0x00001000"`, save the returned readback value,
- then GET `/api/registers` and assert register 8 increased.
- Update the out-of-range write test from index `8`
- to index `9` (since 8 is now a valid counter register).

### A.10 Modify `mpsoc/ps/common/apps/mpsoc-hello/mpsoc-hello.cpp`

- Add `"my_module"` to `kNodeNamePrefixes`
- and `"xlnx,my-module"` to `kCompatiblePrefixes`.
- Change `kDefaultRegCount` from `8` to `9`
- and add `constexpr uint32_t kCounterIndex = 8;`.
- Add the same `trim_text`, `read_text_file`, and `find_uio_device` helpers
- from A.5/A.11.
- The C++ helpers scan `/sys/class/uio/uio*/name` for a matching name.
- They check `/dev/uioN` exists and read
- `/sys/class/uio/uioN/maps/map0/size`.
- Replace `AxiLiteMap::open`
- with `open_uio(dev_path, size, error)` (opens the UIO node and mmaps offset 0)
- and `open_devmem(base, size, error)` (original `/dev/mem` mapping).
- Change `test_axi_lite` to take `bool use_devmem`.
- If not forced and `find_uio_device` succeeds,
- print `backend: UIO <path>` and use `open_uio`;
- otherwise print `backend: /dev/mem (forced|UIO device not found)`
- and use `open_devmem`.
- Skip `index == kCounterIndex` in the scratch-register pattern loop.
- After that loop, if `reg_count > kCounterIndex`, load `0x10000000`,
- read the counter twice with `std::atomic_thread_fence` barriers, and verify:
- `first - load <= 0x80000000`
- and `second - first` is neither 0 nor greater than `0x80000000`.
- Print the loaded/first/second values.
- Add `--devmem` to usage and argument parsing (`bool force_devmem = false;`),
- and pass it to `test_axi_lite`.
- Update the `--reg-count` help default to 9.

### A.11 Create `mpsoc/ps/common/apps/mpsoc-counter/mpsoc-counter.cpp`

- Create the directory and file with the following complete source:

```cpp
#include <algorithm>
#include <atomic>
#include <cerrno>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <dirent.h>
#include <fcntl.h>
#include <iostream>
#include <string>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>
#include <vector>

namespace {

constexpr const char* kDefaultDtRoot = "/proc/device-tree";
constexpr uint32_t kDefaultRegCount = 9;
constexpr uint32_t kRegMagic = 0x4D50534Fu;
constexpr uint32_t kCounterIndex = 8;
constexpr uint32_t kDefaultLoad = 0x00001000u;
constexpr uint32_t kDefaultIterations = 10;
constexpr uint32_t kDefaultDelayMs = 100;

constexpr const char* kNodeNamePrefixes[] = {
    "my_module",
    "example_vhdl_module",
    "mpsoc_axi_regs",
};
constexpr const char* kCompatiblePrefixes[] = {
    "xlnx,my-module",
    "xlnx,example-vhdl-module",
    "xlnx,mpsoc-axi-regs",
};

bool parse_u64(const std::string& text, uint64_t& value)
{
    errno = 0;
    char* end = nullptr;
    unsigned long long parsed = std::strtoull(text.c_str(), &end, 0);
    if (errno != 0 || end == text.c_str() || *end != '\0') {
        return false;
    }
    value = static_cast<uint64_t>(parsed);
    return true;
}

bool starts_with(const std::string& value, const char* prefix)
{
    return value.compare(0, std::strlen(prefix), prefix) == 0;
}

bool read_binary_file(const std::string& path, std::vector<uint8_t>& data)
{
    int fd = ::open(path.c_str(), O_RDONLY);
    if (fd < 0) {
        return false;
    }
    data.clear();
    uint8_t buffer[4096];
    for (;;) {
        ssize_t n = ::read(fd, buffer, sizeof(buffer));
        if (n < 0) {
            if (errno == EINTR) {
                continue;
            }
            ::close(fd);
            return false;
        }
        if (n == 0) {
            break;
        }
        data.insert(data.end(), buffer, buffer + n);
    }
    ::close(fd);
    return true;
}

uint32_t read_be32(const std::vector<uint8_t>& data, size_t offset)
{
    return (static_cast<uint32_t>(data[offset]) << 24) |
           (static_cast<uint32_t>(data[offset + 1]) << 16) |
           (static_cast<uint32_t>(data[offset + 2]) << 8) |
           static_cast<uint32_t>(data[offset + 3]);
}

bool read_cell_property(const std::string& path, uint32_t& value)
{
    std::vector<uint8_t> data;
    if (!read_binary_file(path, data) || data.size() < 4) {
        return false;
    }
    value = read_be32(data, 0);
    return true;
}

std::string trim_text(std::string text)
{
    size_t start = 0;
    while (start < text.size() &&
           (text[start] == ' ' || text[start] == '\t' ||
            text[start] == '\r' || text[start] == '\n')) {
        ++start;
    }
    size_t end = text.size();
    while (end > start &&
           (text[end - 1] == ' ' || text[end - 1] == '\t' ||
            text[end - 1] == '\r' || text[end - 1] == '\n')) {
        --end;
    }
    return text.substr(start, end - start);
}

bool read_text_file(const std::string& path, std::string& text)
{
    std::vector<uint8_t> data;
    if (!read_binary_file(path, data)) {
        return false;
    }
    text.assign(reinterpret_cast<const char*>(data.data()), data.size());
    return true;
}

bool find_uio_device(std::string& dev_path, size_t& map_size)
{
    const char* kSysfsRoot = "/sys/class/uio";
    DIR* dir = ::opendir(kSysfsRoot);
    if (dir == nullptr) {
        return false;
    }
    std::vector<std::string> entries;
    while (struct dirent* entry = ::readdir(dir)) {
        std::string name = entry->d_name;
        if (name.rfind("uio", 0) == 0) {
            entries.push_back(name);
        }
    }
    ::closedir(dir);
    std::sort(entries.begin(), entries.end());

    for (const std::string& entry : entries) {
        std::string sysfs = std::string(kSysfsRoot) + "/" + entry;
        std::string name;
        if (!read_text_file(sysfs + "/name", name)) {
            continue;
        }
        name = trim_text(name);
        bool matches = false;
        for (const char* prefix : kNodeNamePrefixes) {
            if (name == prefix || name.compare(0, std::strlen(prefix), prefix) == 0) {
                matches = true;
                break;
            }
        }
        if (!matches) {
            continue;
        }
        std::string candidate = "/dev/" + entry;
        struct stat st {};
        if (::stat(candidate.c_str(), &st) != 0) {
            continue;
        }
        dev_path = candidate;
        map_size = 0;
        std::string size_text;
        if (read_text_file(sysfs + "/maps/map0/size", size_text)) {
            map_size = static_cast<size_t>(std::strtoull(size_text.c_str(), nullptr, 0));
        }
        return true;
    }
    return false;
}

bool node_matches(const std::string& node_path, const std::string& name)
{
    std::string base = name.substr(0, name.find('@'));
    for (const char* prefix : kNodeNamePrefixes) {
        if (base == prefix) {
            return true;
        }
    }
    std::vector<uint8_t> compatible;
    if (!read_binary_file(node_path + "/compatible", compatible)) {
        return false;
    }
    size_t start = 0;
    while (start < compatible.size()) {
        size_t end = start;
        while (end < compatible.size() && compatible[end] != 0) {
            ++end;
        }
        std::string value(reinterpret_cast<const char*>(compatible.data() + start),
                          end - start);
        for (const char* prefix : kCompatiblePrefixes) {
            if (starts_with(value, prefix)) {
                return true;
            }
        }
        start = end + 1;
    }
    return false;
}

bool find_device_tree_node(const std::string& dir_path, std::string& found)
{
    DIR* dir = ::opendir(dir_path.c_str());
    if (dir == nullptr) {
        return false;
    }
    std::vector<std::string> entries;
    while (struct dirent* entry = ::readdir(dir)) {
        std::string name = entry->d_name;
        if (name == "." || name == "..") {
            continue;
        }
        entries.push_back(name);
    }
    ::closedir(dir);
    std::sort(entries.begin(), entries.end());

    for (const std::string& name : entries) {
        std::string child = dir_path + "/" + name;
        struct stat st {};
        if (::lstat(child.c_str(), &st) != 0 || !S_ISDIR(st.st_mode)) {
            continue;
        }
        if (node_matches(child, name)) {
            found = child;
            return true;
        }
        if (find_device_tree_node(child, found)) {
            return true;
        }
    }
    return false;
}

bool parse_reg_property(const std::string& node_path, uint64_t& base,
                        uint64_t& size)
{
    std::vector<uint8_t> raw;
    if (!read_binary_file(node_path + "/reg", raw) || raw.empty() ||
        raw.size() % 4 != 0) {
        return false;
    }
    std::string parent_path = node_path;
    size_t slash = parent_path.find_last_of('/');
    parent_path = (slash == std::string::npos) ? "." : parent_path.substr(0, slash);

    uint32_t address_cells = 2;
    uint32_t size_cells = 2;
    read_cell_property(parent_path + "/#address-cells", address_cells);
    read_cell_property(parent_path + "/#size-cells", size_cells);
    if (address_cells == 0 || size_cells == 0 ||
        address_cells > 4 || size_cells > 4) {
        return false;
    }
    size_t cells = raw.size() / 4;
    if (cells < static_cast<size_t>(address_cells + size_cells)) {
        return false;
    }
    base = 0;
    for (uint32_t i = 0; i < address_cells; ++i) {
        base = (base << 32) | read_be32(raw, static_cast<size_t>(i) * 4);
    }
    size = 0;
    for (uint32_t i = 0; i < size_cells; ++i) {
        size = (size << 32) |
               read_be32(raw, static_cast<size_t>(address_cells + i) * 4);
    }
    if (size == 0) {
        size = 0x1000;
    }
    return true;
}

struct RegisterBlock {
    uint64_t base = 0;
    uint64_t size = 0x1000;
    uint32_t count = kDefaultRegCount;
    std::string node_path;
};

bool discover_register_block(const std::string& dt_root, RegisterBlock& block)
{
    std::string node_path;
    if (!find_device_tree_node(dt_root, node_path)) {
        std::cerr << "FAIL: my_module node not found under " << dt_root << "\n";
        return false;
    }
    if (!parse_reg_property(node_path, block.base, block.size)) {
        std::cerr << "FAIL: could not parse reg property on " << node_path << "\n";
        return false;
    }
    uint32_t count = 0;
    if (read_cell_property(node_path + "/xlnx,num-regs", count) &&
        count >= 1 && count <= 1024) {
        block.count = count;
    }
    block.node_path = node_path;
    return true;
}

class AxiLiteMap {
public:
    ~AxiLiteMap()
    {
        if (regs_ != nullptr) {
            munmap(const_cast<uint32_t*>(regs_), size_);
        }
        if (fd_ >= 0) {
            close(fd_);
        }
    }

    bool open_uio(const std::string& dev_path, size_t size)
    {
        size_ = size;
        fd_ = ::open(dev_path.c_str(), O_RDWR | O_SYNC);
        if (fd_ < 0) {
            std::cerr << "FAIL: open " << dev_path << ": "
                      << std::strerror(errno) << "\n";
            return false;
        }
        void* mapped = mmap(nullptr, size_, PROT_READ | PROT_WRITE, MAP_SHARED,
                            fd_, 0);
        if (mapped == MAP_FAILED) {
            std::cerr << "FAIL: mmap " << dev_path << ": "
                      << std::strerror(errno) << "\n";
            close(fd_);
            fd_ = -1;
            return false;
        }
        regs_ = reinterpret_cast<volatile uint32_t*>(mapped);
        return true;
    }

    bool open_devmem(uint64_t base, size_t size)
    {
        long page_size = sysconf(_SC_PAGESIZE);
        if (page_size <= 0 || (base % static_cast<uint64_t>(page_size)) != 0) {
            std::cerr << "FAIL: register base must be page aligned\n";
            return false;
        }
        size_ = size;
        fd_ = ::open("/dev/mem", O_RDWR | O_SYNC);
        if (fd_ < 0) {
            std::cerr << "FAIL: open /dev/mem: " << std::strerror(errno) << "\n";
            return false;
        }
        void* mapped = mmap(nullptr, size_, PROT_READ | PROT_WRITE, MAP_SHARED,
                            fd_, static_cast<off_t>(base));
        if (mapped == MAP_FAILED) {
            std::cerr << "FAIL: mmap: " << std::strerror(errno) << "\n";
            close(fd_);
            fd_ = -1;
            return false;
        }
        regs_ = reinterpret_cast<volatile uint32_t*>(mapped);
        return true;
    }

    uint32_t read(uint32_t index) const
    {
        return regs_[index];
    }

    void write(uint32_t index, uint32_t value)
    {
        regs_[index] = value;
    }

private:
    int fd_ = -1;
    volatile uint32_t* regs_ = nullptr;
    size_t size_ = 0;
};

void print_usage(const char* program)
{
    std::cout
        << "Usage: " << program << " [options]\n"
        << "Options:\n"
        << "  --device-tree <dir> Device tree root (default " << kDefaultDtRoot << ")\n"
        << "  --base <addr>       AXI-Lite base override (default: from device tree)\n"
        << "  --load <value>      Value loaded into the counter (default 0x1000)\n"
        << "  --iterations <n>    Number of counter reads to print (default "
        << kDefaultIterations << ")\n"
        << "  --delay-ms <n>      Delay between reads in milliseconds (default "
        << kDefaultDelayMs << ")\n"
        << "  --devmem            Force /dev/mem instead of the UIO device\n"
        << "  --help              Show this help\n";
}

} // namespace

int main(int argc, char** argv)
{
    std::string dt_root = kDefaultDtRoot;
    std::string base_text;
    uint64_t load_value = kDefaultLoad;
    uint64_t iterations = kDefaultIterations;
    uint64_t delay_ms = kDefaultDelayMs;
    bool force_devmem = false;

    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        if (arg == "--help" || arg == "-h") {
            print_usage(argv[0]);
            return 0;
        } else if (arg == "--device-tree" && i + 1 < argc) {
            dt_root = argv[++i];
        } else if (arg == "--base" && i + 1 < argc) {
            base_text = argv[++i];
        } else if (arg == "--load" && i + 1 < argc) {
            if (!parse_u64(argv[++i], load_value) || load_value > 0xFFFFFFFFULL) {
                std::cerr << "FAIL: invalid --load value\n";
                return 2;
            }
        } else if (arg == "--iterations" && i + 1 < argc) {
            if (!parse_u64(argv[++i], iterations) ||
                iterations < 1 || iterations > 1000000) {
                std::cerr << "FAIL: invalid --iterations value\n";
                return 2;
            }
        } else if (arg == "--delay-ms" && i + 1 < argc) {
            if (!parse_u64(argv[++i], delay_ms) || delay_ms > 60000) {
                std::cerr << "FAIL: invalid --delay-ms value\n";
                return 2;
            }
        } else if (arg == "--devmem") {
            force_devmem = true;
        } else {
            std::cerr << "Unknown argument: " << arg << "\n";
            print_usage(argv[0]);
            return 2;
        }
    }

    RegisterBlock block;
    bool have_block = discover_register_block(dt_root, block);
    if (!base_text.empty()) {
        if (!parse_u64(base_text, block.base)) {
            std::cerr << "FAIL: invalid --base value: " << base_text << "\n";
            return 2;
        }
        have_block = true;
    }
    if (!have_block) {
        std::cerr << "FAIL: could not discover the register block from the device tree\n";
        return 1;
    }
    if (block.count <= kCounterIndex) {
        std::cerr << "FAIL: device tree reports " << block.count
                  << " registers; counter register index is " << kCounterIndex
                  << " (expected xlnx,num-regs >= 9)\n";
        return 1;
    }

    std::cout << ">>> mpsoc-counter\n";
    std::cout << "    base=0x" << std::hex << block.base << std::dec
              << " count=" << block.count << "\n";
    if (!block.node_path.empty()) {
        std::cout << "    device tree node: " << block.node_path << "\n";
    }

    AxiLiteMap map;
    std::string uio_path;
    size_t uio_size = 0;
    bool opened = false;
    if (!force_devmem && find_uio_device(uio_path, uio_size)) {
        std::cout << "    backend: UIO " << uio_path << "\n";
        opened = map.open_uio(
            uio_path,
            static_cast<size_t>(std::max<uint64_t>(block.size, uio_size)));
    } else {
        if (!force_devmem) {
            std::cout << "    backend: /dev/mem (UIO device not found)\n";
        } else {
            std::cout << "    backend: /dev/mem (forced)\n";
        }
        opened = map.open_devmem(
            block.base,
            static_cast<size_t>(std::max<uint64_t>(block.size, 0x1000)));
    }
    if (!opened) {
        return 1;
    }

    uint32_t magic = map.read(0);
    if (magic != kRegMagic) {
        std::cerr << "FAIL: register magic 0x" << std::hex << magic
                  << " (expected 0x" << kRegMagic << ")\n" << std::dec;
        return 1;
    }

    map.write(kCounterIndex, static_cast<uint32_t>(load_value));
    std::atomic_thread_fence(std::memory_order_seq_cst);
    std::cout << "    loaded counter with 0x" << std::hex
              << static_cast<uint32_t>(load_value) << std::dec << "\n";

    bool ok = true;
    uint32_t previous = 0;
    for (uint64_t i = 0; i < iterations; ++i) {
        std::atomic_thread_fence(std::memory_order_seq_cst);
        uint32_t value = map.read(kCounterIndex);
        std::atomic_thread_fence(std::memory_order_seq_cst);
        std::cout << "    read[" << i << "] = 0x" << std::hex << value
                  << std::dec << " (" << value << ")\n";
        if (i > 0 && value == previous) {
            std::cerr << "FAIL: counter did not change between reads\n";
            ok = false;
        }
        previous = value;
        if (delay_ms > 0 && i + 1 < iterations) {
            usleep(static_cast<useconds_t>(delay_ms * 1000));
        }
    }

    if (!ok) {
        std::cerr << "RESULT: FAIL\n";
        return 1;
    }
    std::cout << "RESULT: PASS\n";
    return 0;
}
```

### A.12 Create the `mpsoc-counter` Yocto recipe

- Create
- `mpsoc/ps/common/meta-mpsoc/recipes-apps/mpsoc-counter/mpsoc-counter_1.0.bb`
- using the complete recipe in section 6 above.

### A.13 Create `mpsoc/ps/common/scripts/counter.sh`

```bash
mpsoc_counter_run() {
  mpsoc_select_target "${1:-}" || return 1
  mpsoc_require_cmd ssh || return 1
  local target="${MPSOC_TARGET}"
  shift || true
  local remote_cmd="mpsoc-counter"
  local arg quoted
  for arg in "$@"; do
    printf -v quoted '%q' "${arg}"
    remote_cmd="${remote_cmd} ${quoted}"
  done
  local board_addr
  board_addr=$(mpsoc_board_addr)
  mpsoc_log ">>> Running counter example on ${MPSOC_BOARD_USER}@${board_addr}..."
  mpsoc_log "    Remote command: ${remote_cmd}"
  ssh "${MPSOC_BOARD_USER}@${board_addr}" "${remote_cmd}"
}
```

### A.14 Update the host shell helpers

- `setupProj.sh`: add `counter.sh` to the sourced library list:

```bash
for _mpsoc_lib in common.sh pl.sh yocto.sh deploy.sh sdcard.sh qspi.sh boot.sh hello.sh counter.sh webserver.sh main.sh; do
```

- `mpsoc/ps/common/scripts/main.sh`:

- Add the help line:

```text
mpsoc_counter [target] [opts]   Run mpsoc-counter example on the board over SSH
```

- Add the example: `mpsoc_counter kr260 --load 0x1000 --iterations 5`
- Add the alias:
  ```bash
  mpsoc_counter() { mpsoc_counter_run "$@"; }
  ```

- `mpsoc/ps/common/scripts/common.sh`: change the default register count:

```bash
: "${MPSOC_AXI_LITE_REG_COUNT:=9}"
```

### A.15 Quick verification before hardware

```bash
bash -n setupProj.sh mpsoc/ps/common/scripts/*.sh
(cd mpsoc/pl/modules/my_module/sim && ./run_ghdl.sh)
python3 -m unittest discover -s mpsoc/ps/python/tests -v
python3 mpsoc/ps/python/test_example_vhdl_module.py --simulate
g++ -std=c++17 -O2 -Wall -Wextra \
  mpsoc/ps/common/apps/mpsoc-counter/mpsoc-counter.cpp -o /tmp/mpsoc-counter
g++ -std=c++17 -O2 -Wall -Wextra \
  mpsoc/ps/common/apps/mpsoc-hello/mpsoc-hello.cpp -o /tmp/mpsoc-hello
```

- All tests should pass and both C++ programs should build without warnings.
