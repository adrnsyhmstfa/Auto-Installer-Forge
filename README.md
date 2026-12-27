# ⚡ Auto-Installer-Forge (`taoyao`)

### Mengubah ROM AOSP `taoyao` (Xiaomi 12 Lite 5G) berbasis `payload.bin` (sideload-only) menjadi paket **Hybrid** yang siap di-flash lewat **Fastboot** maupun **Recovery**.

> Fork khusus **`taoyao`** dari [ArKT-7/Auto-Installer-Forge](https://github.com/ArKT-7/Auto-Installer-Forge). Seluruh aset & jalur `nabu` (`fw.zip`, `ramdisk.cpio`, `port/`, `sda19`) telah dihapus agar aman untuk Xiaomi 12 Lite 5G.

---

## ✨ Fitur Utama

- **Payload-only (`payload.bin`) → Hybrid (Fastboot + Recovery)**
  - Mode Fastboot ROM lama diblokir agar tidak mem-flash firmware yang salah.
- **Layout partisi asli `taoyao`** (sesuai `Evolution-X-Devices/device_xiaomi_taoyao` branch `bka`):
  - `super`: `9126805504` bytes
  - Dynamic partition group: `qti_dynamic_partitions_a` / `qti_dynamic_partitions_b` (`9122611200` bytes, `--virtual-ab`)
  - Partisi yang di-flash: `boot`, `dtbo`, `vendor_boot`, `vbmeta`, `vbmeta_system`, `super`
  - UFS block path: `/dev/block/platform/soc/1d84000.ufshc/by-name`
  - Partisi `cust` hanya di-unmount/format saat Clean Flash jika block device tersedia
- **Opsional integrasi OrangeFox R12.9 ke `vendor_boot.img`**
  - Menggabungkan `first_stage_ramdisk`, `fstab.*`, `lib/modules`, dan `vendor/lib/modules` milik ROM di atas ramdisk OrangeFox, sambil menjaga `dtb`, `header`, dan batas ukuran `96 MB` (`100663296` bytes).
  - `boot.img` tetap utuh.
- **Magisk `magisk_boot.img` otomatis** (tanpa hardcode `PREINITDEVICE="sda19"`).

---

## 🔁 Build via GitHub Actions (Paling Mudah)

1. Buka tab [**Actions**](https://github.com/adrnsyhmstfa/Auto-Installer-Forge/actions) → [**Forge Auto-Installer zip**](https://github.com/adrnsyhmstfa/Auto-Installer-Forge/actions/workflows/forge-auto-installer.yml).
2. Klik **Run workflow**, lalu isi:
   - `rom_zip_url`: **direct link** ke file `.zip` ROM berisi `payload.bin` (mis. **Pixeldrain**, **SourceForge**, atau CDN direct download — link halaman HTML / **Gofile** tidak didukung oleh `curl` di CI).
   - `device_code`: `taoyao`
   - `device_name`: `Xiaomi 12 Lite 5G`
   - `rom_name`, `rom_maintainer`, `android_ver`, `security_patch_date`, `rom_version`
   - `install_twrp`: pilih `Yes` untuk menyatukan **OrangeFox R12.9** ke `vendor_boot.img` (default URL diambil dari `recovery_zip_url`), atau `No` untuk memakai recovery bawaan ROM.
3. Klik **Run workflow** dan tunggu selesai.
4. Unduh artifact `<rom>_FASTBOOT_RECOVERY` dari halaman hasil run.

---

## 💻 Build Lokal

### 🐧 Linux

```bash
git clone https://github.com/adrnsyhmstfa/Auto-Installer-Forge.git
cd Auto-Installer-Forge
chmod +x auto_installer.sh
bash ./auto_installer.sh /path/ke/ROM.zip
```

### 🪟 Windows (PowerShell)

```powershell
git clone https://github.com/adrnsyhmstfa/Auto-Installer-Forge.git
cd Auto-Installer-Forge
.\auto_installer.ps1
```

### 🤖 Android Shell (ARM64 / Root)

```bash
su -c "cd / && mkdir -p /tmp/Auto-Installer-Forge && cd /tmp/Auto-Installer-Forge && curl -sSL -o auto_installer https://raw.githubusercontent.com/adrnsyhmstfa/Auto-Installer-Forge/main/auto_installer && chmod +x auto_installer && ./auto_installer"
```

---

## ⚡ Cara Flash Paket Hybrid

### Opsi 1: Fastboot (Dengan PC)

1. Boot `taoyao` ke mode **Fastboot** (`Power + Volume Down`), hubungkan ke PC.
2. Ekstrak hasil artifact.
3. Jalankan script sesuai OS:
   - **Windows:**
     - `install_<rom>_windows.bat` *(clean flash / hapus data)*
     - `update_<rom>_windows.bat` *(update / simpan data)*
   - **Linux:**
     - `bash ./install_<rom>_linux.sh` *(clean flash / hapus data)*
     - `bash ./update_<rom>_linux.sh` *(update / simpan data)*
4. Ikuti instruksi di layar. Script memverifikasi `product == taoyao` dan bootloader `unlocked == yes`.

### Opsi 2: Recovery (Tanpa PC)

1. Salin ZIP hasil paket ke penyimpanan perangkat (atau gunakan `adb sideload`).
2. Boot ke Recovery (OrangeFox / TWRP).
3. Flash ZIP → pilih opsi **Dirty / Clean Flash** dan **Root** dengan tombol Volume.
4. Reboot setelah selesai.

---

## 🙏 Kredit

- Upstream tool: [ArKT-7/Auto-Installer-Forge](https://github.com/ArKT-7/Auto-Installer-Forge)
- Device tree referensi `taoyao`: `Evolution-X-Devices/device_xiaomi_taoyao` (`bka`)
- OrangeFox Recovery `taoyao`: `ammarbahtiarasli`
