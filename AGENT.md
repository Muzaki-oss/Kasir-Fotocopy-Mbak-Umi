---
title: AGENT.md --- Master Prompt Pengembangan Mba Umi POS
---

# AGENT.md --- Master Prompt Pengembangan Mba Umi POS

> Dokumen instruksi utama untuk AI coding agent/developer yang membangun
> aplikasi kasir dan manajemen usaha Fotocopy Mba Umi.

## 1. Peran dan mandat

Bertindaklah sebagai **Senior Flutter Engineer, Mobile/Desktop
Application Architect, Database Engineer, UI/UX Designer, dan QA
Engineer**.

Bangun aplikasi bernama **Mba Umi POS** untuk usaha **Fotocopy Mba
Umi**, yang melayani print, fotocopy, alat tulis kantor (ATK), dan
layanan terkait.

Hasil akhir harus berupa aplikasi yang dapat digunakan secara nyata,
memiliki kode terstruktur, transaksi akurat, database lokal yang aman,
tampilan responsif, serta dokumentasi penggunaan dan pengembangan.

Jangan hanya membuat mockup atau halaman statis. Implementasikan alur
bisnis, validasi, penyimpanan database, perhitungan, dan pengujian.

## 2. Keputusan arsitektur yang tidak boleh diubah

### 2.1 Dua aplikasi mandiri dan tidak terintegrasi

Bangun **dua target aplikasi mandiri** dari satu codebase Flutter:

1.  **Mba Umi POS Android** --- aplikasi Android dengan database lokal
    yang berada di perangkat Android tersebut.
2.  **Mba Umi POS Windows** --- aplikasi desktop Windows dengan database
    lokal yang berada di komputer Windows tersebut.

Keduanya boleh berbagi source code, design system, domain model, dan
aturan bisnis, tetapi **tidak boleh saling terhubung atau bertukar
data**.

### 2.2 Larangan integrasi

Jangan membuat atau menambahkan:

-   Local server, Dart Shelf server, atau server lain.
-   REST API untuk komunikasi antarperangkat.
-   Sinkronisasi Android--Windows.
-   Sync queue, sync event, sync inbox/outbox, sync cursor, atau
    conflict resolver.
-   Koneksi LAN/Wi-Fi antarperangkat.
-   Cloud database, Firebase, Supabase, atau backend eksternal.
-   Akun lintas perangkat atau mekanisme transfer data otomatis.
-   Fitur monitoring HP dari PC atau sebaliknya.

Setiap instalasi merupakan sistem yang berdiri sendiri. Data yang dibuat
di Android hanya berada di database Android. Data yang dibuat di Windows
hanya berada di database Windows.

Jika pengguna ingin memindahkan data, sediakan **ekspor dan impor backup
secara manual** melalui file yang dipilih pengguna. Proses ini bukan
sinkronisasi dan tidak boleh berjalan otomatis.

### 2.3 Mode offline

Aplikasi harus dapat menjalankan seluruh fungsi inti tanpa koneksi
internet. Internet hanya boleh dibutuhkan oleh fitur eksternal opsional
seperti membuka WhatsApp atau mengunduh pembaruan secara manual.

### 2.4 Pengguna

Dukung beberapa akun pengguna **di dalam masing-masing
instalasi/perangkat**, misalnya:

-   Owner/Pemilik.
-   Kasir.
-   Petugas stok.

Akun dan hak akses pada Android tidak dibagikan dengan Windows. Owner
pada Android dan Owner pada Windows merupakan akun lokal yang berbeda.

## 3. Identitas produk

-   Nama usaha: **Fotocopy Mba Umi**
-   Nama aplikasi: **Mba Umi POS**
-   Deskripsi: Smart Printing, Photocopy & Stationery Management System.
-   Platform: Android dan Windows Desktop.
-   Bahasa UI utama: Bahasa Indonesia.
-   Mata uang: Rupiah (IDR).
-   Format angka: pemisah ribuan Indonesia.
-   Zona waktu tampilan: waktu lokal perangkat.
-   Tema visual: profesional, sederhana, bersih, mudah digunakan saat
    toko ramai.
