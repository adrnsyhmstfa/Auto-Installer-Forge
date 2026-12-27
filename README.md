# ⚡ Auto-Installer-Forge (`taoyao`)

### Convert sideload-only AOSP `payload.bin` ROMs for **Xiaomi 12 Lite 5G (`taoyao`)** into **Hybrid** installer packages flashable via **Fastboot** or **Recovery**.

> Dedicated **`taoyao`** fork of [ArKT-7/Auto-Installer-Forge](https://github.com/ArKT-7/Auto-Installer-Forge). All legacy `nabu` assets and code paths (`fw.zip`, `ramdisk.cpio`, `port/`, `sda19`) have been removed for safety.

---

## ✨ Key Features

- **Payload-only (`payload.bin`) → Hybrid (Fastboot + Recovery)**
  - Legacy Fastboot ROM mode is disabled to prevent flashing incompatible firmware.
- **Native `taoyao` partition layout** (matching `Evolution-X-Devices/device_xiaomi_taoyao`, branch `bka`):
  - `super`: `9126805504` bytes
  - Dynamic partition group: `qti_dynamic_partitions_a` / `qti_dynamic_partitions_b` (`9122611200` bytes, `--virtual-ab`)
  - Flashed partitions: `boot`, `dtbo`, `vendor_boot`, `vbmeta`, `vbmeta_system`, `super`
  - UFS block path: `/dev/block/platform/soc/1d84000.ufshc/by-name`
  - `cust` is only unmounted/formatted during Clean Flash if the block device exists
- **Optional OrangeFox R12.9 integration (`vendor_boot.img`)**
  - Supported on **Linux (`auto_installer.sh`)**, **Windows (`auto_installer.ps1`)**, **Android ARM64 (`auto_installer`)**, and **GitHub Actions**.
  - Merges the ROM's `first_stage_ramdisk`, `fstab.*`, `lib/modules`, and `vendor/lib/modules` onto the OrangeFox vendor ramdisk while preserving the ROM's `dtb`, `header`, and checking size ≤ `96 MB` (`100663296` bytes).
  - Leaves `boot.img` untouched.
- **Pure hybrid output (no Magisk bundled)**
  - `boot.img` stays untouched and no `magisk_boot.img` or Magisk APK is added to the output package (`magiskboot` is only extracted temporarily during build if OrangeFox `vendor_boot` merging is enabled).

---

## 🔁 Build via GitHub Actions (Recommended)

1. Open [**Actions**](https://github.com/adrnsyhmstfa/Auto-Installer-Forge/actions) → [**Forge Auto-Installer zip**](https://github.com/adrnsyhmstfa/Auto-Installer-Forge/actions/workflows/forge-auto-installer.yml).
2. Click **Run workflow** and fill in:
   - `rom_zip_url`: **direct link** to a `payload.bin` ROM `.zip` (e.g., **Pixeldrain**, **SourceForge**, or direct CDN — HTML landing pages and **Gofile** links are blocked for `curl` in CI).
   - `device_code`: `taoyao`
   - `device_name`: `Xiaomi 12 Lite 5G`
   - `rom_name`, `rom_maintainer`, `android_ver`, `security_patch_date`, `rom_version`
   - `install_twrp`: choose `Yes` to integrate **OrangeFox R12.9** into `vendor_boot.img` (using `recovery_zip_url`), or `No` to keep the ROM's built-in recovery.
3. Click **Run workflow** and wait for completion.
4. Download the `<rom>_FASTBOOT_RECOVERY` artifact from the workflow run.

---

## 💻 Local Build

### 🐧 Linux

```bash
git clone https://github.com/adrnsyhmstfa/Auto-Installer-Forge.git
cd Auto-Installer-Forge
chmod +x auto_installer.sh
bash ./auto_installer.sh /path/to/ROM.zip
```

### 🪟 Windows (PowerShell)

```powershell
git clone https://github.com/adrnsyhmstfa/Auto-Installer-Forge.git
cd Auto-Installer-Forge
.\auto_installer.ps1
```

### 🤖 Android Shell (ARM64 / Root)

Make sure the working directory has at least **20 GB** of free space (avoid RAM-backed `/tmp` if it is small on your device):

```bash
su -c "mkdir -p /data/local/tmp/Auto-Installer-Forge && cd /data/local/tmp/Auto-Installer-Forge && curl -sSL -o auto_installer https://raw.githubusercontent.com/adrnsyhmstfa/Auto-Installer-Forge/main/auto_installer && chmod +x auto_installer && ./auto_installer"
```

---

## ⚡ How to Flash the Hybrid Package

### Option 1: Fastboot (With PC)

1. Boot `taoyao` into **Fastboot** mode (`Power + Volume Down`) and connect to your PC.
2. Extract the generated artifact.
3. Run the script for your OS:
   - **Windows:**
     - `install_<rom>_windows.bat` *(clean flash / wipes data)*
     - `update_<rom>_windows.bat` *(dirty update / keeps data)*
   - **Linux:**
     - `bash ./install_<rom>_linux.sh` *(clean flash / wipes data)*
     - `bash ./update_<rom>_linux.sh` *(dirty update / keeps data)*
4. Follow the on-screen prompts. The script verifies `product == taoyao` and `unlocked == yes`.

### Option 2: Recovery (Without PC)

1. Copy the generated package ZIP to device storage (or use `adb sideload`).
2. Boot into Recovery (OrangeFox / TWRP).
3. Flash the ZIP and use the Volume keys to select **Dirty / Clean Flash** and **Root** options.
4. Reboot when finished.

---

## 🙏 Credits

- Upstream tool: [ArKT-7/Auto-Installer-Forge](https://github.com/ArKT-7/Auto-Installer-Forge)
- `taoyao` reference device tree: `Evolution-X-Devices/device_xiaomi_taoyao` (`bka`)
- `taoyao` OrangeFox Recovery: `@flzrn`
