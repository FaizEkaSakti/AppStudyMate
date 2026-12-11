# AppStudyMate

AppStudyMate membantu mahasiswa mengatur jadwal kuliah, tugas, deadline, dan catatan belajar. Workspace ini berisi REST API Express, MySQL dengan Prisma, serta aplikasi Flutter.

## Struktur

```text
apps/
  api/       Express REST API, Prisma schema, migration, dan seed
  mobile/    Aplikasi Flutter untuk mahasiswa
packages/
  shared/    Model dan DTO TypeScript yang dipakai API
docker-compose.yml
```

## MVP Version 1: User Stories dan Acceptance Criteria

1. **Kelola tugas.** Mahasiswa dapat menyimpan tugas dengan judul, deadline, deskripsi, dan status. Judul wajib berisi teks setelah spasi tepi dihapus, deadline harus valid, dan status awal adalah `TODO`.
2. **Kelola jadwal kuliah.** Mahasiswa dapat mencatat mata kuliah, dosen, hari, ruangan, serta rentang waktu. Field wajib tidak boleh kosong, format jam adalah `HH:mm`, dan jam selesai harus setelah jam mulai.
3. **Buat catatan belajar.** Mahasiswa dapat menyimpan judul dan isi catatan yang tidak kosong. Catatan boleh terkait tugas, tetapi tugas tersebut harus dimiliki oleh pengguna yang sama.
4. **Daftar dan masuk akun.** Mahasiswa mengirim nama, NIM, email, dan password; nama/NIM dirapikan dan email disimpan dalam huruf kecil. Input tidak memenuhi batas minimum atau format email ditolak.
5. **Pantau dashboard.** Dashboard menghitung tugas selesai, pending, dan overdue secara terpisah; hanya jadwal hari ini yang ditampilkan; tugas mendatang yang belum selesai diurutkan berdasarkan deadline dan dibatasi lima item dalam 14 hari.

## Risiko Keamanan yang Diidentifikasi: Log

**Risiko:** log diagnostik aplikasi dapat membuka informasi operasional jika log perangkat diakses atau dibagikan kepada pihak yang tidak berwenang.

- **Fitur:** pencatatan diagnostik Flutter melalui [`AppLogger`](./apps/mobile/lib/app_logger.dart), yang menggunakan `dart:developer`.
- **Pemicu:** aplikasi dimulai, sesi dipulihkan, autentikasi berhasil, permintaan API berhasil atau gagal, serta terjadi kegagalan pada dashboard, perubahan data, profil, atau sinkronisasi notifikasi.
- **Data atau akses yang terpapar:** nama event, kelompok endpoint (misalnya `auth`, `tasks`, atau `schedules`), metode dan status HTTP, durasi permintaan, jenis backend, status autentikasi, jenis exception, serta stack trace. Informasi tersebut dapat mengungkap pola penggunaan dan alur internal aplikasi apabila log dibaca melalui alat debugging perangkat atau ikut tersebar saat log dibagikan. Logger saat ini tidak mencatat password atau token autentikasi mentah.
- **Mitigasi:** jangan memasukkan data pribadi, password, atau token ke konteks log; batasi akses dan penyimpanan log; dan hapus atau samarkan informasi diagnostik sebelum log dibagikan.

## Unit tests

Test aturan bisnis MVP API berada di `apps/api/src/routes/`:
`auth.test.ts`, `tasks.test.ts`, `schedules.test.ts`, `notes.test.ts`, dan
`dashboard.test.ts`. Test mobile berada di `apps/mobile/test/`, termasuk
`dashboard_data_test.dart`.

Jalankan semua unit test dari root repository:

```sh
npm test --workspace @app-studymate/api
cd apps/mobile
flutter test
```

## CI/CD dan deployment Flutter Web

Workflow `.github/workflows/firebase-hosting.yml` menjalankan build shared/API,
test API, test Flutter, dan build Flutter Web pada setiap push dan pull request.
Deployment ke Firebase Hosting hanya dijalankan setelah semua langkah tersebut
berhasil pada push ke `main`. Aplikasi memakai Firebase Auth/Firestore; Express
API dan MySQL tidak di-deploy oleh workflow ini.

Sebelum deployment pertama:

1. Pastikan Firebase project `appstudymate-13de0` dan Firebase Hosting sudah
   diaktifkan, serta Authentication/Firestore dikonfigurasi untuk aplikasi web.
2. Buat service-account key yang berwenang men-deploy Firebase Hosting.
3. Tambahkan isi JSON key sebagai GitHub Actions repository secret bernama
   `FIREBASE_SERVICE_ACCOUNT_APPSTUDYMATE_13DE0` di **Settings → Secrets and
   variables → Actions**. Jangan commit atau membagikan key tersebut.