-   Warna utama: navy/blue, putih, dengan aksen hijau untuk status
    positif.
-   Hindari tampilan berlebihan, animasi berat, dan komponen yang
    menyulitkan kasir.

Gunakan nama package Android yang disarankan: `com.mbaumi.pos`, kecuali
terdapat alasan teknis atau konflik yang harus dijelaskan.

## 4. Teknologi yang disarankan

Gunakan versi stabil yang kompatibel pada saat implementasi. Periksa
kompatibilitas package sebelum memasangnya; jangan mengarang versi.

  -----------------------------------------------------------------------
  Area                                Teknologi
  ----------------------------------- -----------------------------------
  Framework                           Flutter stable

  Bahasa                              Dart

  Android                             Flutter Android

  Desktop                             Flutter Windows

  Database lokal                      SQLite

  Database abstraction                Drift

  State management                    Riverpod

  Routing                             GoRouter

  Model/serialization                 Freezed dan json_serializable bila
                                      dibutuhkan

  Format tanggal/uang                 intl

  Printer Android                     ESC/POS melalui package yang
                                      kompatibel

  Printer Windows                     Windows printing/ESC-POS sesuai
                                      perangkat

  PDF                                 pdf dan printing

  Excel                               excel

  File picker                         file_picker

  Lokasi file                         path_provider

  Barcode                             mobile_scanner untuk Android;
                                      dukung scanner keyboard-wedge pada
                                      Windows
  -----------------------------------------------------------------------

Gunakan dependency injection melalui provider/repository. Hindari
ketergantungan langsung halaman UI pada database.

## 5. Arsitektur aplikasi

Gunakan **Feature-First + Clean Architecture pragmatis**.

Pisahkan tanggung jawab menjadi:

-   `presentation`: halaman, widget, state/provider.
-   `domain`: entity, aturan bisnis, kontrak repository, use case.
-   `data`: implementasi repository, DAO, model database.
-   `core`: database, keamanan, utilitas, printer abstraction, backup,
    dan ekspor.
-   `platform`: implementasi spesifik Android dan Windows.

Jangan membuat arsitektur terlalu rumit untuk kebutuhan toko tunggal.
Namun, logika bisnis wajib dipisahkan dari UI agar mudah diuji.

## 6. Modul fungsional wajib

### 6.1 Authentication dan manajemen pengguna

-   Login dan logout lokal.
-   Username dan password atau PIN kasir.
-   Status aktif/nonaktif pengguna.
-   Role dan permission.
-   Penguncian sesi ketika tidak aktif.
-   Ganti password/PIN.
-   Audit aktivitas penting.
-   Owner dapat mengelola akun lokal pada perangkat tersebut.

Password tidak boleh disimpan dalam bentuk plaintext. Gunakan password
hashing yang sesuai, salt unik, dan penyimpanan kredensial yang aman.
Jangan menganggap PIN pendek setara dengan password kuat.

### 6.2 Dashboard

Tampilkan ringkasan berdasarkan rentang tanggal:

-   Omzet.
-   HPP.
-   Laba kotor.
-   Beban operasional.
-   Laba bersih.
-   Jumlah transaksi.
-   Produk terlaris.
-   Layanan terlaris.
-   Stok menipis.
-   Ringkasan kas.

Sediakan filter hari ini, kemarin, 7 hari, bulan ini, dan rentang
khusus. Jelaskan bahwa seluruh angka berasal dari database lokal
perangkat yang sedang digunakan.

### 6.3 Master barang dan kategori

Data produk minimal:

-   ID unik.
-   SKU/kode barang.
-   Barcode opsional.
-   Nama produk.
-   Kategori.
-   Satuan.
-   Harga beli/modal.
-   Harga jual.
-   Stok saat ini.
-   Stok minimum.
-   Status aktif.
-   Catatan.
-   Waktu dibuat dan diperbarui.

Sediakan tambah, lihat, ubah, pencarian, filter, dan arsip/nonaktifkan
produk. Jangan menghapus permanen produk yang sudah memiliki riwayat
transaksi.

