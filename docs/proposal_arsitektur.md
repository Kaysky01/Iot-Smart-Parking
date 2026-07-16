
## 6. Entity Relationship Diagram (ERD)
Sistem ini menggunakan basis data relasional untuk mengelola data master dan transaksi. Berikut adalah struktur *Entity Relationship Diagram* (ERD) inti dari sistem:

```mermaid
erDiagram
    USERS {
        bigint id PK
        string name
        string email
        string password
        string role "admin/display"
    }
    
    STUDENTS {
        bigint id PK
        string name
        string npm "Unique"
        string password
        decimal balance "Default: 100000"
        string rfid_uid "Unique, Nullable"
        enum rfid_status "active/inactive"
        string plate_number
        enum vehicle_type "motor/mobil"
    }

    PARKINGS {
        bigint id PK
        bigint student_id FK
        datetime entry_time
        datetime exit_time "Nullable"
        integer duration "in hours"
        decimal cost
        enum status "IN/OUT"
    }

    TRANSACTIONS {
        bigint id PK
        bigint student_id FK
        bigint parking_id FK "Nullable"
        bigint topup_request_id FK "Nullable"
        enum type "park_payment/topup"
        decimal amount
        decimal remaining_balance
        string description
    }

    TOPUP_REQUESTS {
        bigint id PK
        bigint student_id FK
        bigint processed_by FK "users.id, Nullable"
        decimal amount
        string payment_proof_path
        enum status "pending/approved/rejected"
        string rejection_reason "Nullable"
        datetime processed_at "Nullable"
    }

    %% Relationships
    STUDENTS ||--o{ PARKINGS : "melakukan"
    STUDENTS ||--o{ TRANSACTIONS : "memiliki"
    STUDENTS ||--o{ TOPUP_REQUESTS : "mengajukan"
    
    PARKINGS ||--o| TRANSACTIONS : "menghasilkan (payment)"
    TOPUP_REQUESTS ||--o| TRANSACTIONS : "menghasilkan (topup)"
    
    USERS ||--o{ TOPUP_REQUESTS : "memproses (admin)"
```

### Penjelasan Entitas:
1. **USERS**: Menyimpan data pengelola sistem (Admin) dan layar *display*.
2. **STUDENTS**: Menyimpan data identitas mahasiswa, nomor plat kendaraan, sisa saldo (*balance*), serta UID kartu RFID yang terhubung.
3. **PARKINGS**: Menyimpan log setiap kali kendaraan masuk gerbang (status `IN`), dan diperbarui saat kendaraan keluar (status `OUT`) beserta kalkulasi durasi dan biayanya.
4. **TOPUP_REQUESTS**: Menyimpan antrean permintaan penambahan saldo dari aplikasi *mobile*, mencakup bukti pembayaran dan status persetujuan dari Admin.
5. **TRANSACTIONS**: Buku besar (*ledger*) yang mencatat setiap mutasi penambahan saldo (dari entitas `TOPUP_REQUESTS`) dan pengurangan saldo (dari entitas `PARKINGS`) agar akuntabilitas saldo dapat dilacak.
