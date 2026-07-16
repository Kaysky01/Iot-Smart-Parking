# Spesifikasi Use Case: Smart Parking IoT System

Berdasarkan arsitektur dan alur data sistem, berikut adalah penjabaran **Use Case** untuk masing-masing Aktor (Admin, Mahasiswa, dan Perangkat IoT):

---

## 1. Use Case Admin (Pengelola Sistem via Web Dashboard)
Admin bertugas memonitor gerbang dan mengelola data pengguna serta keuangan melalui dasbor web.

1. **Melakukan Login & Logout Admin**
   - Admin memasukkan kredensial (email dan password) untuk mengakses dasbor.
2. **Memantau Gerbang secara Real-time (Monitoring)**
   - Melihat pembaruan otomatis (tanpa *reload*) setiap kali ada kendaraan yang masuk atau keluar gerbang (berkat fitur *WebSockets/Reverb*).
3. **Mengelola Data Mahasiswa (CRUD)**
   - Mendaftarkan mahasiswa baru beserta data RFID UID, Plat Nomor, dan Jenis Kendaraan.
   - Mengubah data mahasiswa atau menonaktifkan status kartu RFID (*rfid_status*).
4. **Menyetujui / Menolak Permintaan Top-Up (Top-up Approval)**
   - Menerima notifikasi *real-time* ketika ada permintaan *top-up* baru dari mahasiswa.
   - Melihat bukti transfer (foto) yang diunggah mahasiswa.
   - Menyetujui (*Approve*) atau Menolak (*Reject*) permintaan *top-up*. Saldo mahasiswa akan bertambah otomatis jika disetujui.
5. **Melihat Riwayat Parkir**
   - Melihat daftar riwayat keluar-masuk kendaraan, lengkap dengan waktu, durasi, dan biaya parkir.
6. **Melihat Riwayat Transaksi**
   - Melacak mutasi saldo seluruh mahasiswa (baik pemotongan akibat biaya parkir maupun penambahan akibat *top-up*).

---

## 2. Use Case Mahasiswa (Pengguna via Aplikasi Mobile)
Mahasiswa berinteraksi dengan sistem menggunakan Aplikasi Mobile berbasis REST API.

1. **Melakukan Login & Logout Mobile**
   - Login menggunakan Nomor Pokok Mahasiswa (NPM) dan Password untuk mendapatkan *Token* akses (Sanctum).
2. **Melihat Profil & Saldo Terkini**
   - Melihat informasi akun, status RFID (Aktif/Tidak), plat kendaraan, dan jumlah saldo parkir yang tersisa.
3. **Mengelola Profil Akun**
   - Mengubah nama tampilan (*Profile*).
   - Mengubah kata sandi (*Change Password*).
4. **Melihat Riwayat Parkir Pribadi**
   - Memantau rekam jejak parkir sendiri (waktu masuk, waktu keluar, durasi, dan total biaya parkir).
5. **Melihat Riwayat Transaksi Keuangan**
   - Memantau rincian pengeluaran saldo untuk parkir dan riwayat penambahan saldo (*top-up*).
6. **Mengajukan Permintaan Top-Up Saldo**
   - Memasukkan nominal *top-up* yang diinginkan.
   - Mengunggah foto bukti pembayaran/transfer (*payment_proof*).
   - Memantau status pengajuan *top-up* (apakah masih *Pending*, sudah di-*Approve*, atau di-*Reject* oleh Admin).

---

## 3. Use Case Perangkat IoT (Hardware di Gerbang Parkir)
Aktor non-manusia yang bertugas sebagai *edge device* di lapangan.

1. **Membaca Kartu (Scan RFID)**
   - Modul MFRC522 membaca *Unique Identifier* (UID) dari kartu mahasiswa saat ditempelkan di tiang gerbang (masuk atau keluar).
2. **Mengirim Data ke Server (API Request)**
   - Mikrokontroler ESP32 mengirim data UID kartu yang terbaca ke *Backend Server* Laravel (via Endpoint `POST /api/scan`).
3. **Menerima dan Merespon Instruksi Server**
   - Menerima respons dari server berupa status validasi (Apakah kartu terdaftar? Apakah saldo cukup?).
   - Memberikan sinyal ke Relay untuk **Membuka Palang Gerbang** jika validasi berhasil.
4. **Mencetak Karcis & Struk (Thermal Printer)**
   - **Gerbang Masuk:** Mencetak karcis tanda masuk (berisi plat nomor, jam masuk).
   - **Gerbang Keluar:** Mencetak struk/invoice parkir (berisi jam masuk, jam keluar, durasi, biaya yang dipotong, dan sisa saldo).
5. **Menampilkan Umpan Balik (Gate Screen)**
   - Menampilkan status di layar gerbang seperti "Silakan Masuk", "Saldo Tidak Cukup", atau "Kartu Tidak Dikenali".