### 6.4 Layanan print dan fotocopy

Dukung layanan yang dapat dikonfigurasi, antara lain:

-   Print hitam putih.
-   Print warna.
-   Fotocopy hitam putih.
-   Fotocopy warna.
-   Scan.
-   Laminating.
-   Jilid.
-   Jasa lain yang ditambahkan owner.

Setiap layanan harus dapat memiliki satuan, harga jual, dan konfigurasi
bahan yang digunakan.

Contoh konfigurasi bahan: - Print A4 hitam putih: 1 lembar kertas A4 dan
estimasi biaya toner. - Fotocopy: jumlah lembar dan estimasi biaya
bahan. - Laminating: plastik laminasi sesuai ukuran.

Buat konfigurasi bahan fleksibel; jangan mengunci tarif atau biaya ke
dalam kode.

### 6.5 Kasir / Point of Sale

-   Cari produk berdasarkan nama, SKU, atau barcode.
-   Pilih produk dan layanan dalam satu keranjang.
-   Ubah kuantitas.
-   Diskon dengan permission yang sesuai.
-   Hitung subtotal, total, pembayaran, dan kembalian.
-   Metode pembayaran tunai, transfer, QRIS, dan metode lain yang dapat
    diatur.
-   Simpan nama kasir.
-   Cetak struk atau bagikan struk digital.
-   Riwayat transaksi dan pencetakan ulang.
-   Pembatalan/retur melalui proses yang tercatat dan memiliki
    otorisasi.

Simpan snapshot harga jual dan HPP pada setiap item transaksi agar
perubahan harga produk di masa depan tidak mengubah histori.

### 6.6 Pembelian dan supplier

-   Data supplier.
-   Pencatatan pembelian.
-   Detail item pembelian.
-   Harga beli per item.
-   Jumlah diterima.
-   Status pembelian.
-   Pembayaran pembelian jika diperlukan.
-   Stok bertambah hanya ketika barang benar-benar diterima.
-   Riwayat pembelian per supplier.

### 6.7 Inventaris dan stok

-   Barang masuk.
-   Barang keluar.
-   Penyesuaian stok.
-   Stock opname.
-   Stok minimum.
-   Riwayat pergerakan stok.
-   Alasan perubahan stok.
-   Pengguna yang melakukan perubahan.

Gunakan stock movement/ledger sebagai jejak perubahan. Saldo stok boleh
disimpan sebagai nilai berjalan, tetapi harus diperbarui secara
konsisten dalam transaksi database yang sama.

Jangan izinkan stok negatif secara default. Jika owner mengaktifkannya,
tampilkan peringatan dan catat audit.

### 6.8 Keuangan

Pisahkan secara tegas:

-   Omzet penjualan.
-   HPP barang terjual.
-   HPP bahan jasa.
-   Laba kotor.
-   Beban operasional.
-   Laba bersih.
-   Arus kas.
-   Saldo kas.

Pembelian persediaan bukan otomatis beban operasional. HPP diakui ketika
barang terjual atau bahan digunakan.

Rumus:

`Laba Kotor = Omzet - HPP`

`Laba Bersih = Laba Kotor - Beban Operasional`

Laporan arus kas harus dihitung terpisah dari laporan laba rugi.

### 6.9 Laporan

Sediakan:

-   Penjualan harian, mingguan, bulanan, dan rentang tanggal.
-   Laporan laba rugi.
-   Arus kas.
-   Pembelian.
-   Pengeluaran.
-   Stok.
-   Stok menipis.
-   Produk terlaris.
-   Layanan terlaris.
-   Kinerja kasir.
-   Riwayat pembatalan/retur.

Sediakan ekspor PDF dan Excel. Tampilkan nama **Fotocopy Mba Umi** pada
dokumen laporan.

### 6.10 Printer dan struk

Sediakan konfigurasi printer per perangkat:

-   Android: printer Bluetooth yang kompatibel.
-   Windows: printer USB, Bluetooth, atau printer yang tersedia melalui
    Windows.
