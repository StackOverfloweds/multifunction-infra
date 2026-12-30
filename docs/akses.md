# Menutup akses server

| Bagian | Sebelum | Sesudah |
|---|---|---|
| `berkas` | `.env` backend dan salinannya di `bootstrap/cache` terbaca semua pengguna server | hanya pemiliknya dan PHP |
| `database` | PostgreSQL dan Redis mendengarkan di semua jaringan | hanya server ini dan Tailscale |
| `tunnel` | tunnel `trycloudflare.com` sementara ikut membuka situs | hanya tunnel utama |
| `bot` | API bot terjangkau dari Tailscale | hanya backend di server ini |

```bash
scp akses/tutup-akses.sh home@server:
ssh -t home@server sudo bash tutup-akses.sh           # memeriksa saja
ssh -t home@server sudo bash tutup-akses.sh pasang    # menutup semuanya
ssh -t home@server sudo bash tutup-akses.sh kembali   # membatalkan
```

Setiap bagian bisa dijalankan sendiri, misalnya `pasang database tunnel`. SSH dan situs tidak disentuh.

- **bot** dimulai ulang beberapa detik. Ditolak bila bot sedang memegang koin atau order, dan alamat lama
  dipasang lagi bila bot tidak menjawab. Sesudahnya dashboard di komputer lain hanya bisa lewat menu Trading.
- **tunnel** hanya dimatikan bila situs utama menjawab, dan dinyalakan lagi bila situs bermasalah sesudahnya.
- **database** memakai tabel nftables sendiri, jadi aturan `ufw` tidak berubah.

Ujinya: `bash akses/uji.sh` (butuh Docker).
