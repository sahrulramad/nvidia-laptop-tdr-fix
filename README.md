# NVIDIA Laptop TDR / `DXGI_ERROR_DEVICE_HUNG` Stabilizer

Diagnostic and stabilization scripts for Windows gaming laptops (especially aging NVIDIA RTX 30-series Laptop GPUs such as the **RTX 3050 / 3050 Ti / 3060 Laptop**) suffering from random GPU driver crashes even when **temperatures are normal** and **clean driver reinstalls (DDU) don't fix it**.

---

## Symptoms This Targets

If your laptop shows **most of these**, this toolkit is built for your exact issue:

- Games randomly freeze (audio keeps playing for a few seconds) and then crash with:
  - **`DX12 Error 0x887A0006`** (`DXGI_ERROR_DEVICE_HUNG`)
  - **`DXGI_ERROR_DEVICE_REMOVED`** (`0x887A0005`) in DX11 or DX12 games
- Windows Event Viewer (`System` log) records:
  - **`nvlddmkm` Event ID `153`** (`Error occurred on GPUID: 100`)
  - **`nvlddmkm` Event ID `14`** + **`UCodeReset TDR occurred`**
  - **`nvlddmkm` Event ID `13`** (`Graphics SM Warp Exception: Illegal Instruction Encoding` / `Out Of Range Register`)
  - **`Display` Event ID `4101`** (`Display driver nvlddmkm stopped responding and has successfully recovered`)
  - **`LiveKernelEvent 141`** (`VIDEO_ENGINE_TIMEOUT_DETECTED`), **`117`** (`VIDEO_TDR_TIMEOUT_DETECTED`), or BSOD **`0x116`** (`VIDEO_TDR_FAILURE`)
- You **already tried** DDU + clean NVIDIA/iGPU driver installs, turning off HAGS/overlays, and VRAM stress tests (`memtest_vulkan` passes with 0 errors), yet crashes persist across multiple games.
- **Temperatures are NOT overheating** (e.g., GPU 65–75 °C, CPU 65–80 °C).

---

## Why This Happens (Real-World Case Study)

On 3–5 year old laptop GPUs (for example, a 60W **RTX 3050 Laptop GPU** in a Lenovo IdeaPad Gaming 3 15ACH6), silicon and VRM voltage margins gradually age.

When playing under heavy 95–99% GPU load, the laptop's power limit (e.g., 60 W) naturally keeps core clocks modest (~1640–1750 MHz) and **completely stable**. However, during partial-load transitions (loading screens, menus, camera pans, or VRAM streaming), the power limit stops holding the GPU back and NVIDIA GPU Boost spikes the core straight to its **voltage-limited ceiling (1905–1920+ MHz)** alongside stock peak memory clocks (6001 MHz). At that peak boost bin, the GPU hangs within seconds:

```text
Time     | Temp | Load | VRAM    | Core Clock | Mem Clock | Power  | VoltLim
00:22:32 | 67 C |  94% | 2072 MB |  1650 MHz  | 6001 MHz  | 61.7 W | 0  (Stable)
00:22:33 | 67 C |  98% | 2075 MB |  1642 MHz  | 6001 MHz  | 60.2 W | 0  (Stable)
--- Partial load transition -> GPU Boost spikes to voltage limit ---
00:22:34 | 63 C |  13% | 2235 MB |  1905 MHz  | 6001 MHz  | 36.2 W | 1  (Boost spike)
00:22:44 | 66 C |  51% | 3904 MB |  1905 MHz  | 6001 MHz  | 46.3 W | 1  (Freeze starts)
00:22:45 | >>> nvlddmkm ID 153 -> 12s hang -> Display 4101 TDR -> Game exits <<<
```

By using NVIDIA's official `nvidia-smi` clock-locking flags (`-lgc` and `-lmc`) to cap the maximum boost ceiling just below that unstable peak, **zero crashes** occurred over extended 99%-load / 78 °C gaming sessions—with virtually no noticeable FPS loss (~3–5% in light scenes, ~0% in power-limited heavy scenes).

---

## Important: Diagnose First!

> **Warning:** Do **not** blindly cap clocks before checking temperatures. If your GPU is hitting **86 °C+** or your CPU is hitting **95 °C+**, clean your fans and repaste first! Also check for loose AC chargers (`Kernel-Power` Event ID 105 flickers).

---

## Repository Structure

```text
nvidia-laptop-tdr-fix/
├── scripts/
│   ├── diagnose.ps1            # Read-only check: GPU telemetry, Event Viewer, TDR/MPO/Pagefile
│   ├── log-gpu-sensors.ps1     # Lightweight CSV sensor logger (run while gaming to inspect crashes)
│   ├── apply-temp-cap.ps1      # Temporarily lock core & memory clocks (resets on reboot)
│   ├── reset-clocks.ps1        # Immediately restore stock factory clocks
│   ├── install-autofix.ps1     # Install hidden SYSTEM Scheduled Task (Boot + Logon + Wake from Sleep)
│   └── uninstall-autofix.ps1   # 1-click removal of Scheduled Task + restore stock clocks
├── registry/
│   ├── fix_tdr_mpo.reg         # Optional: raise TdrDelay/TdrDdiDelay to 10s + disable Windows MPO
│   └── revert_tdr_mpo.reg      # Revert TDR and MPO back to Windows defaults
├── LICENSE
└── README.md
```

---

## Quick Start

### Step 1 — Diagnose your system (No Admin required)