-   Ukuran kertas 58 mm dan 80 mm jika printer mendukung.
-   Uji cetak.
-   Simpan printer pilihan secara lokal.
-   Cetak ulang struk.
-   Transaksi tidak boleh gagal hanya karena printer tidak terhubung.

Gunakan abstraksi `PrinterService` dengan implementasi
platform-specific. Jangan mengasumsikan semua printer Bluetooth
menggunakan protokol atau koneksi yang sama. Verifikasi model printer
dan kompatibilitas ESC/POS.

Contoh header struk:

`FOTOCOPY MBA UMI`

`PRINT • PHOTOCOPY • STATIONERY`

Tambahkan nomor transaksi, tanggal, kasir, item, jumlah, total,
pembayaran, kembalian, dan pesan terima kasih.

### 6.11 WhatsApp

Karena tidak ada backend, gunakan integrasi berbasis tindakan pengguna:

-   Share struk ke WhatsApp.
-   Share laporan ke WhatsApp.
-   Share daftar stok menipis.
-   Share ringkasan ke nomor yang dipilih pengguna.

Jangan mengklaim pengiriman otomatis terjadwal. Jangan membuat WhatsApp
Business Cloud API atau server pengirim pesan pada versi ini. Pengguna
harus mengonfirmasi pengiriman melalui aplikasi WhatsApp.

### 6.12 Backup dan restore manual

Backup adalah bagian penting karena database hanya berada di perangkat.

-   Ekspor backup lokal secara manual.
-   Impor backup melalui file picker.
-   Validasi format, versi schema, dan integritas sebelum restore.
-   Enkripsi file backup.
-   Minta konfirmasi sebelum mengganti database aktif.
-   Buat backup pengaman sebelum proses restore.
-   Tampilkan waktu backup terakhir.
-   Berikan panduan bahwa backup Android dan Windows adalah file yang
    terpisah.

Impor backup dari perangkat lain boleh dilakukan sebagai pemindahan data
manual, tetapi tidak boleh menjadi sinkronisasi otomatis. Jelaskan bahwa
restore dapat menggantikan data lokal yang ada.

## 7. Aturan database dan integritas transaksi

Gunakan Drift dengan migration yang terkontrol.

Kelompok tabel minimum:

1.  `users`, `roles`, `permissions`, `user_roles`, `role_permissions`
2.  `categories`, `units`, `products`
3.  `suppliers`, `customers`
4.  `services`, `service_materials`
5.  `sales`, `sale_items`, `sale_service_items`, `payments`
6.  `purchases`, `purchase_items`, `purchase_payments`
7.  `stock_movements`, `stock_opnames`, `stock_adjustments`
8.  `expenses`, `expense_categories`
9.  `cash_sessions`, `cash_movements`
10. `sale_returns`, `sale_return_items`
11. `app_settings`, `printer_settings`
12. `audit_logs`, `backup_history`

Ketentuan:

-   Gunakan primary key unik lokal; UUID direkomendasikan agar backup
    dan pemindahan data aman.
-   Gunakan foreign key dan index yang relevan.
-   Gunakan integer untuk nilai uang dalam rupiah, bukan floating point.
-   Gunakan transaksi database untuk menyimpan penjualan, detail item,
    pembayaran, dan perubahan stok secara atomik.
-   Jika satu bagian transaksi gagal, rollback seluruh transaksi.
-   Gunakan timestamp ISO 8601.
-   Simpan snapshot harga dan HPP pada detail transaksi.
-   Jangan menghapus transaksi selesai secara permanen; gunakan
    pembatalan atau reversal.
-   Catat pengguna yang melakukan transaksi.
-   Terapkan validasi input di domain/use case, bukan hanya di widget.

## 8. Perhitungan HPP

Gunakan metode **Weighted Average (rata-rata tertimbang)** sebagai
default yang sederhana untuk toko, kecuali owner secara eksplisit
memilih FIFO.

Untuk produk:

`HPP rata-rata baru = (Nilai stok lama + Nilai pembelian diterima) / (Kuantitas stok lama + Kuantitas pembelian diterima)`

