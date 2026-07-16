# Panduan Deployment Smart Parking IoT via Docker

Ini adalah panduan lengkap untuk melakukan instalasi dan pemeliharaan aplikasi Smart Parking IoT yang berjalan di VPS Ubuntu dengan arsitektur Docker.

---

## 📁 Struktur Folder Final

```text
ParkingSistem/
├── Dockerfile                          # Multi-stage build Laravel + PHP 8.4
├── docker-compose.yml                  # Orchestration 5 services
├── .dockerignore                       # Minimize build context
├── .env.production                     # Template env production (JANGAN commit!)
├── deploy.sh                           # Script deployment otomatis
├── docker/
│   ├── nginx/
│   │   ├── nginx.conf                  # Nginx main config
│   │   └── default.conf                # Server block + WSS reverse proxy
│   ├── php/
│   │   ├── php-production.ini          # PHP OPcache + JIT settings
│   │   └── www.conf                    # PHP-FPM pool configuration
│   ├── entrypoint.sh                   # Container startup script
│   └── php-fpm-healthcheck             # Healthcheck binary
├── README_DOCKER.md                    # File panduan ini
└── ... (File bawaan Laravel)
```

---

## 🏗️ Arsitektur Docker (Shared VPS / Nginx Native)

Karena VPS melayani website lain, kita menggunakan **Nginx Native (di host)** sebagai gerbang utama SSL, yang kemudian me-reverse proxy ke **Nginx Docker**.

```text
Internet (Browser)
  │
  ▼ (port 80/443 + SSL)
┌──────────────────────────────┐
│  Nginx Native (VPS)          │ ◄── Menangani domain web lain
│  smartparking.biz.id         │ ◄── Menangani SSL via Certbot
└──────┬───────────────────────┘
       │
       ▼ (Proxy ke localhost:8000)
┌──────────────────────────────┐
│  smartparking-nginx          │ ◄── Menerima HTTP dari Nginx VPS
│  (Docker: port 8000)         │
└──────┬──────────┬────────────┘
       │          │
  HTTP │    WebSocket (upgrade)
       │          │
       ▼          ▼
┌──────────┐  ┌─────────────────┐
│ app:9000 │  │ reverb:8080     │ ◄── Port 8080 internal
│ (PHP-FPM)│  │ (Laravel Reverb)│
└──────────┘  └─────────────────┘
       │               │
       ▼               ▼
┌─────────────────────────────┐
│  MySQL (Native di VPS)      │ ◄── host.docker.internal:3306
│  Database: parking_sistem   │
└─────────────────────────────┘
```

---

## 🔑 Penjelasan Kunci Tiap Komponen

### 1. Reverse Proxy Ganda (VPS Nginx → Docker Nginx)
SSL diurus oleh Nginx bawaan Ubuntu (VPS). Docker Nginx mendengarkan pada port `8000` di host VPS.
Agar WebSocket Reverb berjalan sempurna, **Nginx VPS harus dikonfigurasi dengan Header Upgrade** (lihat file `nginx-vps-template.conf` yang sudah saya buatkan).

### 2. Environment Variables yang Kritis (`.env.production`)
| Variable | Production (Docker) | Keterangan |
|---|---|---|
| `DB_HOST` | `host.docker.internal` | Agar Docker bisa konek ke MySQL di VPS |
| `REVERB_HOST` | `reverb` | Hostname container reverb (internal routing backend) |
| `VITE_REVERB_HOST` | `smartparking.biz.id` | Domain publik WSS untuk Browser/Client |
| `VITE_REVERB_PORT` | `443` | Port WSS publik yang menghandle SSL |
| `VITE_REVERB_SCHEME` | `https` | Protocol publik |

---

## 🚀 Cara Deployment (Skenario Shared VPS)

### Pertama Kali di VPS

```bash
# 1. Install Docker + Docker Compose
curl -fsSL https://get.docker.com | sh
sudo usermod -aG docker $USER

# 2. Clone repo ke VPS
sudo mkdir -p /opt/smartparking
sudo git clone https://github.com/YOUR_USER/ParkingSistem.git /opt/smartparking/src

# 3. Copy & edit environment
cd /opt/smartparking/src
cp .env.production /opt/smartparking/.env.production
nano /opt/smartparking/.env.production

# 4. Generate APP_KEY (jika belum ada)
# Bisa jalankan: docker run --rm php:8.4-cli php -r "echo 'base64:'.base64_encode(random_bytes(32)).PHP_EOL;"
# Copy hasilnya ke .env.production

# 5. Konfigurasi MySQL agar bisa diakses Docker
sudo nano /etc/mysql/mysql.conf.d/mysqld.cnf
# → Ubah: bind-address = 0.0.0.0
sudo mysql -e "CREATE USER IF NOT EXISTS 'smartparking'@'172.%' IDENTIFIED BY 'YOUR_SECURE_PASSWORD'; GRANT ALL PRIVILEGES ON parking_sistem.* TO 'smartparking'@'172.%'; FLUSH PRIVILEGES;"
sudo systemctl restart mysql

# 6. Atur Nginx Host (VPS)
# Copy file nginx-vps-template.conf ke sites-available
sudo cp /opt/smartparking/src/nginx-vps-template.conf /etc/nginx/sites-available/smartparking.biz.id
sudo ln -s /etc/nginx/sites-available/smartparking.biz.id /etc/nginx/sites-enabled/
# Uji dan restart
sudo nginx -t
sudo systemctl reload nginx

# 7. Deploy Setup & Jalankan Container
chmod +x deploy.sh
./deploy.sh setup
./deploy.sh deploy
```

