# ⚡ Auto-Installer-Forge (`taoyao`)

### Convert sideload-only AOSP `payload.bin` ROMs for **Xiaomi 12 Lite 5G (`taoyao`)** into **Hybrid** installer packages flashable via **Fastboot** or **Recovery**.

> Dedicated **`taoyao`** fork of [ArKT-7/Auto-Installer-Forge](https://github.com/ArKT-7/Auto-Installer-Forge). All legacy `nabu` assets and code paths (`fw.zip`, `ramdisk.cpio`, `userdata.img`, `Magisk-v30.7.apk`, `port/`, `sda19`) have been removed for safety and minimal repo size.

---

## ✨ Key Features

- **Payload-only (`payload.bin`) → Hybrid (Fastboot + Recovery)**
  - Legacy Fastboot ROM mode is rejected immediately to prevent flashing incompatible firmware.
  - OTA `META-INF/com/android/metadata` is inspected automatically to verify `pre-device` (`taoyao`) and extract `post-timestamp` build date.
  - Validates required `taoyao` images (`boot`, `dtbo`, `vendor_boot`, `vbmeta`, `vbmeta_system`, `system`, `vendor`) before repacking `super.img`.
- **Native `taoyao` partition layout** (matching `Evolution-X-Devices/device_xiaomi_taoyao`, branch `bka`):
  - `super`: `9126805504` bytes (`lpmake` and `truncate` verified & capped at physical `super` size)
  - Dynamic partition group: `qti_dynamic_partitions_a` / `qti_dynamic_partitions_b` (`9122611200` bytes, `--virtual-ab`)
  - Flashed partitions: `boot`, `dtbo`, `vendor_boot`, `vbmeta`, `vbmeta_system`, `super`
  - Dynamic by-name resolution: `/dev/block/bootdevice/by-name` → `/dev/block/by-name` → `/dev/block/platform/soc/1d84000.ufshc/by-name`
  - Recovery flashing always preserves data (Dirty Flash, no Volume-key format prompt; run **Format Data** manually in OrangeFox for Clean Flash; `cust` is never touched).
- **Optional OrangeFox R12.9 integration (`vendor_boot.img`)**
  - Supported on **Linux (`auto_installer.sh`)**, **Windows (`auto_installer.ps1`)**, **Android ARM64 (`auto_installer`)**, and **GitHub Actions**.
  - Uses the bundled `bin/*/magiskboot` binary directly with **in-place `magiskboot cpio` merging** — preserves 100% of OrangeFox symlinks, permissions, UID/GID, and device nodes on Linux, Android, and Windows while merging the ROM's `first_stage_ramdisk`, `fstab.*`, `lib/modules`, and `vendor/lib/modules` and keeping `dtb`, `header`, and size ≤ `96 MB` (`100663296` bytes).
  - Leaves `boot.img` untouched.
- **Pure hybrid output (no Magisk bundled)**
  - `boot.img` stays stock and no `magisk_boot.img` or Magisk APK is bundled.

---

## 🔁 Build via GitHub Actions (Recommended)

1. Open [**Actions**](https://github.com/adrnsyhmstfa/Auto-Installer-Forge/actions) → [**Forge Auto-Installer zip**](https://github.com/adrnsyhmstfa/Auto-Installer-Forge/actions/workflows/forge-auto-installer.yml).
2. Click **Run workflow** and fill in:
   - `rom_zip_url`: **direct link** to a `payload.bin` ROM `.zip` (e.g., **Pixeldrain**, **SourceForge**, or direct CDN — HTML landing pages and **Gofile** links are blocked for `curl` in CI).
   - `device_code`: `taoyao`
   - `device_name`: `Xiaomi 12 Lite 5G`
   - `rom_name`, `rom_maintainer`, `android_ver`, `security_patch_date`, `rom_version`
   - `install_orangefox`: choose `Yes` to integrate **OrangeFox R12.9** into `vendor_boot.img` (using `recovery_zip_url`), or `No` to keep the ROM's built-in recovery.
   - `root_type`: keep `No Root` for pure hybrid output (or choose a KSU/SukiSU manager APK if the ROM kernel already includes it).
   - `format_default`: legacy config value (Recovery installer now always preserves data; run **Format Data** manually in OrangeFox for Clean Flash).
   - `verify_super`: choose `Yes` to extract and SHA-256 verify `super.img` (slower), or `No` (default).
3. Click **Run workflow** and wait for completion.
4. Download the `Auto-Installer_<rom>_FASTBOOT_RECOVERY` artifact from the workflow run.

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

### 🤖 Android Shell (ARM64 / Termux)

Requires **Bash** (e.g., Termux). Make sure the working directory has at least **15–20 GB** of free space (avoid RAM-backed `/tmp` if it is small on your device):

```bash
su -c "mkdir -p /data/local/tmp/Auto-Installer-Forge && cd /data/local/tmp/Auto-Installer-Forge && curl -fSL -o auto_installer https://raw.githubusercontent.com/adrnsyhmstfa/Auto-Installer-Forge/main/auto_installer && chmod +x auto_installer && ./auto_installer"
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
4. Follow the on-screen prompts. The script verifies `product == taoyao` and `unlocked == yes`, checks every `fastboot` command exit status, and aborts before rebooting on error.

### Option 2: Recovery (Without PC)

1. Copy the generated package ZIP to device storage (or use `adb sideload`).
2. Boot into Recovery (OrangeFox / TWRP).
3. Flash the ZIP — it verifies integrity and flashes directly while preserving data (no Volume-key format prompt).
4. For a **Clean Flash**, run **Format Data** manually in Recovery, then reboot.

---

## 🙏 Credits

- Upstream tool: [ArKT-7/Auto-Installer-Forge](https://github.com/ArKT-7/Auto-Installer-Forge)
- `taoyao` reference device tree: `Evolution-X-Devices/device_xiaomi_taoyao` (`bka`)
- `taoyao` OrangeFox Recovery: `@flzrn`
