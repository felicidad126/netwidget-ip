# Info Jaringan

Widget iPhone (iOS 18+): jenis koneksi, trafik saat ini, pemakaian data seluler dan Wi-Fi, serta tes kecepatan.

## Mendapatkan IPA
Setiap push menjalankan workflow **Build IPA**. Buka tab **Actions**, pilih build terakhir, lalu unduh artifact **InfoJaringan** dan ekstrak zip-nya.

## Memasang dari Windows
1. Pasang [Sideloadly](https://sideloadly.io) beserta iTunes dan iCloud versi web Apple (bukan Microsoft Store).
2. Sambungkan iPhone lewat USB, seret `InfoJaringan.ipa` ke Sideloadly, masukkan Apple ID, lalu Start. Jangan aktifkan opsi yang menghapus plug-in/extension, karena widget ada di sana.
3. Di iPhone, aktifkan Pengaturan > Privasi & Keamanan > Mode Pengembang, lalu percayai Apple ID di Umum > VPN & Manajemen Perangkat.
4. Buka aplikasinya sekali, lalu tambahkan widget **Info Jaringan**. Tekan lama widget > Edit Widget untuk mengatur tanggal reset kuota.

Dengan Apple ID gratis, aplikasi kedaluwarsa setelah 7 hari dan perlu dipasang ulang. Akun Apple Developer berbayar berlaku 1 tahun.

## Batasan
- iOS menentukan kapan widget diperbarui sendiri. Widget meminta tiap 15 menit; tombol ↻ membaca saat itu juga.
- Pemakaian dihitung sejak widget dipasang; iOS tidak membuka angka dari Pengaturan. Trafik antara pembacaan terakhir dan restart tidak terhitung.
- Tes kecepatan memakai hingga ~33 MB per tes, lewat speed.cloudflare.com.
- Nama Wi-Fi tidak ditampilkan karena memerlukan entitlement akun berbayar.
