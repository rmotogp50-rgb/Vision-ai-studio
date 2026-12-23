# VISION AI STUDIO ULTIMATE
Intelligent Editing. Unlimited Creativity. — © 2026 AngkuRiz

## Sudah dibuat (Tahap 1 + potong jeda otomatis)
- Import video, pratinjau, timeline: split, hapus, undo, redo
- Generate Professional Video: membuang jeda hening, lalu mengaktifkan pembersih suara dan penajam warna (dapat diubah)
- Filter warna, transisi fade di sambungan, musik latar yang mengecil saat ada suara
- Subtitle manual per potongan (diketik sendiri, ditempel permanen saat ekspor)
- Proyek tersimpan otomatis dan bisa dibuka kembali
- Ekspor MP4: asli, 9:16, 16:9, 1:1; 480p, 720p, 1080p; progres, batal, validasi, simpan ke Galeri

## Belum dibuat
Subtitle otomatis dari suara, analisis isi video, B-roll, transisi lain, pustaka musik, SFX, motion graphics,
ganti background, multi-track, versi Windows.

## Status pengujian
- Lulus: logika potong jeda dan perintah FFmpeg (`dart run tool/check.dart`, FFmpeg 6.1 di Linux).
- Belum: kompilasi Flutter, uji di HP, ukuran APK. Kompilasi dilakukan oleh GitHub Actions.

## Build dari HP
1. Pastikan seluruh source code sudah berada di branch `main`.
2. Buka tab Actions, pilih **Build APK**, lalu jalankan **Run workflow**.
3. Tunggu proses build sampai hijau.
4. Buka Releases, unduh `VisionAIStudio.apk`, lalu instal.

Jika gagal: buka langkah berwarna merah di Actions dan salin pesan errornya.

## Catatan
- APK ditandatangani kunci debug untuk uji coba. Build baru bisa minta aplikasi lama dihapus dulu,
  dan proyek di dalamnya ikut hilang. AAB belum bisa diunggah ke Play Store.
- Paket FFmpeg "min-gpl" memuat x264 (GPL). Jika aplikasi disebarkan, source code harus dibuka
  sesuai GPL, dan lisensi paten H.264/AAC perlu diperiksa.