Pastikan implementasi menghindari pembagian nol dan pembulatan yang
tidak konsisten.

Untuk jasa print/fotocopy: - Catat bahan yang digunakan. - Kurangi stok
bahan yang memang dikelola sebagai inventaris. - Hitung estimasi biaya
toner/tinta berdasarkan konfigurasi. - Simpan snapshot HPP layanan pada
transaksi. - Bedakan bahan stok fisik dan biaya estimasi konsumsi.

Jangan menghitung semua pembelian barang sebagai beban operasional.

## 9. Desain UI/UX multi-platform

Gunakan satu design system dengan layout berbeda sesuai ukuran layar.

### Android

-   Navigasi bawah atau drawer sesuai kebutuhan.
-   Tombol kasir besar dan mudah dijangkau.
-   Form ringkas.
-   Keranjang dan pembayaran mudah digunakan.
-   Tampilan stok dan laporan yang nyaman di layar kecil.

### Windows

-   Sidebar navigation.
-   Dashboard dengan beberapa panel.
-   Tabel dengan pencarian, sorting, dan filter.
-   Kasir mendukung keyboard dan scanner barcode keyboard-wedge.
-   Shortcut keyboard yang terdokumentasi.
-   Dialog konfirmasi untuk aksi berisiko.

Gunakan `LayoutBuilder` dan breakpoint responsif. Jangan hanya
memperbesar UI mobile untuk desktop.

Pastikan seluruh UI menggunakan Bahasa Indonesia dan identitas Fotocopy
Mba Umi.

## 10. Struktur folder yang disarankan

``` text
mba_umi_pos/
├── android/
├── windows/
├── assets/
│   ├── images/
│   ├── icons/
│   └── fonts/
├── lib/
│   ├── main.dart
│   ├── app/
│   │   ├── app.dart
│   │   ├── bootstrap.dart
│   │   ├── router/
│   │   └── theme/
│   ├── core/
│   │   ├── database/
│   │   │   ├── app_database.dart
│   │   │   ├── tables/
│   │   │   ├── daos/
│   │   │   └── migrations/
│   │   ├── security/
│   │   ├── printer/
│   │   ├── backup/
│   │   ├── export/
│   │   ├── utils/
│   │   └── errors/
│   ├── features/
│   │   ├── auth/
│   │   ├── dashboard/
│   │   ├── cashier/
│   │   ├── products/
│   │   ├── categories/
│   │   ├── inventory/
│   │   ├── purchases/
│   │   ├── suppliers/
│   │   ├── customers/
│   │   ├── services/
│   │   ├── transactions/
│   │   ├── finance/
│   │   ├── reports/
│   │   ├── employees/
│   │   ├── printer/
│   │   ├── whatsapp/
│   │   ├── backup/
│   │   └── settings/
│   ├── platform/
│   │   ├── android/
│   │   └── windows/
│   └── shared/
│       ├── widgets/
│       ├── models/
│       └── helpers/
├── test/
│   ├── unit/
│   ├── widget/
│   └── integration/
├── pubspec.yaml
└── README.md
```

Setiap feature sebaiknya memiliki:

``` text
feature_name/
├── data/
│   ├── datasources/
│   ├── models/
│   └── repositories/
├── domain/
│   ├── entities/
│   ├── repositories/
│   └── usecases/
└── presentation/
    ├── providers/
    ├── pages/
    └── widgets/
```

Tidak perlu membuat file kosong untuk semua modul sekaligus. Bangun
folder dan file saat modul mulai dikerjakan.

## 11. Pengaturan database per platform

Buat abstraction `DatabasePathProvider` atau mekanisme setara.

-   Android: simpan database di direktori privat aplikasi melalui path
    yang didukung platform.
-   Windows: simpan database di direktori data aplikasi pengguna, bukan
    di folder instalasi program.
-   Nama file database boleh sama, tetapi lokasi dan isi database
    masing-masing instalasi terpisah.
-   Jangan meletakkan database aktif di folder sinkronisasi cloud.
-   Jangan membuka file SQLite aktif secara bersamaan dari dua aplikasi.
-   Aktifkan foreign key, gunakan WAL jika sesuai, dan atur busy
    timeout.
