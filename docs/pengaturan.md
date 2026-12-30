# Pengaturan yang saling terkait

Setiap repo punya `.env.example` lengkap. Tabel ini hanya memuat nilai yang harus cocok antar layanan.

| Backend (`.env`) | Bot (`.env`) | Keterangan |
|---|---|---|
| `TRADING_BOT_TOKEN` | `API_TOKEN` | Harus sama persis. Buat dengan `openssl rand -hex 32` |
| `TRADING_BOT_URL` | `API_ADDR` | `http://127.0.0.1:8080` dan `127.0.0.1:8080`. Diatur bersama oleh [tutup-akses.sh](akses.md) |
| `TRADING_BOT_CONTROL` | - | `true` mengaktifkan tombol jeda dan ganti mode, termasuk uang sungguhan |
| `TRADING_USERNAME` | - | Satu-satunya super admin yang boleh membuka bot |
| - | `DL_URL` | Alamat agen AI, `http://127.0.0.1:8000` |
| `REDIS_PASSWORD` | - | Sama dengan `requirepass` di Redis |

Khusus server, backend juga butuh `APP_ENV=production`, `APP_DEBUG=false`, `JWT_SECRET`, dan
`REDIS_CLIENT=predis`. Setelah mengubah `.env` backend jalankan `php artisan config:cache`; setelah mengubah
`.env` bot jalankan `systemctl --user restart safe-mode-bot`.

## Secrets GitHub Actions

Keempat repo layanan memakai nama yang sama: `SERVER_HOST`, `SERVER_USER`, `SERVER_PORT`, `SERVER_SSH_KEY`,
`TAILSCALE_AUTHKEY`. Kunci Tailscale bisa kedaluwarsa; tandanya deploy gagal di langkah Tailscale.
