# 🔧 STM32F4 Bare-Metal Preemptive RTOS Scheduler

> A lightweight, preemptive Real-Time Operating System kernel built from scratch for the **STM32F407 Discovery** board — no HAL, no CubeMX, no IDE. Pure ARM Cortex-M4 bare-metal C.

![Platform](https://img.shields.io/badge/Platform-STM32F407-blue?logo=stmicroelectronics)
![Core](https://img.shields.io/badge/Core-ARM%20Cortex--M4-green)
![Toolchain](https://img.shields.io/badge/Toolchain-arm--none--eabi--gcc-orange)
![License](https://img.shields.io/badge/License-MIT-lightgrey)

---

## 📌 What This Project Does

This project implements a **preemptive round-robin RTOS scheduler** entirely from scratch, without any RTOS framework or vendor library. The scheduler runs **5 concurrent tasks** on a single Cortex-M4 core:

| Task | LED | Blink Rate | Delay |
|------|-----|-----------|-------|
| Idle Task | — | Runs when no other task is ready | — |
| Task 1 | 🟢 Green | 1 Hz | 1000 ms |
| Task 2 | 🟠 Orange | 2 Hz | 500 ms |
| Task 3 | 🔵 Blue | 4 Hz | 250 ms |
| Task 4 | 🔴 Red | 8 Hz | 125 ms |

All 4 LEDs blink **simultaneously and independently** — the RTOS scheduler handles context switching transparently via SysTick and PendSV interrupts.

---

## 🧠 Key Concepts Implemented

### ⚙️ Preemptive Scheduling
- SysTick fires at **1 kHz (1 ms tick)**
- On each tick, `SysTick_Handler` pends a **PendSV exception**
- PendSV performs context switching using **round-robin** selection

### 🔄 Context Switching (PendSV)
- Saves caller-saved registers (`R4–R11`) to the current task's **Process Stack Pointer (PSP)**
- Restores next task's `R4–R11` from its PSP
- Uses **EXC_RETURN = 0xFFFFFFFD** to return using PSP in thread mode

### 📦 Task Control Block (TCB)
Each task has its own TCB:
```c
typedef struct {
    uint32_t psp_value;       // Saved stack pointer
    uint32_t block_count;     // Tick count when task should unblock
    uint8_t  current_state;   // READY or BLOCKED
    void (*task_handlers)(void); // Task function pointer
} TCB_t;
```

### 🧵 Dual-Stack Architecture
- **MSP (Main Stack Pointer)**: Used by the scheduler/kernel
- **PSP (Process Stack Pointer)**: Each task gets its own 1 KB stack in SRAM

### 😴 Blocking Delay (`task_delay`)
Tasks call `task_delay(ms)` to voluntarily block themselves. The scheduler skips blocked tasks and runs the idle task if nothing is ready. Tasks are automatically unblocked when `g_tick_count` reaches their `block_count`.

### 🛡️ Fault Handlers
MemManage, BusFault, and UsageFault are all enabled for debugging.

---

## 📁 Project Structure

```
├── main.c              # RTOS core: scheduler, context switch, SysTick, PendSV, tasks
├── led.c               # GPIOD LED driver (bare register access)
├── led.h               # LED pin defines (PD12–PD15) and timing constants
├── main.h              # RTOS config: stack sizes, task states, SysTick, SRAM layout
├── startupp_stm.c      # Startup file: vector table, Reset_Handler, .data/.bss init
├── syscalls.c          # Newlib syscall stubs (_write, _sbrk, etc.)
├── stm32_ls.ld         # Custom linker script: FLASH/SRAM regions and sections
└── Makefile            # Build system: compile, link, flash, debug targets
```

---

## 🗺️ Memory Layout (STM32F407VGT6)

```
FLASH: 0x08000000 → 1 MB  (code, vector table, .rodata, .data load image)
SRAM:  0x20000000 → 128 KB (stack, .data, .bss, heap)

SRAM Top (0x20020000)
│
├── Task 1 Stack    [1 KB] ← 0x20020000
├── Task 2 Stack    [1 KB] ← 0x2001FC00
├── Task 3 Stack    [1 KB] ← 0x2001F800
├── Task 4 Stack    [1 KB] ← 0x2001F400
├── Idle Stack      [1 KB] ← 0x2001F000
└── Scheduler Stack [1 KB] ← 0x2001EC00
```

---

## 🔩 Dummy Stack Frame Layout (at Task Init)

Each task is given a pre-filled fake stack frame so PendSV can "restore" it on the very first switch:

```
[ xPSR = 0x01000000 ]   ← Thumb mode bit set
[ PC   = task_fn_addr ]  ← Where to jump on first run
[ LR   = 0xFFFFFFFD ]   ← EXC_RETURN: use PSP, thread mode
[ R12, R3, R2, R1, R0 ] ← 0
[ R11 → R4 ]             ← 0  (SF2, saved by PendSV)
```

---

## 🛠️ Prerequisites

| Tool | Purpose | Install |
|------|---------|---------|
| `arm-none-eabi-gcc` | ARM cross-compiler | [developer.arm.com](https://developer.arm.com/downloads/-/gnu-rm) |
| `arm-none-eabi-gdb` | Debugger | Bundled with toolchain |
| `openocd` | On-chip debugger / programmer | `winget install OpenOCD.OpenOCD` |
| ST-Link V2 | Debug probe (on-board on Discovery) | Included on STM32F4-Discovery |

---

## 🚀 Build & Flash

### Build

```bash
make clean
make all
```

This compiles all `.c` files and links them using the custom linker script `stm32_ls.ld`:

```bash
# Compile
arm-none-eabi-gcc -c -mcpu=cortex-m4 -mthumb -mfloat-abi=soft -std=gnu11 -O0 -o main.o main.c
arm-none-eabi-gcc -c -mcpu=cortex-m4 -mthumb -mfloat-abi=soft -std=gnu11 -O0 -o led.o led.c
arm-none-eabi-gcc -c -mcpu=cortex-m4 -mthumb -mfloat-abi=soft -std=gnu11 -O0 -o startupp_stm.o startupp_stm.c
arm-none-eabi-gcc -c -mcpu=cortex-m4 -mthumb -mfloat-abi=soft -std=gnu11 -O0 -o syscalls.o syscalls.c

# Link
arm-none-eabi-gcc -mcpu=cortex-m4 -mthumb -mfloat-abi=soft --specs=nano.specs \
  -T stm32_ls.ld -Wl,-Map=final.map -o final.elf main.o led.o startupp_stm.o syscalls.o
```

### Flash

```bash
make load
# OR
openocd -f board/stm32f4discovery.cfg -c "program final.elf verify reset exit"
```

### Semihosting Build (printf to console)

```bash
make semi
```

Uses `--specs=rdimon.specs` to redirect `printf` output to the OpenOCD/GDB console via ARM semihosting.

---

## 🐛 Debugging with GDB + OpenOCD

> Every debug session needs **two terminals open simultaneously** — T1 runs OpenOCD as a server, T2 runs GDB as the client.

---

### 🖥️ Step 1 — Start OpenOCD (Terminal 1, keep it running)

```bash
# Recommended: board config auto-detects ST-Link on Discovery
openocd -f board/stm32f4discovery.cfg

# Alternative: explicit interface + target (if board cfg is missing)
openocd -f interface/stlink.cfg -f target/stm32f4x.cfg

# One-shot flash without GDB (flash, verify, reset, quit)
openocd -f board/stm32f4discovery.cfg \
  -c "program final.elf verify reset exit"
```

OpenOCD opens two ports:
- `:3333` → GDB server
- `:4444` → Telnet command console

---

### 🔌 Step 2 — Connect GDB (Terminal 2)

```bash
arm-none-eabi-gdb final.elf           # Load ELF with debug symbols

(gdb) target remote :3333             # Connect to OpenOCD GDB server
(gdb) monitor reset halt              # Halt MCU before doing anything
(gdb) load                            # Flash firmware + load symbols
(gdb) monitor reset halt              # Halt again after flash
```

> ⚠️ Always `monitor reset halt` **before** `load`. Flashing a running MCU can fail or corrupt.

---

### 🔴 Breakpoints

```bash
# Function breakpoints
(gdb) break main                      # Break at start of main()
(gdb) break Reset_Handler             # Break at very first instruction
(gdb) break SysTick_Handler           # Break every 1ms tick (noisy — use wisely)
(gdb) break PendSV_Handler            # Break on every context switch
(gdb) break task1_handler             # Break when Task 1 starts
(gdb) break HardFault_Handler         # Break on any hard fault crash

# Address breakpoints (Thumb — always even address)
(gdb) break *0x08000100               # Break at absolute address
(gdb) hbreak *0x08000100              # Hardware breakpoint (limited to ~6 on STM32F4)

# Conditional breakpoints
(gdb) break SysTick_Handler if g_tick_count == 5000   # Break at 5 seconds
(gdb) break update_next_task if current_task == 2     # Break when task 2 is selected

# Manage breakpoints
(gdb) info breakpoints                # List all breakpoints
(gdb) delete 2                        # Delete breakpoint #2
(gdb) delete                          # Delete all breakpoints
(gdb) disable 1                       # Disable breakpoint #1 (keeps it)
(gdb) enable 1                        # Re-enable it
```

---

### 👁️ Watchpoints — break when memory changes

```bash
# Watch RTOS variables
(gdb) watch g_tick_count              # Break whenever tick count changes
(gdb) watch current_task              # Break when active task changes
(gdb) watch user_tasks[1].current_state  # Break when Task 1 state changes

# Watch a raw memory address
(gdb) watch *(uint32_t*)0x20000000    # Watch first word of SRAM
(gdb) watch *(uint32_t*)0x40020C14   # Watch GPIOD ODR register

# Read watchpoint (break on read)
(gdb) rwatch user_tasks[2].psp_value

# Access watchpoint (break on read OR write)
(gdb) awatch g_tick_count

(gdb) info watchpoints                # List all watchpoints
(gdb) delete 3                        # Delete watchpoint #3
```

---

### ▶️ Execution Control

```bash
(gdb) continue                        # Run until next breakpoint
(gdb) next                            # Step over (C line, don't enter functions)
(gdb) step                            # Step into (enters function calls)
(gdb) stepi                           # Step one ARM Thumb instruction
(gdb) nexti                           # Step over one instruction
(gdb) finish                          # Run until current function returns
(gdb) until 42                        # Run until line 42
(gdb) jump *0x08000200                # Jump to address (dangerous — use carefully)

# RTOS-specific: run to a specific task
(gdb) break task2_handler
(gdb) continue                        # Wait for scheduler to switch to Task 2
```

---

### 📋 Inspecting Registers

```bash
(gdb) info registers                  # All core registers (R0–R15, xPSR, etc.)
(gdb) info registers r0 r1 r2        # Specific registers only
(gdb) print $pc                       # Program Counter
(gdb) print $sp                       # Current Stack Pointer (MSP or PSP)
(gdb) print $lr                       # Link Register
(gdb) print/x $xpsr                   # xPSR in hex (check Thumb bit, exception number)

# Cortex-M special registers (via monitor)
(gdb) monitor reg msp                 # Main Stack Pointer
(gdb) monitor reg psp                 # Process Stack Pointer (current task)
(gdb) monitor reg primask             # Interrupt mask (0=enabled, 1=disabled)
(gdb) monitor reg control             # CONTROL register (bit1=1 means using PSP)
```

---

### 🔍 Inspecting Variables & Memory

```bash
# RTOS state — most useful commands for this project
(gdb) print g_tick_count              # Current scheduler tick (ms since start)
(gdb) print current_task              # Index of currently running task (0–4)
(gdb) print user_tasks[0]            # Idle task TCB: psp, block_count, state
(gdb) print user_tasks[1]            # Task 1 TCB
(gdb) print user_tasks[2]            # Task 2 TCB
(gdb) print user_tasks[3]            # Task 3 TCB
(gdb) print user_tasks[4]            # Task 4 TCB

# Print entire array
(gdb) print user_tasks               # All 5 TCBs at once

# Format specifiers
(gdb) print/x user_tasks[1].psp_value   # Print PSP in hex
(gdb) print/d user_tasks[1].block_count # Print in decimal
(gdb) print/t current_task              # Print in binary

# Memory examine: x/[count][format][size] address
# Formats: x=hex, d=decimal, u=unsigned, t=binary, i=instruction, s=string, c=char
# Sizes:   b=byte, h=halfword(2B), w=word(4B), g=giant(8B)

(gdb) x/4xw 0x20000000               # 4 words of SRAM start in hex
(gdb) x/16xw 0x2001FC00              # Task 1 stack top — check for corruption
(gdb) x/20xw $psp                    # Current task stack frame dump
(gdb) x/8xw 0x08000000               # Flash start — check vector table
(gdb) x/2xw 0x08000000               # [0]=stack top, [1]=Reset_Handler address

# Peripheral registers (bare metal — read directly)
(gdb) x/xw 0x40020C14                # GPIOD ODR — which LEDs are on
(gdb) x/xw 0x40023830                # RCC AHB1ENR — which clocks are enabled
(gdb) x/xw 0xE000E010                # SysTick Control register
(gdb) x/xw 0xE000E014                # SysTick Reload register
(gdb) x/xw 0xE000ED04                # ICSR — check PendSV pending bit (bit 28)
(gdb) x/xw 0xE000ED24                # SHCSR — fault enable register

# Disassemble at current PC or address
(gdb) disassemble                     # Disassemble current function
(gdb) disassemble main                # Disassemble main()
(gdb) disassemble PendSV_Handler      # Disassemble context switch
(gdb) x/10i $pc                       # 10 instructions from current PC
(gdb) x/10i 0x08000100                # 10 instructions from address
```

---

### 💥 HardFault / Crash Debugging

When your code crashes and lands in `HardFault_Handler`:

```bash
# Set the trap before running
(gdb) break HardFault_Handler
(gdb) continue

# When the fault hits — read the stacked frame
(gdb) info registers                  # Look at SP, LR, xPSR
(gdb) print/x $lr                     # EXC_RETURN value:
                                      #   0xFFFFFFF9 = MSP, 0xFFFFFFFD = PSP

# If LR = 0xFFFFFFFD (task was using PSP when it faulted):
(gdb) monitor reg psp                 # Get the PSP value
(gdb) x/8xw <psp_value>              # Dump the stacked exception frame:
                                      #   [0]=R0, [1]=R1, [2]=R2, [3]=R3
                                      #   [4]=R12, [5]=LR, [6]=PC, [7]=xPSR

# PC at fault = stacked PC = *(sp + 24)  (6th word = offset 0x18)
(gdb) x/xw <psp_value+24>            # Faulting instruction address

# Check fault status registers
(gdb) x/xw 0xE000ED28                # CFSR (UFSR|BFSR|MMFSR) — fault reason
(gdb) x/xw 0xE000ED2C                # HFSR — hard fault status
(gdb) x/xw 0xE000ED34                # BFAR — bus fault address (if valid)
(gdb) x/xw 0xE000ED38                # MMAR — mem manage fault address (if valid)

# Decode CFSR bits:
# Bit 0  (IACCVIOL)  — instruction access violation
# Bit 1  (DACCVIOL)  — data access violation
# Bit 3  (MUNSTKERR) — unstacking error
# Bit 4  (MSTKERR)   — stacking error
# Bit 8  (IBUSERR)   — instruction bus error
# Bit 9  (PRECISERR) — precise data bus error → BFAR is valid
# Bit 16 (UNDEFINSTR)— undefined instruction
# Bit 17 (INVSTATE)  — invalid CPU state (bad EPSR)
```

---

### 📡 OpenOCD Telnet Console (alternative to GDB)

```bash
# Open in a third terminal while OpenOCD is running
telnet localhost 4444

# Control
> halt
> resume
> reset halt
> reset run

# Flash
> flash write_image erase final.elf   # Flash the ELF
> verify_image final.elf              # Verify CRC after flash
> stm32f4x mass_erase 0               # Full chip erase
> flash info 0                        # Show flash sector map

# Breakpoints (OpenOCD side)
> bp 0x08000100 2 hw                  # Hardware breakpoint at address
> bp 0x08000100 2                     # Software breakpoint
> bp                                  # List all breakpoints
> rbp 0x08000100                      # Remove specific breakpoint
> rbp all                             # Remove all breakpoints

# Watchpoints
> wp 0x20000000 4 w                   # Watch 4 bytes at address on write
> wp 0x20000000 4 r                   # Watch on read
> wp 0x20000000 4 a                   # Watch on access (read or write)

# Read/write memory
> mdw 0x08000000 4                    # Read 4 words from flash (vector table)
> mdw 0x20000000 8                    # Read 8 words from SRAM
> mdw 0xE000E010                      # Read SysTick control register
> mww 0x40020C14 0x1000               # Write to GPIOD ODR (turn on LED)

# Register access
> reg                                 # All registers
> reg pc                              # Program counter
> reg msp                             # Main stack pointer
> reg psp                             # Process stack pointer

> exit                                # Close telnet session
```

---

### 🔁 Full Debug Session — Example Workflow

```bash
# === TERMINAL 1 ===
openocd -f board/stm32f4discovery.cfg
# Leave running. You'll see: "Info : Listening on port 3333 for gdb connections"

# === TERMINAL 2 ===
arm-none-eabi-gdb final.elf

(gdb) target remote :3333            # Connect
(gdb) monitor reset halt             # Halt MCU
(gdb) load                           # Flash firmware
(gdb) monitor reset halt             # Halt again after flash

# --- Set breakpoints for RTOS debug ---
(gdb) break main                     # Stop at entry
(gdb) break PendSV_Handler           # Stop on every context switch
(gdb) watch current_task             # Alert when active task changes

(gdb) continue                       # Run → hits main()

# --- Inspect initial state ---
(gdb) print user_tasks               # All TCBs before scheduler starts
(gdb) x/8xw 0x2001FC00              # Task 1 stack: check dummy frame

(gdb) continue                       # Run → scheduler starts, hits PendSV

# --- During context switch ---
(gdb) info registers                 # R0–R15, check R0 = PSP passed to save_psp_value
(gdb) print current_task             # Which task is being switched OUT
(gdb) x/20xw $r0                    # Dump the stack being saved

(gdb) continue                       # Next switch
(gdb) print current_task             # Now switched to this task

# --- Watch RTOS tick in real time ---
(gdb) delete                         # Remove all breakpoints
(gdb) break SysTick_Handler if g_tick_count == 2000   # Stop at 2 seconds
(gdb) continue
(gdb) print g_tick_count             # Should print 2000

# --- Check LED state ---
(gdb) x/xw 0x40020C14               # GPIOD ODR: bits 12-15 = LED states

# --- Restart cleanly ---
(gdb) monitor reset halt
(gdb) continue
```

---

### 🧰 Quick Reference Card

| Goal | Command |
|------|---------|
| Connect to target | `target remote :3333` |
| Flash firmware | `monitor reset halt` → `load` |
| Full reset + run | `monitor reset run` |
| Break at function | `break function_name` |
| Break at address | `break *0x08xxxxxx` |
| Watch variable | `watch variable_name` |
| Read registers | `info registers` |
| Read PSP | `monitor reg psp` |
| Dump stack | `x/20xw $psp` |
| Read GPIOD ODR | `x/xw 0x40020C14` |
| Check fault cause | `x/xw 0xE000ED28` (CFSR) |
| Disassemble here | `disassemble` |
| Step one C line | `next` |
| Step one instruction | `stepi` |
| Print RTOS tick | `print g_tick_count` |
| Print active task | `print current_task` |
| Print all TCBs | `print user_tasks` |
| Quit GDB | `quit` |

---

## 🔬 Binary Analysis

```bash
# Section sizes
arm-none-eabi-size final.elf

# Verify section addresses match linker script
arm-none-eabi-objdump -h final.elf

# Full disassembly
arm-none-eabi-objdump -d final.elf > final.dis

# Symbol table
arm-none-eabi-nm -n final.elf

# Convert to raw binary
arm-none-eabi-objcopy -O binary final.elf final.bin
arm-none-eabi-objcopy -O ihex   final.elf final.hex
```

---

## ⚡ How the Scheduler Works (Step by Step)

```
1. main() → init_tasks_stack()     → Builds dummy stack frames for all 5 tasks
2. main() → init_systick_timer()   → SysTick = 1 kHz (1 ms tick)
3. main() → switch_sp_to_psp()     → Switch SP from MSP to PSP, enter idle task
4. SysTick fires every 1 ms
   └─ update_global_tick_count()   → g_tick_count++
   └─ unblock_tasks()              → Wake tasks whose block_count == g_tick_count
   └─ Pend PendSV
5. PendSV fires (lowest priority)
   └─ Save R4–R11 to current PSP
   └─ save_psp_value()             → Store PSP in current task's TCB
   └─ update_next_task()           → Round-robin, skip BLOCKED tasks
   └─ get_psp_value()              → Load next task's PSP
   └─ Restore R4–R11 from new PSP
   └─ BX LR                       → Return to new task via EXC_RETURN
```

---

## 📋 Makefile Targets

| Target | Description |
|--------|-------------|
| `make all` | Compile + link → `final.elf` |
| `make semi` | Build with semihosting → `final_sh.elf` |
| `make load` | Open OpenOCD for flashing/debug |
| `make clean` | Remove all build artifacts |

---

## 🔑 Key Design Decisions

- **No CMSIS, no HAL** — all peripheral access done via raw memory-mapped register pointers
- **`-nostdlib` approach** — custom startup (`startupp_stm.c`) handles `.data` copy and `.bss` zero-fill
- **Interrupt-safe `task_delay`** — disables interrupts (PRIMASK) while modifying shared task state
- **PendSV at lowest priority** — ensures context switch never preempts other ISRs
- **`__attribute__((naked))`** — used on PendSV and stack-init functions to prevent compiler prologue/epilogue from corrupting the manually managed stack

---

## 📜 Linker Script Deep Dive (`stm32_ls.ld`)

This is the most critical file in the project. Without an IDE, there is no auto-generated linker script — you write every line yourself. The linker script tells the GNU linker (`ld`) exactly **where to place every section of your binary in physical memory**, and defines the symbols that the startup code uses at runtime.

---

### Why a linker script is necessary

When you compile C code, the compiler produces object files (`.o`) containing sections like `.text` (code), `.data` (initialized globals), and `.bss` (zero-initialized globals). The linker must know:

- Where in FLASH does the code live?
- Where in SRAM does runtime data go?
- How does initialized data get from FLASH into SRAM on power-up?
- Where is the top of the stack?

An IDE like STM32CubeIDE generates this file silently. Here, it is written manually and every decision is deliberate.

---

### Memory regions

```ld
MEMORY
{
    FLASH (rx)  : ORIGIN = 0x08000000, LENGTH = 1024K
    SRAM  (rw)  : ORIGIN = 0x20000000, LENGTH = 128K
}
```

These two lines define the entire physical memory map of the STM32F407VGT6:

| Region | Origin | Size | Permissions | Purpose |
|--------|--------|------|-------------|---------|
| `FLASH` | `0x08000000` | 1 MB | read + execute | Stores code, constants, vector table, and the load image of `.data` |
| `SRAM` | `0x20000000` | 128 KB | read + write | Runtime variables, stack, heap |

`0x08000000` is the address the Cortex-M4 boots from after reset — it reads the vector table from here. This origin is hardwired in the STM32F407 and cannot be changed.

---

### Entry point

```ld
ENTRY(Reset_Handler)
```

This tells the linker that the program entry point is `Reset_Handler`. This symbol ends up in the ELF header and GDB uses it to know where execution begins. It also ensures `Reset_Handler` is never garbage-collected even if it appears unreferenced.

---

### Stack top symbol

```ld
_estack = ORIGIN(SRAM) + LENGTH(SRAM);
```

`_estack` = `0x20000000 + 0x20000` = `0x20020000` — the very top of SRAM.

The Cortex-M4 stack grows **downward**. The very first entry in the vector table is loaded into the MSP (Main Stack Pointer) on reset. By placing `_estack` at the top of SRAM, the stack has the maximum possible space to grow into before it collides with heap or data sections below it.

This symbol is referenced in `startupp_stm.c`:
```c
extern uint32_t _estack;
// ...
(uint32_t)&_estack,   // First entry of vector table → loaded into MSP on reset
```

---

### Sections

#### `.isr_vector` — Vector table (must be first in FLASH)

```ld
.isr_vector :
{
    . = ALIGN(4);
    KEEP(*(.isr_vector))
    . = ALIGN(4);
} > FLASH
```

- `. = ALIGN(4)` — ensures 4-byte alignment (required by ARM architecture)
- `KEEP(...)` — prevents the linker's garbage collector from removing the vector table even if no code explicitly references it
- `*(.isr_vector)` — collects the `.isr_vector` section from all object files (only `startupp_stm.o` defines one)
- `> FLASH` — places this section starting at `0x08000000`

The Cortex-M4 reset sequence reads `[0x08000000]` → loads into MSP, then reads `[0x08000004]` → jumps to `Reset_Handler`. The vector table **must** be at the very start of FLASH.

#### `.text` — Code and read-only data

```ld
.text :
{
    *(.text*)      /* All code from all object files     */
    *(.rodata*)    /* String literals, const globals      */
    *(.init)       /* C runtime init (used by newlib)     */
    *(.fini)       /* C runtime cleanup                   */
    . = ALIGN(4);
} > FLASH
```

Everything here is placed in FLASH — it never moves at runtime. `*(.text*)` uses a wildcard to catch named subsections like `.text.main`, `.text.task1_handler`, etc., which GCC emits when function sections are enabled.

#### `_etext` — Load address boundary (critical for `.data` copy)

```ld
_etext = LOADADDR(.data);
```

This is subtle and important. The `.data` section has **two addresses**:
- **Load address (LMA)**: where it lives in FLASH (right after `.text`)
- **Virtual address (VMA)**: where it runs from in SRAM (`0x20000000`)

`LOADADDR(.data)` returns the LMA — the FLASH address where initialized data is stored. The startup code reads from this address and copies to SRAM. Without this symbol, `Reset_Handler` wouldn't know where to find the data to copy.

#### `.data` — Initialized global variables

```ld
.data :
{
    _sdata = .;        /* Mark start of .data in SRAM   */
    *(.data*)          /* All initialized globals        */
    . = ALIGN(4);
    _edata = .;        /* Mark end of .data in SRAM     */
} > SRAM AT > FLASH
```

`> SRAM AT > FLASH` is the key directive:
- `> SRAM` — the VMA (runtime address) is in SRAM
- `AT > FLASH` — the LMA (load/storage address) is in FLASH, immediately after `.text`

At power-up, the data is sitting in FLASH at `_etext`. `Reset_Handler` copies it word by word into SRAM between `_sdata` and `_edata`.

Example: if you write `uint32_t var = 42;` in your C code, the value `42` is stored in FLASH at link time. On boot, `Reset_Handler` copies it to SRAM so your code can read and write it at runtime.

#### `.bss` — Zero-initialized globals

```ld
.bss :
{
    _sbss = .;
    __bss_start__ = _sbss;
    *(.bss*)           /* Uninitialized globals          */
    *(COMMON)          /* Tentative definitions          */
    . = ALIGN(4);
    _ebss = .;
    __bss_end__ = _ebss;
    end = .;           /* Used by newlib's _sbrk (heap)  */
    __end__ = .;
} > SRAM
```

Variables like `uint32_t var;` (no initializer) go here. The C standard requires they are zero at program start. Since they're all zero, there's nothing to store in FLASH — the section only exists in SRAM. `Reset_Handler` zero-fills the region between `_sbss` and `_ebss`.

`end` is the heap base — `_sbrk()` in `syscalls.c` starts allocating from here upward when `malloc` is called.

---

### How all the symbols connect — the full picture

```
FLASH layout after linking:
┌─────────────────────────────┐ 0x08000000  ← _estack value stored here (→ MSP)
│  .isr_vector                │             ← [+4] Reset_Handler address (→ PC)
│  (vector table, 98 entries) │
├─────────────────────────────┤
│  .text                      │
│  (all compiled code)        │
│  (string literals, consts)  │
├─────────────────────────────┤ ← _etext = LOADADDR(.data)
│  .data IMAGE                │
│  (initial values of globals)│
└─────────────────────────────┘

SRAM layout at runtime:
┌─────────────────────────────┐ 0x20020000 ← _estack (MSP starts here, grows ↓)
│  Task stacks (5 × 1 KB)     │             (defined in main.h, not linker script)
├─────────────────────────────┤
│  .data (copied from FLASH)  │ ← _sdata → _edata
├─────────────────────────────┤
│  .bss  (zeroed by startup)  │ ← _sbss  → _ebss
├─────────────────────────────┤
│  heap  (grows upward ↑)     │ ← end / __end__
└─────────────────────────────┘ 0x20000000
```

---

### Verify the linker script worked

After building, use these commands to confirm every section landed where it should:

```bash
# Check section addresses
arm-none-eabi-objdump -h final.elf

# Expected output:
# Idx Name          Size      VMA       LMA       File off  Algn
#   0 .isr_vector   00000188  08000000  08000000  00010000  2**2
#   1 .text         0000xxxx  080001xx  080001xx  ...
#   2 .data         0000xxxx  20000000  0800xxxx  ...  ← VMA≠LMA: correct!
#   3 .bss          0000xxxx  2000xxxx  2000xxxx  ...

# Check all linker symbols
arm-none-eabi-nm -n final.elf | grep -E "(_estack|_etext|_sdata|_edata|_sbss|_ebss|end)"

# Size of each region
arm-none-eabi-size final.elf
#    text    data     bss     dec     hex filename
#    NNNN    NNNN    NNNN    NNNN    NNN  final.elf
```

---

## 🚀 Startup File Deep Dive (`startupp_stm.c`)

The startup file is what runs **before `main()`**. On every ARM Cortex-M processor, after a reset the hardware jumps to the address stored in vector table entry `[1]` — which is `Reset_Handler`. From that point, it is your code's responsibility to prepare the C runtime environment before calling `main()`.

An IDE hides this file. Here it is written from scratch.

---

### The vector table

```c
__attribute__((section(".isr_vector")))
uint32_t vector_table[] =
{
    (uint32_t)&_estack,        // [0] → loaded into MSP on reset
    (uint32_t)Reset_Handler,   // [1] → PC jumps here on reset
    (uint32_t)NMI_Handler,     // [2]
    (uint32_t)HardFault_Handler,
    (uint32_t)MemManage_Handler,
    (uint32_t)BusFault_Handler,
    (uint32_t)UsageFault_Handler,
    0, 0, 0, 0,                // [7-10] Reserved
    (uint32_t)SVC_Handler,
    (uint32_t)DebugMon_Handler,
    0,                         // Reserved
    (uint32_t)PendSV_Handler,
    (uint32_t)SysTick_Handler,
    // ... 82 external IRQ handlers follow
};
```

**`__attribute__((section(".isr_vector")))`** — this GCC attribute places the array into the `.isr_vector` section, which the linker script puts at `0x08000000`. Without this, the array would end up in `.data` and the hardware wouldn't find it.

**`(uint32_t)&_estack`** — `_estack` is a symbol defined in the linker script (`_estack = ORIGIN(SRAM) + LENGTH(SRAM)`). Its **address** (`&_estack`) is the numerical value `0x20020000`. The Cortex-M4 hardware reads this 32-bit word on reset and loads it directly into the MSP register.

**`(uint32_t)Reset_Handler`** — the address of the reset handler function. On Cortex-M, function pointers in the vector table must have bit 0 set (indicating Thumb mode). GCC handles this automatically for Thumb-compiled functions — when you take the address of a function, it returns `actual_address | 1`.

**Weak aliases for all handlers:**
```c
void NMI_Handler(void) __attribute__((weak, alias("Default_Handler")));
void HardFault_Handler(void) __attribute__((weak, alias("Default_Handler")));
// ... etc
```

`weak` means: use this definition unless another object file provides a stronger one. `alias("Default_Handler")` means: point this symbol to `Default_Handler` by default. So if you never write a `SysTick_Handler` in your application code, the vector table entry points to `Default_Handler` (an infinite loop). If you do write one (as in `main.c`), the linker uses your version and discards the weak alias. This is exactly how the real CMSIS startup files work.

---

### Reset_Handler — step by step

```c
void Reset_Handler(void)
{
    /* ── Step 1: Copy .data from FLASH to SRAM ── */
    uint32_t *pSrc = &_etext;   // Source: FLASH address where .data image lives
    uint32_t *pDst = &_sdata;   // Destination: SRAM address where .data runs

    while (pDst < &_edata)
    {
        *pDst++ = *pSrc++;       // Copy one 32-bit word at a time
    }

    /* ── Step 2: Zero out .bss in SRAM ── */
    pDst = &_sbss;
    while (pDst < &_ebss)
    {
        *pDst++ = 0;             // Clear one 32-bit word at a time
    }

    /* ── Step 3: Initialize C library ── */
    __libc_init_array();         // Runs global C++ constructors, sets up newlib

    /* ── Step 4: Call main ── */
    main();

    /* ── Step 5: Trap if main returns (should never happen) ── */
    while (1);
}
```

#### Step 1 — `.data` copy in detail

```
FLASH:  [ _etext ] [ 0x0000001A ] [ 0x00000019 ] ...
                        ↑               ↑
               value of var1    value of var2   (stored at link time)

SRAM:   [ _sdata ] [     ?     ] [     ?     ] ...
                                                ← before copy

SRAM:   [ _sdata ] [ 0x0000001A ] [ 0x00000019 ] ...
                                                ← after copy, C code now works
```

If this copy didn't happen, every initialized global variable would read as garbage (whatever was in SRAM after power-up).

#### Step 2 — `.bss` zeroing in detail

The C standard (ISO C11 §6.7.9) guarantees that all objects with static storage duration that are not explicitly initialized have their value set to zero before program startup. The hardware doesn't do this — your startup code must.

```
SRAM .bss region before startup:  [ ?? ] [ ?? ] [ ?? ] [ ?? ]
SRAM .bss region after zeroing:   [ 00 ] [ 00 ] [ 00 ] [ 00 ]
```

Without this step, `uint8_t current_task = 0;` (placed in `.bss` if you wrote it without an explicit initializer) would start with a random value, causing the scheduler to run a nonexistent task immediately.

#### Step 3 — `__libc_init_array()`

This newlib function runs all function pointers stored in the `.preinit_array` and `.init_array` sections. These are used by C++ global constructors and some C library initializations. Even in a pure C project, calling it is correct practice — it's a no-op if nothing registered any constructors.

---

### What happens in the first microseconds after power-on

```
Power applied / Reset button pressed
        │
        ▼
Hardware reads 0x08000000 → loads value (0x20020000) into MSP
        │
        ▼
Hardware reads 0x08000004 → PC jumps to Reset_Handler (0x0800xxxx | 1)
        │
        ▼
Reset_Handler: copy .data  (FLASH → SRAM, word by word)
        │
        ▼
Reset_Handler: zero .bss   (SRAM region → all zeros)
        │
        ▼
Reset_Handler: __libc_init_array()
        │
        ▼
Reset_Handler: calls main()
        │
        ▼
main(): enable_processor_faults()
main(): init_schedular_stack()   → MSP set to SCHED_STACK_START
main(): init_tasks_stack()       → build dummy stack frames for all 5 tasks
main(): led_init_all()           → GPIOD clock + MODER registers
main(): init_systick_timer()     → SysTick reload = 16000-1, enable
        │
        ▼
main(): switch_sp_to_psp()      → CONTROL register bit1=1, SP now uses PSP
        │
        ▼
main(): idle_handler()           → enters while(1), scheduler now running
        │
        ▼
SysTick fires at 1ms → pends PendSV → context switch to Task 1
        │
        ▼
Tasks 1–4 and Idle rotate via round-robin forever
```

---

### Why `__attribute__((naked))` matters on startup functions

Several functions in this project use `__attribute__((naked))`:

```c
__attribute__((naked)) void init_schedular_stack(uint32_t sched_top_of_stack)
{
    __asm volatile("MSR MSP,%0"::"r"(sched_top_of_stack) : );
    __asm volatile("BX LR");
}
```

Normally, GCC automatically adds a **function prologue** (saves registers, adjusts SP) and **epilogue** (restores registers, returns) around your code. For functions that manually manipulate the stack pointer, this is catastrophic — the prologue would corrupt the very stack you're trying to set up.

`naked` tells GCC: emit **no prologue or epilogue**. The function body is exactly what you write, nothing more. This is mandatory for:

- `init_schedular_stack` — sets MSP directly via inline assembly
- `switch_sp_to_psp` — switches from MSP to PSP via the CONTROL register
- `PendSV_Handler` — manually saves and restores all registers across a context switch

Without `naked`, the compiler-inserted prologue on `PendSV_Handler` would push registers onto the wrong stack and corrupt the task context before you even started saving it.

---

### The `-nostdlib` flag and what it means

The Makefile links with:
```makefile
LDFLAGS = ... --specs=nano.specs -T stm32_ls.ld ...
```

`--specs=nano.specs` pulls in a minimal version of newlib-nano (reduced `printf`, `malloc`, etc.) but crucially does **not** include the standard CRT0 startup file (`crt0.o`) that normally calls `Reset_Handler` → `main()` for you. Our `startupp_stm.c` replaces CRT0 entirely.

This means:
- No automatic `.data` copy (we do it manually in `Reset_Handler`)
- No automatic `.bss` zeroing (we do it manually)
- No default vector table (we define `vector_table[]` ourselves)
- No hidden startup overhead — every byte of startup code is visible in this repo

---

## 🧩 Hardware

- **Board**: STM32F4-Discovery (STM32F407VGT6)
- **Clock**: HSI — 16 MHz internal oscillator (no PLL)
- **LEDs**: GPIOD pins PD12 (Green), PD13 (Orange), PD14 (Red), PD15 (Blue)
- **Debug**: ST-Link V2 (on-board), SWD interface

---

## 📚 References

- [STM32F4 Reference Manual (RM0090)](https://www.st.com/resource/en/reference_manual/rm0090-stm32f405415-stm32f407417-stm32f427437-and-stm32f429439-advanced-armbased-32bit-mcus-stmicroelectronics.pdf)
- [ARM Cortex-M4 Programming Manual](https://developer.arm.com/documentation/dui0553/latest/)
- [ARM GCC Toolchain](https://developer.arm.com/downloads/-/gnu-rm)
- [OpenOCD Documentation](https://openocd.org/doc/html/index.html)

---

## 👤 Author

Built entirely without an IDE — manual Makefile, custom linker script, and bare-metal startup code.

> *This project demonstrates deep understanding of ARM Cortex-M4 architecture: exception handling, stack management, NVIC priority, and real-time scheduling primitives.*