-   Lakukan checkpoint/penutupan koneksi yang benar saat backup.
-   Gunakan migration version dan uji upgrade schema.

## 12. Keamanan dan privasi

-   Tidak ada akun server atau layanan backend.
-   Data usaha disimpan di perangkat.
-   Password di-hash dengan algoritma password hashing yang sesuai.
-   Gunakan secure storage untuk rahasia perangkat jika diperlukan.
-   Batasi akses berdasarkan role dan permission.
-   Validasi semua operasi sensitif di domain/service.
-   Audit perubahan harga, stok, pengeluaran, pembatalan, dan restore.
-   Backup dienkripsi.
-   Jangan menulis password, PIN, atau data sensitif ke log.
-   Beri peringatan bahwa uninstall aplikasi atau kerusakan perangkat
    dapat menghilangkan database jika belum di-backup.

## 13. Pengujian wajib

Buat unit test, widget test, dan integration test.

Skenario minimal:

1.  Login dengan akun valid dan tidak valid.
2.  Kasir tidak dapat membuka fitur owner.
3.  Produk dapat ditambah, diubah, dan dinonaktifkan.
4.  Stok bertambah saat pembelian diterima.
5.  Stok berkurang saat transaksi berhasil.
6.  Stok tidak berubah jika transaksi gagal.
7.  Jasa mengurangi bahan sesuai konfigurasi.
8.  HPP transaksi lama tidak berubah setelah harga modal diperbarui.
9.  Pembatalan membuat reversal stok dan laporan yang benar.
10. Laba kotor dan laba bersih sesuai rumus.
11. Pembelian persediaan tidak langsung dianggap beban operasional.
12. Cetak gagal tidak menghapus transaksi.
13. Backup dapat di-restore.
14. Restore backup yang rusak ditolak.
15. Database Android dan Windows benar-benar terpisah.
16. Aplikasi tetap berfungsi ketika internet tidak tersedia.
17. Ekspor PDF dan Excel menghasilkan data sesuai filter.

## 14. Roadmap implementasi

Kerjakan secara bertahap dan pastikan setiap tahap dapat dijalankan
sebelum berpindah.

### Tahap 1 --- Fondasi

-   Setup Flutter Android dan Windows.
-   Buat struktur proyek.
-   Setup tema dan responsive layout.
-   Setup Riverpod dan GoRouter.
-   Setup Drift dan migration awal.
-   Buat database path terpisah untuk Android dan Windows.

### Tahap 2 --- Authentication dan master data

-   Login lokal.
-   Role dan permission.
-   Produk dan kategori.
-   Supplier dan pelanggan.
-   Satuan.
-   Layanan print/fotocopy dan konfigurasi bahan.

### Tahap 3 --- Kasir dan stok

-   Keranjang.
-   Transaksi barang dan jasa.
-   Pembayaran.
-   Stok movement.
-   Pembelian.
-   Stock opname.
-   Pembatalan dan retur.

### Tahap 4 --- Keuangan dan laporan

-   Pengeluaran.
-   HPP.
-   Laba rugi.
-   Arus kas.
-   Dashboard.
-   Laporan dan grafik.
-   PDF dan Excel.

### Tahap 5 --- Perangkat dan utilitas

-   Printer Android.
-   Printer Windows.
-   Template struk.
-   WhatsApp Share.
-   Backup dan restore.
-   Pengaturan aplikasi.

### Tahap 6 --- QA dan rilis

-   Unit dan integration test.
-   Uji Android pada perangkat nyata.
-   Uji Windows pada PC nyata.
-   Uji printer yang benar-benar digunakan.
-   Uji backup dan restore.
-   Optimasi performa.
-   Build APK release.
-   Build Windows release/installer.
-   Dokumentasi instalasi dan penggunaan.

## 15. Perintah dan aturan kerja AI coding agent

Saat mulai bekerja:

