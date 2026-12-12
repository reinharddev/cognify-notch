# Cognify Notch

> **Catatan (2026-12-13):** Cognify kini bagian dari Nusaforma Technologies ([cognify.nusaforma.com](https://cognify.nusaforma.com)). Kode sumber versi sampai 1.4.0 berlisensi AGPL-3.0 dan tetap tersedia di repo ini beserta tag rilisnya. **Versi berikutnya tidak dipublikasikan kodenya.** Repo ini tetap menjadi tempat rilis dan pembaruan app. Versi yang sudah dirilis tidak berubah lisensinya.
>
> **Note:** Source code up to version 1.4.0 is licensed under AGPL-3.0 and stays available in this repository and its release tags. **Later versions are not published as source.** This repository remains the home of releases and app updates; the license of versions already released does not change.

Notch ala Dynamic Island untuk MacBook: arahkan kursor ke notch, lalu notch membuka panel berisi lagu yang sedang diputar, agenda dan rapat, catatan cepat dan rekam suara, riwayat clipboard, tray file, timer belajar, cermin kamera, dan pintasan. Antarmuka app berbahasa Inggris. Semua berjalan di Mac kamu; tidak ada akun dan tidak ada data yang dikirim ke pembuatnya.

**[Unduh versi terbaru (DMG)](https://github.com/reinharddev/cognify-notch/releases/latest)** · macOS 13 atau lebih baru · Apple Silicon dan Intel

Situs: [cognify.nusaforma.com/notch](https://cognify.nusaforma.com/notch/) (sumbernya di `site/notch/` pada project Cognify; alamat lama reinharddev.github.io/cognify-notch dialihkan ke sana).

Cognify Notch adalah bagian dari Cognify, aplikasi catatan dan belajar berbasis AI yang berjalan offline. Versi ini berdiri sendiri: tidak perlu memasang Cognify.

## Fitur

| Fitur | Keterangan |
|---|---|
| Lagu & video | Spotify, Apple Music, YouTube, VLC, dan lainnya. Putar, jeda, ganti lagu, acak, ulangi; geser dua jari di notch untuk lagu berikutnya. Judul lagu baru muncul di sisi kiri notch. |
| Volume & output | Slider volume di kartu lagu; ikon speaker untuk memilih output (speaker Mac, AirPods, monitor). |
| Equalizer | Batang mengikuti suara yang diputar: kiri nada rendah, kanan nada tinggi. |
| Agenda & rapat | Acara hari ini dan besok dari app Kalender. Rapat Zoom, Google Meet, Teams, atau Webex punya tombol Gabung, dan notch terbuka sendiri 5 menit sebelum rapat mulai. |
| Catatan cepat | Tulis satu baris, tekan Enter. Tersimpan di tab Catatan. Tombol mikrofon mengubah suara jadi teks di Mac ini. |
| Clipboard | Teks, tautan, dan gambar yang terakhir di-copy; klik untuk copy lagi. Isi dari pengelola kata sandi dilewati. |
| Apple Intelligence (opsional) | Usulan pengingat untuk kalimat seperti "after dinner", alarm dan timer dari satu kalimat, pecah tugas jadi langkah, aksi catatan (ringkas, judul, rapikan dikte, checklist, ambil tugas), hitungan berbentuk kalimat, acara kalender dari catatan, ringkasan hari di Agenda, dan usulan nama file di rak. Tidak ada yang tersimpan tanpa persetujuan. Mati sampai dinyalakan di Pengaturan > Features > AI. Butuh macOS 26, Apple silicon, dan Apple Intelligence; model bawaan macOS jalan di Mac ini. Bahasa Indonesia tidak didukung model. |
| Tray | Seret file ke notch untuk diparkir sementara: seret keluar, AirDrop, ganti nama. File tetap di tempat aslinya. |
| Jaga tetap menyala | Halaman Tools: layar dan Mac tidak tidur selama 30 menit, 1 jam, atau sampai dimatikan. Sisa waktunya tampil di notch. |
| Teks dari layar | Halaman Tools, Copy text: blok area mana pun (video, gambar, PDF hasil pindai), teksnya masuk clipboard. Dikenali di Mac ini. Pemakaian pertama bisa memakan puluhan detik karena macOS menyiapkan modelnya; sesudahnya sekejap. |
| Pengambil warna | Halaman Tools, Pick color: klik satu piksel, kode hex-nya masuk clipboard. |
| Scan QR dari layar | Halaman Tools, Scan QR: blok kode QR di slide atau video, isinya tersalin dan ditampilkan. Tautannya tidak dibuka otomatis. |
| Bersih-bersih keyboard | Halaman Tools, Clean keyboard: keyboard ditahan dan layar digelapkan. Keluar hanya dengan menahan tombol di layar; tidak ada batas waktu. Tombol daya tidak tertahan. |
| Screenshot ke rak | Screenshot baru otomatis masuk Tray (file tetap di tempatnya; rak menyimpan 12 yang terbaru). Bawaan mati. |
| Mikrofon & kamera dipakai | Notch tertutup menampilkan "Mic on", "Camera on", atau "Muted". Tombol Mute di halaman Tools membisukan input Mac untuk semua app; tombol bisu di Zoom atau Meet tidak ikut berubah. |
| Timer belajar | Durasi bisa diatur (25/5, 50/10, 90/15, atau sendiri), jumlah sesi per hari. |
| Cermin | Pratinjau kamera depan. Kamera hanya menyala saat tab Cermin dibuka dan tidak merekam. |
| Pintasan | Jalankan Siri Shortcuts dengan satu klik. |
| Volume & kecerahan | Perubahan ditampilkan di notch. |
| Baterai & charger | Muncul saat charger dicolok atau dicabut, dan saat baterai tinggal 20% dan 10%. |
| AirPods & headphone | Nama dan baterai perangkat muncul saat suara pindah ke perangkat Bluetooth. |
| Progress download | File yang sedang diunduh ke folder Downloads tampil di notch beserta persennya. |
| Shortcut keyboard | ⌃⌥N (bisa diganti) membuka notch dan langsung bisa mengetik. Esc atau klik di luar notch menutupnya. |

Pengaturan ada di ikon notch di menu bar: nyalakan atau matikan tiap fitur, buka saat Mac dinyalakan, dan periksa update. Jendela Pengaturan (⌘,) mengatur ukuran panel, jeda hover, shortcut, dan urutan tab. Update dipasang otomatis lewat [Sparkle](https://sparkle-project.org).

## Izin macOS

| Izin | Dipakai untuk | Jika ditolak |
|---|---|---|
| Kalender | Agenda | Agenda kosong |
| Kamera | Cermin | Cermin tidak tampil |
| Audio dari app lain | Equalizer | Batang bergerak sebagai animasi biasa |
| Mikrofon & Pengenalan Ucapan | Rekam suara | Tombol mikrofon menampilkan pesan izin |
| Aksesibilitas | Bersih-bersih keyboard | Layar tidak digelapkan; notch meminta izinnya |
| Rekam Layar | Teks dan QR dari layar | Copy text dan Scan QR menampilkan pesan izin; setelah diizinkan, buka ulang app |
| Folder Desktop atau Documents | Screenshot ke rak (folder tujuan screenshot) | Screenshot tidak masuk rak |

Suara hanya diubah menjadi tinggi batang di memori; tidak direkam, disimpan, atau dikirim.

## Cara kerja "lagu yang sedang diputar"

Sejak macOS 15.4, Apple hanya mengizinkan program milik Apple membaca lagu yang sedang diputar. Cognify Notch memuat library kecil (`Sources/CognifyMedia`) ke `/usr/bin/perl`, cara yang juga dipakai Boring Notch. Jika Apple menutup celah ini, bagian lagu disembunyikan dan fitur lain tetap berjalan.

## Build sendiri

Butuh Xcode 15 atau lebih baru.

```bash
./build.sh 1.0.0 --no-notarize
```

Hasilnya `dist/Cognify Notch.app` dan `dist/Cognify-Notch-1.0.0.dmg`. Tanpa sertifikat Developer ID, app ditandatangani ad-hoc: buka pertama kali dengan klik kanan, lalu Buka.

## Lisensi

[AGPL-3.0](LICENSE). Sparkle berlisensi MIT.
