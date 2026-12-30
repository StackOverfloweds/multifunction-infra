# Kontrak antar layanan

| Pemakai | Penyedia | Sumber kontrak | Diperiksa oleh |
|---|---|---|---|
| Tampilan utama | Backend | `graphql/schema.graphql`, `routes/api.php` | `kontrak/cek.mjs` |
| Tampilan Trading | Backend, lalu bot | daftar jalur di `TradingController.php` | `kontrak/cek.mjs` |
| Tampilan Trading | Bot | `docs/openapi.yaml` di repo bot | pemeriksaan tipe dengan kontrak terbaru |
| Backend | Bot | `docs/openapi.yaml` di repo bot | `kontrak/cek.mjs` |
| Bot | Agen AI | `docs/kontrak-agen/` di repo bot | test Go dan Python di repo bot |

Workflow `Kontrak` berjalan di setiap pull request keempat repo. Yang diperiksa hanya "yang dipakai harus
disediakan", jadi menambah jalur atau field baru selalu lolos.

## Mengubah kontrak

1. **Menambah:** ubah penyedianya dulu sampai staging, baru pemakainya.
2. **Menghapus atau mengganti nama:** tambahkan yang baru, pindahkan semua pemakai, baru hapus yang lama.

Menjalankan sendiri, dengan kelima repo bersebelahan:

```bash
npm ci
npm run kontrak -- ../indodax-safe-mode-bot ../Multifunction-APP ../Multifunction-APP-FR ../indodax-safe-mode-dashboard
```