Open PowerShell in this repository folder and run:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\diagnose.ps1
```

This prints your GPU model, driver version, current/max clocks, recent `nvlddmkm` / `Display 4101` error counts, TDR/MPO/Pagefile status, and a conservative starting clock suggestion.

*(Optional)* If you want to record exact temps/clocks right before a crash, run the lightweight logger in a separate terminal before launching a game:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\log-gpu-sensors.ps1
```

---

### Step 2 — Test a temporary clock cap (Admin PowerShell)

Open **PowerShell as Administrator** and test capping your GPU clocks before making anything permanent.

For an **RTX 3050 Laptop GPU** (tested preset):

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\apply-temp-cap.ps1 -MaxCoreMHz 1550 -MaxMemMHz 5600
```

For **other NVIDIA Laptop GPUs**, use the suggested values from `diagnose.ps1` (typically **150–300 MHz below peak boost** and **300–500 MHz below max memory clock**). If your GPU/driver does not support memory clock locking (`-lmc`), add `-SkipMemLock`:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\apply-temp-cap.ps1 -MaxCoreMHz 1600 -SkipMemLock
```

Now play the game that normally crashes for 20–30 minutes.
- To revert immediately at any time:
  ```powershell
  powershell -ExecutionPolicy Bypass -File .\scripts\reset-clocks.ps1
  ```
- Temporary caps also **automatically reset on reboot**.

---

### Step 3 — Make it automatic across Reboots & Sleep (Admin PowerShell)

Once you confirm your tested values completely eliminate crashes, install the automatic Scheduled Task:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\install-autofix.ps1 -MaxCoreMHz 1550 -MaxMemMHz 5600
```

What this installs:
- Copies a minimal worker script to `C:\ProgramData\NvidiaLaptopTdrFix\apply_stable_clocks.ps1`
- Creates a hidden `SYSTEM` Scheduled Task (`NvidiaLaptop_StableClockCap`) that runs automatically on:
  1. **System Startup** (+15s delay)
  2. **User Logon** (+5s delay)
  3. **Wake from Sleep / Hibernate** (`Microsoft-Windows-Power-Troubleshooter` Event ID `1`, +5s delay — important because Sleep resets `nvidia-smi` locks!)
- Runs on **both AC power and battery** without flashing a console window or requiring MSI Afterburner to stay open.

---

### Step 4 — Optional Windows TDR & MPO Registry Tweak

On AMD/Intel iGPU + NVIDIA Optimus laptops (especially 4 GB VRAM GPUs running DX12 games), two additional Windows defaults often aggravate crashes:
- Default `TdrDelay` is only **2 seconds** (stalls during heavy shader compilation or VRAM spillover kill the game).
- Windows **Multi-Plane Overlay (MPO)** frequently triggers Optimus compositor hangs.

Double-click **`registry\fix_tdr_mpo.reg`** → **Yes** → **Restart**.
- Sets `TdrDelay = 10` and `TdrDdiDelay = 10` *(keeps TDR recovery safely enabled — never use `TdrLevel = 0`!)*.
- Sets `OverlayTestMode = 5` (NVIDIA's documented workaround to disable MPO).
- To revert anytime, double-click **`registry\revert_tdr_mpo.reg`** and restart.

---

## Uninstall / Restore Factory Defaults

To completely remove the Scheduled Task, delete `C:\ProgramData\NvidiaLaptopTdrFix`, and restore factory boost clocks, open **PowerShell as Administrator** and run:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\uninstall-autofix.ps1
```

---

## Safety & FAQ

### Is this dangerous for my GPU or laptop?
**No — it is actually gentler on your hardware than stock boost.**
- This is an **underclock / boost cap**, *not* an overclock. Voltage is never raised, and nothing is pushed beyond factory specifications.
- It uses NVIDIA's official `nvidia-smi` utility in `System32` and **never modifies your BIOS or VBIOS**.
- Because the lower bound stays at `210 MHz` (core) and `405 MHz` (memory), your GPU still idles down normally to low-power `P8` (~6 W) when not gaming.
- Removing the Scheduled Task and rebooting immediately restores 100% stock factory behavior.

### Is this safe with Anti-Cheat (VAC, BattlEye, Easy Anti-Cheat, Vanguard)?
**Yes.** `nvidia-smi` talks directly to the signed NVIDIA driver at startup/wake and exits immediately—it does not hook, inject into, or stay attached to any game process.

### Why did `nvidia-smi -lgc 210,1550` still show ~1717 MHz in-game?
On NVIDIA Ampere/Ada GPUs, `-lgc` caps the target clock ceiling while GPU Boost's thermal/voltage bin table can still land slightly above the base target (e.g., ~1717 MHz instead of 1905–1920 MHz). If you still experience crashes at `1550`, try stepping down by `50–100 MHz` (e.g., `1450`) and re-testing.

### What if it STILL crashes even with heavily capped clocks?
Check these next:
1. **System RAM instability:** Run `mdsched.exe` (Windows Memory Diagnostic) or MemTest86—especially if you have mismatched RAM sticks. Corrupted system RAM can feed corrupted shaders over PCIe and trigger `nvlddmkm` Event ID 13 (`Illegal Instruction Encoding`).
2. **AC Charger / Power Brick:** Check Event Viewer for `Kernel-Power` Event ID `105` (AC power disconnecting/reconnecting under load).
3. **Laptop BIOS update:** Check your laptop manufacturer's support site for BIOS updates addressing dGPU/power stability.
4. **Physical GPU / VRM hardware fault:** If cool temps, heavy clock caps, clean drivers, updated BIOS, and tested RAM still yield `nvlddmkm ID 14` / `DXGI_ERROR_DEVICE_REMOVED`, the GPU die or motherboard VRM likely requires hardware repair.

---

## License

MIT License — see [LICENSE](LICENSE).