### Update Aplikasi

Jika ada perubahan source code (commit baru):

```bash
cd /opt/smartparking/src
./deploy.sh update
```

Script ini akan:
1. Membuat backup image sebelumnya
2. `git pull` terbaru
3. Build ulang image secara zero-downtime (rolling restart)
4. Menjalankan migration & clear/build cache otomatis
5. Restart supervisor worker/cron otomatis

---

## 📋 Perintah Operasional (`deploy.sh`)

Script `deploy.sh` adalah management wrapper untuk mengelola aplikasi Anda dengan mudah:

```bash
# Cek status container, CPU, dan RAM
./deploy.sh status

# Jalankan database migration
./deploy.sh migrate

# Rebuild cache Laravel (Config, Route, View, Event)
./deploy.sh cache

# Clear semua cache Laravel
./deploy.sh cache-clear

# Lihat log seluruh service (tail -f)
./deploy.sh logs

# Masuk shell PHP (bisa menjalankan php artisan)
./deploy.sh shell

# Menjalankan artisan dari host (VPS)
./deploy.sh artisan tinker
./deploy.sh artisan queue:retry all
./deploy.sh artisan reverb:connections

# Restart satu service tertentu (misal websocket)
./deploy.sh restart reverb
./deploy.sh restart queue

# Restart semua container
./deploy.sh restart

# Rollback ke versi Docker image sebelumnya (jika deploy gagal/bug)
./deploy.sh rollback

# Bersihkan Docker image lama (space disk saving)
./deploy.sh cleanup
```

---

## 🔍 Cara Melihat Log Lebih Rinci

Selain dengan `./deploy.sh logs`, Anda dapat menggunakan perintah Docker standar:

```bash
# Log Nginx (Akses web)
docker logs -f smartparking-nginx

# Log Laravel Application (storage/logs/laravel.log)
docker exec smartparking-app tail -f storage/logs/laravel.log

# Log Reverb WebSocket Server
docker logs -f smartparking-reverb

# Log Queue Worker Laravel
docker logs -f smartparking-queue

# Log Task Scheduler / Cron
docker logs -f smartparking-cron

# Log Error / Slow Queries PHP-FPM
docker exec smartparking-app tail -f storage/logs/php-fpm-slow.log
```

---

## 🔒 Permission Storage & Bootstrap/Cache

Permissions file di-handle otomatis pada tiga lapisan:

1. **Dockerfile** — saat build image (`chown -R www-data:www-data` + `chmod 775`)
2. **docker-compose.yml** — menggunakan *bind mount* ke `/opt/smartparking/storage` agar file tidak hilang jika container direstart/rebuild.
3. **deploy.sh (setup)** — membuat direktori di VPS host menggunakan user `www-data` (UID 33) sehingga sync langsung dengan container.

Jika suatu saat terjadi *Permission Denied* pada folder log atau cache, jalankan dari VPS host:

```bash
sudo chown -R www-data:www-data /opt/smartparking/storage
sudo chown -R www-data:www-data /opt/smartparking/bootstrap-cache
sudo chmod -R 775 /opt/smartparking/storage
sudo chmod -R 775 /opt/smartparking/bootstrap-cache
```

---

## ♻️ Restart Policy & Healthcheck

* Semua container disetting dengan **`restart: unless-stopped`**. Artinya jika container hang/crash, atau server VPS restart, Docker akan otomatis me-restart container-container tersebut saat sistem menyala kembali.
* Docker `HEALTHCHECK` akan memantau:
  * Nginx melayani HTTP dengan baik (via port internal `/nginx-health`)
  * PHP-FPM socket merespons (via script `php-fpm-healthcheck`)
  * Port 8080 TCP (WebSocket Reverb) terbuka dan dapat menerima request
  * Database Queue berjalan/tidak stagnan.
