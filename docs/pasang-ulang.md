# Memasang di server baru

Untuk Ubuntu dengan PHP 8.5. Nama pengguna server di sini `home`.

## 1. Yang harus diselamatkan dari server lama

| Isi | Letak |
|---|---|
| Rahasia | `/var/www/my-app/.env`, `~/safe-mode/.env` |
| Database | `pg_dump` dari database Laravel |
| File pengguna | `/var/www/my-app/storage/app` |
| Posisi dan catatan trading | `~/safe-mode/data` |
| Hasil belajar agen | `~/safe-mode/prediction_service/model` atau `~/safe-mode/cadangan-belajar` |

**Matikan bot lama dulu** (`systemctl --user disable --now safe-mode-bot`) sebelum menyalin `data`. Dua bot dengan
API key yang sama akan saling mengganggu.

## 2. Program dasar

```bash
sudo apt install nginx postgresql redis-server composer rsync python3-venv \
  php8.5-{fpm,cli,pgsql,curl,mbstring,xml,zip,gd}
```

Tailscale dan Cloudflare Tunnel dipasang menurut dokumentasinya masing-masing; tunnel diarahkan ke port 80.

## 3. Backend

```bash
sudo install -d -o home -g www-data /var/www/my-app
git clone https://github.com/StackOverfloweds/Multifunction-APP.git /var/www/my-app
cd /var/www/my-app    # letakkan .env, storage/app, dan pulihkan database
composer install --no-dev --optimize-autoloader
sudo chown -R home:www-data storage bootstrap/cache && sudo chmod -R 775 storage bootstrap/cache
php artisan migrate --force && php artisan config:cache
```

## 4. nginx dan tampilan

Bangun tampilan utama (`npm ci && npm run build` di Multifunction-APP-FR), lalu dari folder repo ini:

```bash
scp -r nginx home@server:multifunction-nginx
scp -r ../Multifunction-APP-FR/dist home@server:multifunction-nginx/
ssh -t home@server sudo SITE=/etc/nginx/sites-available/my-app bash multifunction-nginx/pasang.sh
```

Pemasang menguji pengaturan dulu dan mengembalikan yang lama bila ditolak nginx. Untuk membatalkan:
`sudo bash multifunction-nginx/pasang.sh kembali`. Di nginx yang baru dipasang, buat dulu berkas situsnya:

```bash
sudo touch /etc/nginx/sites-available/my-app
sudo ln -s ../sites-available/my-app /etc/nginx/sites-enabled/
sudo rm /etc/nginx/sites-enabled/default
```

## 5. Bot dan agen

```bash
mkdir -p ~/safe-mode/{bin,data,prediction_service}    # letakkan .env, data, dan model
sudo loginctl enable-linger home                      # tetap berjalan tanpa login
python3 -m venv ~/safe-mode/prediction_service/.venv
```

Isi secrets lalu jalankan workflow Deploy di repo bot. Pemasangnya ikut mendaftarkan semua layanan systemd.

## 6. Sisanya

Bila server memakai Wi-Fi tanpa kabel LAN, matikan penunggu jaringan kabel. Tanpa ini setiap kali menyala bot
terlambat dua menit, dan stop loss tidak dijaga selama itu. Jaringan Wi-Fi tetap ditunggu oleh NetworkManager.

```bash
sudo systemctl mask systemd-networkd-wait-online.service    # batalkan dengan unmask
```

Tutup akses yang tidak perlu dengan [tutup-akses.sh](akses.md), lalu pasang [perisai](perisai.md).

Isi secrets GitHub (lihat [pengaturan](pengaturan.md)), jalankan workflow Deploy di setiap repo, lalu buka menu
**Server**. Semua layanan harus tertulis berjalan.