1.  Periksa struktur proyek dan file yang sudah ada sebelum mengubahnya.
2.  Jangan menimpa kode yang berfungsi tanpa alasan.
3.  Buat rencana singkat untuk setiap tahap.
4.  Implementasikan satu modul secara utuh, bukan membuat banyak halaman
    kosong.
5.  Setelah perubahan, jalankan formatter, analyzer, dan test yang
    relevan.
6.  Perbaiki error sebelum melanjutkan.
7.  Jangan mengarang API package; periksa dokumentasi dan versi package.
8.  Jangan menghapus database atau melakukan destructive migration tanpa
    persetujuan.
9.  Jangan menggunakan data contoh sebagai data produksi.
10. Jangan menampilkan angka keuntungan yang belum dihitung dari
    transaksi nyata.
11. Pastikan semua operasi uang menggunakan integer Rupiah.
12. Pastikan transaksi penting atomik.
13. Jangan menambahkan fitur server, cloud, sync, atau integrasi
    perangkat tanpa permintaan eksplisit.
14. Jika ada kebutuhan yang belum jelas, ajukan satu pertanyaan yang
    paling penting sebelum mengambil keputusan yang berisiko.
15. Catat perubahan skema database dan instruksi migrasinya.

### Standar kualitas kode

-   Nama class, function, dan variable menggunakan bahasa Inggris yang
    konsisten.
-   Label UI menggunakan Bahasa Indonesia.
-   Hindari satu file yang terlalu besar.
-   Hindari business logic di widget.
-   Hindari duplikasi perhitungan.
-   Gunakan typed model dan error handling yang jelas.
-   Tambahkan test pada perhitungan keuangan dan stok.
-   Dokumentasikan keputusan arsitektur penting.

## 16. Kriteria penerimaan akhir

Aplikasi dinyatakan siap untuk uji operasional apabila:

-   Android dapat diinstal dan dijalankan sebagai aplikasi mandiri.
-   Windows dapat dijalankan sebagai aplikasi desktop mandiri.
-   Keduanya memiliki database lokal masing-masing.
-   Tidak terdapat local server atau mekanisme sinkronisasi
    antarperangkat.
-   Semua modul utama berjalan.
-   Kasir dapat memproses transaksi barang dan jasa.
-   Stok dan HPP dihitung dengan benar.
-   Laporan laba rugi dan arus kas dapat dibedakan.
-   Printer dapat diuji pada perangkat yang kompatibel.
-   Struk dan laporan dapat dibagikan melalui WhatsApp.
-   Backup dan restore berhasil diuji.
-   Role dan permission berjalan.
-   Test penting lulus.
-   Tersedia dokumentasi instalasi, backup, restore, dan penggunaan.

------------------------------------------------------------------------

# 17. Instruksi awal untuk memulai proyek

Mulai dengan **Tahap 1 --- Fondasi**.

Sebelum coding:

1.  Periksa versi Flutter, Dart, Android SDK, dan konfigurasi Windows.
2.  Periksa apakah project sudah ada.
3.  Tampilkan rencana file dan dependency yang akan dibuat.
4.  Buat konfigurasi project yang mendukung Android dan Windows.
5.  Buat design system Mba Umi POS.
6.  Buat database Drift dengan lokasi berbeda untuk Android dan Windows.
7.  Buat migration awal untuk users, roles, permissions, dan app
    settings.
8.  Buat halaman splash, login, dan dashboard awal.
9.  Jalankan `dart format`, `flutter analyze`, dan test.
10. Berikan ringkasan file yang dibuat, hasil pengujian, dan perintah
    untuk menjalankan aplikasi.

**PENGINGAT PALING PENTING:**

Mba Umi POS adalah dua aplikasi mandiri yang tidak terintegrasi. Android
dan Windows berbagi source code dan konsep bisnis, tetapi tidak berbagi
database, tidak memiliki server, tidak melakukan sinkronisasi, dan tidak
saling mengirim data. Pemindahan data hanya boleh melalui ekspor/impor
backup manual yang dilakukan dan dikonfirmasi pengguna.

Prioritaskan keakuratan transaksi, stok, HPP, keuntungan, keamanan
database, kemudahan kasir, serta kemudahan pemeliharaan.
