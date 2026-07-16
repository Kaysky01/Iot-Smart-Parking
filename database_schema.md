# Rancangan Database - Smart Parking System

Berikut adalah rancangan database untuk sistem parkir pintar (*Smart Parking System*). Rancangan ini disajikan dalam bentuk diagram ERD (menggunakan Mermaid) dan deskripsi kolom untuk setiap tabel.

## 📊 Entity Relationship Diagram (ERD)

```mermaid
erDiagram
    users {
        bigint id PK
        string name
        string npm UK
        string email UK
        string password
        string rfid_uid UK
        string plate_number
        string vehicle_type
        bigint balance
        string role
        timestamp created_at
        timestamp updated_at
    }

    parkings {
        bigint id PK
        bigint user_id FK
        timestamp entry_time
        timestamp exit_time
        integer duration
        bigint cost
        enum status
        timestamp created_at
        timestamp updated_at
    }

    transactions {
        bigint id PK
        bigint user_id FK
        bigint parking_id FK
        bigint amount
        bigint remaining_balance
        timestamp created_at
        timestamp updated_at
    }

    topups {
        bigint id PK
        bigint user_id FK
        bigint admin_id FK
        bigint amount
        bigint balance_before
        bigint balance_after
        enum method
        text notes
        timestamp created_at
        timestamp updated_at
    }

    topup_requests {
        bigint id PK
        bigint user_id FK
        bigint amount
        string payment_proof_path
        enum status
        bigint approved_by FK
        timestamp approved_at
        text rejection_reason
        timestamp created_at
        timestamp updated_at
    }

    activity_logs {
        bigint id PK
        string type
        string description
        json metadata
        bigint user_id FK
        timestamp created_at
        timestamp updated_at
    }

    users ||--o{ parkings : "user_id"
    users ||--o{ transactions : "user_id"
    users ||--o{ topups : "user_id / admin_id"
    users ||--o{ topup_requests : "user_id / approved_by"
    users ||--o{ activity_logs : "user_id"
    parkings ||--o| transactions : "parking_id"
```

---

## 📝 Spesifikasi Kolom Tabel

### 1. Tabel `users`
Tabel utama untuk data pengguna (mahasiswa, staf, atau admin).
* **`id`** (`bigint`, Primary Key, Auto Increment)
* **`name`** (`string`) - Nama lengkap.
* **`npm`** (`string`, Unique, Nullable) - Nomor Pokok Mahasiswa.
* **`email`** (`string`, Unique) - Email untuk login.
* **`password`** (`string`) - Hash password.
* **`rfid_uid`** (`string`, Unique, Nullable) - UID kartu RFID.
* **`plate_number`** (`string`, Nullable) - Nomor polisi kendaraan.
* **`vehicle_type`** (`string`, Nullable) - Jenis kendaraan (Motor/Mobil).
* **`balance`** (`bigint`, Default: 0) - Saldo akun (IDR).
* **`role`** (`string`, Default: 'user') - Hak akses (`user`/`admin`).
* **`created_at` / `updated_at`** (`timestamp`)

### 2. Tabel `parkings`
Mencatat sesi masuk dan keluar parkir kendaraan.
* **`id`** (`bigint`, Primary Key, Auto Increment)
* **`user_id`** (`bigint`, Foreign Key) - Relasi ke `users.id`.
* **`entry_time`** (`timestamp`) - Waktu masuk.
* **`exit_time`** (`timestamp`, Nullable) - Waktu keluar.
* **`duration`** (`integer`, Nullable) - Durasi parkir dalam satuan jam.
* **`cost`** (`bigint`, Nullable) - Tarif parkir yang dikenakan.
* **`status`** (`enum('IN', 'OUT')`, Default: 'IN') - Status kendaraan.
* **`created_at` / `updated_at`** (`timestamp`)

### 3. Tabel `transactions`
Mencatat detail debet/pemotongan saldo pengguna saat melakukan pembayaran parkir.
* **`id`** (`bigint`, Primary Key, Auto Increment)
* **`user_id`** (`bigint`, Foreign Key) - Relasi ke `users.id`.
* **`parking_id`** (`bigint`, Foreign Key) - Relasi ke `parkings.id`.
* **`amount`** (`bigint`) - Jumlah saldo yang didebet.
* **`remaining_balance`** (`bigint`) - Sisa saldo setelah pemotongan.
* **`created_at` / `updated_at`** (`timestamp`)

### 4. Tabel `topups`
Mencatat penambahan saldo (top-up) yang dilakukan langsung di kasir/admin.
* **`id`** (`bigint`, Primary Key, Auto Increment)
* **`user_id`** (`bigint`, Foreign Key) - Relasi ke `users.id` (Penerima saldo).
* **`admin_id`** (`bigint`, Foreign Key, Nullable) - Relasi ke `users.id` (Admin pemroses).
* **`amount`** (`bigint`) - Jumlah top-up.
* **`balance_before`** (`bigint`) - Saldo sebelum top-up.
* **`balance_after`** (`bigint`) - Saldo setelah top-up.
* **`method`** (`enum('cash', 'transfer', 'qris', 'other')`, Default: 'cash') - Metode pembayaran.
* **`notes`** (`text`, Nullable) - Catatan tambahan.
* **`created_at` / `updated_at`** (`timestamp`)

### 5. Tabel `topup_requests`
Pengajuan pengisian saldo mandiri oleh user melalui aplikasi (menunggu konfirmasi admin).
* **`id`** (`bigint`, Primary Key, Auto Increment)
* **`user_id`** (`bigint`, Foreign Key) - Relasi ke `users.id` (Pengaju).
* **`amount`** (`bigint`) - Jumlah yang diajukan.
* **`payment_proof_path`** (`string`, Nullable) - Path berkas bukti transfer.
* **`status`** (`enum('pending', 'approved', 'rejected')`, Default: 'pending') - Status pengajuan.
* **`approved_by`** (`bigint`, Foreign Key, Nullable) - Relasi ke `users.id` (Admin pemroses).
* **`approved_at`** (`timestamp`, Nullable) - Waktu persetujuan/penolakan.
* **`rejection_reason`** (`text`, Nullable) - Alasan jika pengajuan ditolak.
* **`created_at` / `updated_at`** (`timestamp`)

### 6. Tabel `activity_logs`
Log audit aktivitas sistem (misal: pintu gerbang terbuka, sensor RFID mendeteksi kartu, dll).
* **`id`** (`bigint`, Primary Key, Auto Increment)
* **`type`** (`string`) - Kategori aktivitas (`entry`, `exit`, `payment`, dll).
* **`description`** (`string`) - Penjelasan aktivitas.
* **`metadata`** (`json`, Nullable) - Informasi detail tambahan berbentuk JSON.
* **`user_id`** (`bigint`, Foreign Key, Nullable) - Relasi ke `users.id` (Jika ada user terkait).
* **`created_at` / `updated_at`** (`timestamp`)
