# AppStudyMate Flutter

Client Flutter untuk Firebase atau API AppStudyMate.

## Menjalankan dengan Firebase

Dari root repositori, daftarkan aplikasi Android di Firebase Console
menggunakan package name `com.example.app_studymate_mobile`, lalu aktifkan
Email/Password di Firebase Authentication. Jalankan perintah Flutter dari folder
`apps/mobile`:

```bash
cd apps/mobile
flutter pub get
flutter run --dart-define=FIREBASE_ANDROID_APP_ID=1:PROJECT_NUMBER:android:APP_ID
```

Ganti placeholder dengan Android App ID yang valid dari Firebase Console.
Jika App ID Android tidak diberikan, aplikasi tetap dapat dibuka dalam mode
lokal; data lokal tidak disinkronkan ke Firebase.

Jangan berikan `API_URL` saat memakai Firebase; jika ada, aplikasi akan
mengirim permintaan login ke API, bukan Firebase.

## Pengingat di Android

Setelah login di Android, izinkan notifikasi saat diminta. Aplikasi mengirim
pengingat jadwal kuliah 15 menit sebelum kelas dimulai dan pengingat deadline
tugas sehari sebelumnya pukul 18.00. Pengingat diperbarui saat jadwal atau tugas
ditambah, diubah, dihapus, atau tugas ditandai selesai. Pengingat deadline tugas
dapat diaktifkan atau dimatikan melalui Profil; pengingat jadwal kuliah tetap
aktif. Jika izin ditolak, aktifkan notifikasi AppStudyMate melalui pengaturan
Android. Pengingat lokal saat ini hanya didukung di Android.

## Menjalankan

Untuk memakai REST API:

```bash
cd apps/mobile
flutter pub get
flutter run --dart-define=API_URL=http://10.0.2.2:4000/api
```

Gunakan `http://localhost:4000/api` untuk iOS Simulator atau `http://IP-KOMPUTER:4000/api` untuk perangkat fisik. API Express harus berjalan lebih dulu dengan `npm run dev:api`.

Saat `API_URL` diberikan, aplikasi memakai REST API untuk login, dashboard, pengelolaan profil, serta CRUD jadwal, tugas, dan catatan. Pastikan database MySQL sudah dikonfigurasi dan migrasi Prisma sudah dijalankan. Tanpa `API_URL`, aplikasi tetap memakai mode Firebase atau penyimpanan lokal yang tersedia.
