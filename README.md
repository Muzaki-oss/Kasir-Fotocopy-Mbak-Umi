# Mba Umi POS

Aplikasi kasir dan manajemen usaha **Fotocopy Mba Umi** untuk Android dan Windows.

## Status

Fondasi Tahap 1 dan sebagian master data Tahap 2 telah dibuat:

- Flutter Android dan Windows
- Tema navy/blue dengan layout responsif
- Riverpod dan GoRouter
- Drift/SQLite dengan database lokal terpisah per platform
- Migration awal untuk pengguna, role, permission, dan pengaturan
- Login lokal dengan password hash dan salt
- Dashboard awal
- Master kategori dan produk: tambah, ubah, pencarian, nonaktif/aktif
- Harga dalam integer Rupiah, stok minimum, dan satuan
- Database schema v4 dengan migrasi dari schema sebelumnya
- Alur kasir: katalog, keranjang, tunai/transfer/QRIS, dan konfirmasi transaksi
- Transaksi penjualan memperbarui stok dan stock movement secara atomik
- Snapshot harga dan HPP tersimpan pada item transaksi
- Riwayat dan rincian transaksi
- Pembatalan transaksi khusus owner, dengan alasan, reversal stok, dan ledger audit
- Navbar persisten: sidebar Windows dan navigasi bawah Android

## Menjalankan aplikasi

```powershell
flutter pub get
flutter run -d windows
flutter run -d android
```

## Akun awal

- Username: `owner`
- Password: `123456`

Ganti password segera setelah akun produksi digunakan.

Saat ini stok awal hanya dapat ditetapkan ketika produk dibuat. Perubahan saldo
stok untuk produk yang sudah ada akan melalui modul inventaris agar dapat
memiliki riwayat pergerakan.

Pada layar kasir, tekan `F2` untuk fokus pencarian/scanner dan `F4` untuk membuka
pembayaran. Untuk scanner keyboard-wedge, fokuskan kolom pencarian lalu scan
barcode; scanner perlu mengirim tombol Enter setelah kode.

## Lokasi database

- Windows: direktori application support pengguna
- Android: direktori dokumen aplikasi
- Nama file: `mba_umi_pos.sqlite`

Kedua platform merupakan instalasi mandiri. Tidak ada server, cloud, sinkronisasi, atau pertukaran data otomatis.

## Pengujian

```powershell
dart format lib test
flutter analyze
flutter test
flutter build windows
flutter build apk
```