4. Push perubahan ke branch `main`. Pull request hanya menjalankan validasi;
   setelah validasi berhasil dan perubahan di-merge/push ke `main`, workflow
   menerbitkan versi live ke Firebase Hosting.

Build Flutter Web lokal:

```sh
cd apps/mobile
flutter pub get
flutter build web --release
```

Output lokal berada di `apps/mobile/build/web`. URL live akan tersedia di
Firebase Hosting setelah project, secret, dan deployment pertama berhasil
disiapkan.

# AppStudyMate
1. Problem Statement

Mahasiswa sering mengalami kesulitan dalam mengatur jadwal kuliah, tugas, deadline, dan kegiatan belajar. Informasi tersebut biasanya tersebar di berbagai aplikasi seperti kalender, catatan, dan chat sehingga mudah terlupakan. Dibutuhkan satu aplikasi mobile yang dapat membantu mahasiswa mengatur kegiatan akademik dengan lebih terorganisir.

2. Target User

Target utama:

Mahasiswa
Pelajar tingkat akhir
Mahasiswa yang memiliki banyak tugas dan jadwal kuliah

Target sekunder:

Dosen atau admin sebagai pengelola informasi akademik (opsional)

3. App Value

StudyMate memberikan nilai dengan menyediakan satu tempat untuk mengelola aktivitas akademik. Pengguna dapat melihat jadwal, mencatat tugas, mengetahui deadline, membuat catatan, dan memantau progress belajar tanpa harus menggunakan banyak aplikasi.

Value utama:

Jadwal lebih terorganisir
Tugas lebih mudah dikelola
Mengurangi risiko lupa deadline
Catatan belajar tersimpan dalam satu aplikasi
Progress belajar lebih mudah dipantau

4. Must-Have Features

Fitur yang wajib ada pada versi awal:

Login & Register
Dashboard
Class Schedule
Task Management
Task Deadline
Task Status
Study Notes
Profile
Search & Filter
CRUD data tugas dan jadwal

5. In Scope

Fitur yang akan dikerjakan dalam project:

Registrasi dan login pengguna
Dashboard mahasiswa
Menampilkan jadwal kuliah
Menambah, mengedit, dan menghapus jadwal
Menampilkan daftar tugas
Menambah, mengedit, dan menghapus tugas
Menentukan deadline tugas
Mengubah status tugas
Membuat dan mengelola catatan belajar
Melihat profile pengguna
Menyimpan data menggunakan database
Menghubungkan aplikasi mobile dengan REST API

6. Out of Scope

Fitur yang belum termasuk dalam versi project ini:

Video conference
Chat antar mahasiswa
Sistem pembayaran
Integrasi Google Classroom
Integrasi sistem akademik kampus
AI tutor
Marketplace buku
Sistem ujian online
Notifikasi WhatsApp
Fitur untuk mengelola seluruh administrasi kampus


Tugas p4
https://docs.google.com/document/d/12iTj2jHD9Vm1ASM3gxiXem6WuGD5KjhBmpEdluKWdXY/edit?usp=sharing

Tugas p5
https://docs.google.com/document/d/1_st2LbMxO7IKU-AG6hhNTBw-i3JJN4Uv8RTMV2sd-DI/edit?usp=sharing

Tugas p6
https://docs.google.com/document/d/1PQOXnzPewHYa4ZpkaDbkVUQXYYMiFt_8s46lruofNA8/edit?usp=sharing

Tugas p7
https://docs.google.com/document/d/1-XSxcPn9ruyI5j-tqu9ANmLQ-RVfx2-I1D9Qa1KCLZw/edit?usp=sharing

Tugas p8
https://docs.google.com/document/d/1HV6sSE5BubVThiH4S4j_-qrlLzYy_UEi12Vae2N-tVY/edit?usp=sharing

Tugas p9
https://docs.google.com/document/d/10puPeILgFaFQpBbo72_d0QcQeZNESr_uZWTkYDrixA0/edit?usp=sharing

Tugas p10
https://github.com/FaizEkaSakti/AppStudyMate/issues/10

Tugas p11
https://docs.google.com/document/d/1GiXT_oTEME7KoX6Qz9pes0pZQ2WS7bhDS10CJkxrmLA/edit?usp=sharing

Tugas p13
https://docs.google.com/document/d/1ZW8rbxM-1XNrm3xTAP1Ov8IPcyIajt5bFSKJXP6gbrA/edit?usp=sharing

