# multifunction-infra

Peta dan pengaturan bersama untuk Multifunction APP dan bot trading safe-mode. Kode tiap layanan tetap di
reponya sendiri. Repo ini publik: jangan menaruh password, token, atau alamat server di sini.

## Peta

```mermaid
flowchart TD
    B[Browser] --> N[nginx]
    N -->|/| V[Tampilan utama<br>Vue]
    N -->|/trading-app/| R[Tampilan Trading<br>React]
    N -->|/graphql, /api| L[Backend<br>Laravel]
    L --> P[(PostgreSQL)]
    L --> D[(Redis)]
    L -->|/api/trading| G[Bot trading<br>Go]
    L --> O[OpenRouter]
    G --> A[Agen AI<br>Python]
    G --> X[Indodax]
```

| Layanan | Repo | Dijalankan oleh | Port | Bila mati |
|---|---|---|---|---|
| Tampilan utama | [Multifunction-APP-FR](https://github.com/StackOverfloweds/Multifunction-APP-FR) | nginx, file statis | 80 | Aplikasi tidak bisa dibuka; bot tetap trading |
| Tampilan Trading | [indodax-safe-mode-dashboard](https://github.com/StackOverfloweds/indodax-safe-mode-dashboard) | nginx, file statis | 80 | Bot tidak bisa dipantau; tetap trading |
| Backend | [Multifunction-APP](https://github.com/StackOverfloweds/Multifunction-APP) | php8.5-fpm | socket | Login dan semua menu berhenti; bot tetap trading |
| Bot trading | [indodax-safe-mode-bot](https://github.com/StackOverfloweds/indodax-safe-mode-bot) | `safe-mode-bot` (systemd pengguna) | 8080 | **Stop loss tidak dijaga** |
| Agen AI | repo yang sama, `prediction_service/` | `safe-mode-agent` (systemd pengguna) | 8000, lokal | Bot memakai strategi tren |
| PostgreSQL | - | systemd | 5432 | Login dan semua menu berhenti |
| Redis | - | systemd | 6379 | Login tetap jalan; logout tidak langsung mencabut token |

## Aturan pembagian

- Satu layanan, satu repo, satu tugas. Bot tidak tahu tentang login; Laravel tidak tahu tentang strategi.
- Antar layanan hanya lewat HTTP yang kontraknya tertulis. Tidak ada yang membaca database layanan lain.
- Bot dan agen satu repo karena berbagi riwayat candle di disk dan dirilis bersama.
- Browser tidak pernah memanggil bot langsung. Token bot hanya ada di server.
- Yang memegang uang tidak boleh bergantung pada yang lain: bot harus tetap menjaga stop loss sendirian.

## Isi repo

| Folder | Isi |
|---|---|
| [nginx](nginx) | Pengaturan nginx, pemasangnya, dan ujinya (`bash nginx/uji.sh`, butuh Docker) |
| [akses](docs/akses.md) | Skrip yang menutup akses server yang tidak perlu |
| [perisai](docs/perisai.md) | Membatasi permintaan per IP dan memblokir penyerang otomatis |
| [penjaga](docs/penjaga.md) | Pemantau di Cloudflare yang mengabari Telegram bila server mati mendadak |
| [kontrak](docs/kontrak.md) | Pemeriksa kecocokan antar repo |
| [docs/pengaturan.md](docs/pengaturan.md) | Nilai `.env` yang harus sama di beberapa layanan |
| [docs/pasang-ulang.md](docs/pasang-ulang.md) | Memasang semuanya di server baru |

## Alur perubahan

Issue, branch fitur, on-dev, staging, lalu main. Push ke `main` di repo layanan langsung memasangnya ke server.
Bila satu fitur menyentuh beberapa layanan, rilis dari yang menyediakan ke yang memakai: bot, backend, lalu
kedua tampilan. Repo ini tidak punya deploy otomatis; perubahan nginx dipasang manual karena butuh sudo.
