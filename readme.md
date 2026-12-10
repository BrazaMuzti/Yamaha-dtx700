<div align="center">

# 🥁 Yamaha DTX700 Studio & Touch

**Editor Modul Drum, Librarian, External WAV Sampler, & MIDI Studio Lintas Platform untuk Yamaha DTX700**

[![Release](https://img.shields.io/github/v/release/BrazaMuzti/Yamaha-dtx700?style=for-the-badge&logo=github&color=blue)](https://github.com/BrazaMuzti/Yamaha-dtx700/releases)
[![Platform](https://img.shields.io/badge/Platform-Linux%20%7C%20Android%20%7C%20Windows-lightgrey?style=for-the-badge)](#)
[![Built with Flutter](https://img.shields.io/badge/Built%20with-Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![License](https://img.shields.io/badge/License-MIT-green?style=for-the-badge)](#)

[Unduh Rilis Terbaru](#-unduhan--instalasi) • [Fitur Utama](#-fitur-utama) • [Panduan Koneksi](#-panduan-koneksi-midi--usb) • [Kompilasi dari Kode Sumber](#-kompilasi-dari-kode-sumber)

</div>

---

## 📖 Tentang Aplikasi

**Yamaha DTX700 Studio & Touch** adalah aplikasi pendamping modern yang dirancang untuk mempermudah pengelolaan, pengeditan parameter, pencadangan (*backup/bulk dump*), hingga pemrosesan sampel audio (`.WAV`) untuk modul drum elektrik **Yamaha DTX700** langsung dari perangkat desktop maupun ponsel Anda.

---
## 📱 Tangkapan Layar

<img width="300" alt="Yamaha dtx700 1" src="https://github.com/user-attachments/assets/cfef966d-26bb-4bfe-8f11-99e5d1e6c5dd" />
<img width="300" alt="Yamaha dtx700 2" src="https://github.com/user-attachments/assets/a407896f-156f-4a15-97c3-85000756437c" />
<img width="300" alt="Yamaha dtx700 3" src="https://github.com/user-attachments/assets/903d8b4a-dbb7-477c-a03f-5c660c186ae8" />
<img width="300" alt="Yamaha dtx700 4" src="https://github.com/user-attachments/assets/350b924c-06d4-4e8a-983c-8bc7f24ca011" />
<img width="330" alt="Yamaha dtx700 5" src="https://github.com/user-attachments/assets/40995f51-f90e-427f-b5cf-c0f312aaed4d" />
<img width="300" alt="Yamaha dtx700 6" src="https://github.com/user-attachments/assets/f26dfd37-0392-4138-804d-2bccdd1c32a0" />
---

## ✨ Fitur Utama

- 🎛️ **Kit & Pad Editor Lengkap** — Atur pemilihan instrumen (*Voice*), *tuning*, *decay*, *panning*, *volume*, hingga lapisan suara (*Layer Sound*) secara visual dan intuitif.
- 🎚️ **Mixer & Parametric EQ** — Kontrol keseimbangan volume tiap grup instrumen serta pengaturan *Master EQ* dengan tampilan grafik interaktif.
- 🔊 **External WAV Sampler & Audio Converter** — Konversi otomatis file audio `.WAV` ke format yang kompatibel dengan modul DTX700 serta pemicu sampel eksternal secara *real-time*.
- 💾 **Librarian & MIDI Bulk Dump** — Simpan, kelola, ekspor, dan kirim ulang konfigurasi *User Kit* maupun cadangan penuh modul melalui protokol MIDI SysEx.
- 🎯 **Trigger & Hi-Hat Monitor** — Kalibrasi sensitivitas *trigger*, *velocity curve*, dan pantau respons pedal Hi-Hat secara langsung.
- 🎹 **MIDI Monitor, QWERTY Pad & Song Recorder** — Pantau lalu lintas pesan MIDI masuk/keluar, mainkan pad menggunakan keyboard komputer, serta rekam permainan dan latihan Anda.
- 🌐 **Dukungan Multi-Platform** — Tersedia untuk **Linux** (Native & AppImage), **Android** (APK), dan **Windows** (x64 Portable).

---

## 📦 Unduhan & Instalasi

Unduh paket instalasi siap pakai untuk sistem operasi Anda melalui halaman [**GitHub Releases**](https://github.com/BrazaMuzti/Yamaha-dtx700/releases):

| Sistem Operasi | Format File | Cara Menjalankan |
| :--- | :--- | :--- |
| 🐧 **Linux (x86_64)** | `.AppImage` | Jalankan `chmod +x Yamaha_DTX700_Studio-*.AppImage` lalu klik dua kali atau jalankan via terminal. |
| 🤖 **Android** | `.apk` | Instal langsung di perangkat Android (aktifkan *Install from Unknown Sources* jika diminta). |
| 🪟 **Windows (x64)** | `.zip` | Ekstrak arsip ZIP ke folder pilihan Anda, lalu jalankan file `dtx700_app.exe`. |

---

## 🔌 Panduan Koneksi MIDI & USB

1. **Koneksi ke PC (Linux / Windows):**
   - Hubungkan port **USB TO HOST** pada modul Yamaha DTX700 ke komputer menggunakan kabel USB Type-B.
   - Buka aplikasi, lalu pilih port MIDI **Yamaha DTX700** pada bilah status koneksi di bagian atas.
2. **Koneksi ke Android:**
   - Gunakan adaptor **USB OTG** berkualitas baik untuk menghubungkan kabel USB dari modul DTX700 ke ponsel Android.
   - Berikan izin akses perangkat USB MIDI saat muncul notifikasi di layar.

---

## 🛠️ Kompilasi dari Kode Sumber

Pastikan **Flutter SDK** sudah terpasang di sistem Anda sebelum melakukan kompilasi mandiri:

```bash
# 1. Kloning repositori
git clone [https://github.com/BrazaMuzti/Yamaha-dtx700.git](https://github.com/BrazaMuzti/Yamaha-dtx700.git)
cd Yamaha-dtx700/dtx700_app/dtx700_app

# 2. Unduh dependensi Flutter
flutter pub get

# 3. Jalankan atau build sesuai platform target
flutter build linux --release     # Build untuk Linux
flutter build apk --release       # Build untuk Android
flutter build windows --release   # Build untuk Windows
