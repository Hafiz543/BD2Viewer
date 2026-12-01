# BD2 Viewer

Viewer mod **BrownDust 2** untuk Android — cuma buat **lihat** animasi mod
Spine, tanpa install, tanpa repack, tanpa ubah file game.

Terinspirasi fitur preview di
[BDroid_X](https://github.com/Ark-Repoleved/BDroid_X), tapi aplikasi ini
dibangun dari nol (Flutter) dan fokus hanya ke preview.

## Cara pakai

1. Buka aplikasi, tekan **Pilih Folder Mod**, pilih folder tempat kamu
   menyimpan mod.
2. Folder itu **disimpan permanen** — lain kali buka aplikasi, daftar mod
   langsung muncul tanpa pilih folder lagi.
3. Tekan **Perbarui** (ikon refresh) untuk scan ulang folder yang sama
   setelah kamu tambah/hapus mod. Tekan ikon folder untuk **Ganti Folder**.
4. Tap satu mod untuk membuka preview fullscreen.
5. Di preview, **ketuk karakternya** untuk menjalankan animasi sentuh —
   seperti mengetuk karakter di dalam game. Kalau mod itu tidak punya
   animasi sentuh, animasi yang sedang dipilih diputar ulang.
6. Atur dari panel bawah: pilih **Animasi**, pilih **Skin**, Play/Pause,
   **Loop**, kecepatan **0.25x–2x**, tombol **Fit**, dan background
   **Gelap / Terang / Grid**. Tombol kamera menyimpan screenshot frame
   ke folder Download.

Ada juga tombol **Buka 1 File** — pilih satu file `.skel`/`.json`
langsung, aplikasi mencari `.atlas`/`.png` se-nama di folder yang sama
dan langsung membuka preview.

## Struktur folder mod

```
📁 Mods/
├── 📁 Lathel_DarkKnight/
│   ├── char000104.skel      (atau .json)
│   ├── char000104.atlas
│   └── char000104.png
└── 📁 Mod_Lain/
    └── ...
```

Satu mod = satu file skeleton (`.skel` atau `.json`) + `.atlas` + `.png`
dengan **nama yang sama persis** di folder yang sama. Nama file sebaiknya
huruf kecil semua. Mod yang atlas/png-nya hilang tetap muncul di daftar
dengan status **Kurang: .atlas / .png**.

## Fitur

- Scan folder mod rekursif, thumbnail PNG, status Lengkap/Kurang, ukuran file
- Cari mod, favorit (bintang, tersimpan) + filter "Favorit saja"
- Preview Spine fullscreen: daftar animasi + skin, play/pause, loop,
  kecepatan, fit, ganti background, screenshot
- Tap karakter = animasi sentuh (atau putar ulang animasi aktif)
- Folder mod tersimpan permanen, bisa diperbarui tanpa pilih ulang
- Read-only: aplikasi tidak pernah menulis/mengubah file di folder mod

## Batasan

- **Butuh internet saat pertama kali membuka preview**, untuk memuat
  PixiJS + runtime Spine dari CDN (jsDelivr). Setelah itu file mod
  dibaca lokal dari HP.
- Runtime Spine yang dipakai adalah **Spine 4.2** (PixiJS 7.4.3 +
  `@esotericsoftware/spine-pixi-v7` 4.2.120). File `.skel`/`.json` dari
  versi Spine lain kemungkinan tidak tampil — layar preview akan
  menampilkan pesan error yang jelas + gambar PNG statis sebagai fallback.
- Preview butuh file `.atlas` dan `.png` se-nama dengan skeleton.
  Kalau tidak ada, animasi tidak bisa tampil.

## Build

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

Build otomatis lewat GitHub Actions (`.github/workflows/build-apk.yml`)
setiap push ke `main`.
