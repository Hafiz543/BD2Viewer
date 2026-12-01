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

## Mode Online (karakter dari GitHub, tanpa mod)

Selain mod lokal, ada tab **Online** di bawah layar. Tab ini mengambil
daftar karakter langsung dari repo
[Jelosus2/BD2-L2D-Viewer](https://github.com/Jelosus2/BD2-L2D-Viewer)
(web viewer BD2, lisensi MIT) — file `src/utils/character_list.ts`
di repo itu dibaca tiap kali daftar di-refresh, jadi daftar karakter
selalu mengikuti update owner-nya (karakter dan kostum baru muncul
begitu owner menambahkannya).

Cara pakai:

1. Buka tab **Online**. Daftar karakter (nama + kostum + ID) dimuat
   dari GitHub. Kalau tidak ada internet, daftar terakhir yang
   tersimpan ditampilkan dengan label "Offline".
2. Cari karakter lewat kolom search (nama / kostum / ID).
3. Tap karakter. Kalau karakter itu punya lebih dari satu varian
   (Utama / Cutscene / Dating), pilih dulu variannya.
4. Kalau belum tersimpan, aset Spine karakter itu otomatis
   di-download (dialog progress menampilkan MB yang sudah masuk) dan
   **disimpan permanen di HP** (folder dokumen aplikasi, di luar
   folder mod lokal). Setelah itu preview langsung dibuka.
5. Tap lagi karakter yang sama di lain waktu: langsung dibuka dari
   cache, **tanpa download ulang**. Badge "Tersimpan" menandainya.
6. Long-press karakter untuk **Download ulang** (ambil versi terbaru
   dari GitHub) atau **Hapus cache**. Ikon tempat sampah di AppBar
   menghapus semua cache online.

Di preview online, kontrolnya sama seperti preview lokal (animasi,
skin, play/pause, loop, kecepatan, fit, background, screenshot,
tap karakter = animasi).

### Pola URL aset (terbukti, dicek 2026-12-01)

- Daftar: `raw.githubusercontent.com/Jelosus2/BD2-L2D-Viewer/main/src/utils/character_list.ts`
- Aset: `raw.githubusercontent.com/Jelosus2/BD2-L2D-Viewer/main/src/assets/spines/<id>/<spine>.skel` +
  `<spine>.atlas` + PNG yang disebut di atlas. Folder = ID karakter
  (termasuk suffix `_c`, mis. `101101_c`); nama file = field `spine`
  (mis. `char000101`, atau `npc000005` untuk NPC di folder `400056`).
- Cutscene: `<id>/cutscene/<cutscene>.*`. Dating: `<id>/dating/<dating>.*`.
- Contoh nyata yang dicek: Lathel `000101` — `.skel` 225.014 byte,
  `.atlas` 1.862 byte, `.png` 1.343.846 byte, semua HTTP 200.
- Kalau folder `<id>` tidak ketemu, aplikasi mencoba folder
  `<spine>` sebagai fallback; skeleton dicoba `.skel` dulu, lalu
  `.json`.

## Fitur

- Scan folder mod rekursif, thumbnail PNG, status Lengkap/Kurang, ukuran file
- Cari mod, favorit (bintang, tersimpan) + filter "Favorit saja"
- Preview Spine fullscreen: daftar animasi + skin, play/pause, loop,
  kecepatan, fit, ganti background, screenshot
- Tap karakter = animasi sentuh (atau putar ulang animasi aktif)
- Folder mod tersimpan permanen, bisa diperbarui tanpa pilih ulang
- Tab Online: daftar karakter BD2 dari GitHub (selalu update),
  download otomatis + cache permanen (tidak download ulang),
  download ulang / hapus cache per karakter
- Read-only: aplikasi tidak pernah menulis/mengubah file di folder mod

## Batasan

- **Butuh internet saat pertama kali membuka preview**, untuk memuat
  PixiJS + runtime Spine dari CDN (jsDelivr). Setelah itu file mod
  dibaca lokal dari HP.
- Runtime Spine yang dipakai: **Spine 4.2** (PixiJS 7.4.3 +
  `@esotericsoftware/spine-pixi-v7` 4.2.120) dan **Spine 4.1**
  (spine-player 4.1.55). Aplikasi mendeteksi versi dari file
  skeleton dan memilih runtime yang cocok. Sebagian besar aset BD2
  (lokal maupun online) adalah Spine 4.1 — contoh nyata Lathel
  `char000101.skel` terdeteksi `4.1.11`. File `.skel`/`.json` dari
  versi Spine selain 4.1/4.2 kemungkinan tidak tampil — layar preview
  akan menampilkan pesan error yang jelas + gambar PNG statis sebagai
  fallback.
- **Render spine-player 4.1 belum terbukti di HP**: deteksi versi,
  download, dan cache sudah dites (unit test + file asli Lathel),
  tapi animasi 4.1 lewat spine-player baru akan terbukti saat
  dicoba di HP dengan internet. Kalau animasi 4.1 tidak jalan,
  yang tampil adalah pesan error + PNG statis.
- Screenshot di preview spine-player (4.1) bisa menghasilkan gambar
  kosong di sebagian perangkat, karena canvas WebGL tidak selalu
  menyimpan buffer gambarnya. Screenshot di preview Pixi (4.2)
  tidak punya masalah ini.
- Tab Online butuh internet untuk mengambil daftar dan download
  pertama. Aset yang sudah tersimpan bisa dibuka offline.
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
