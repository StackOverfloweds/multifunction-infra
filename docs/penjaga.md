# Penjaga server

Server yang mati mendadak tidak sempat mengirim pesan, jadi yang mengabarkan harus berada di luar server. Penjaga ini
program kecil di Cloudflare, di akun yang sudah dipakai domain ini. Ia membuka situs setiap 30 detik dan mengirim pesan
Telegram bila tiga kali berturut-turut gagal, biasanya sekitar satu menit setelah server mati. Ia mengabari lagi saat
server terjangkau.

Pasang sekali dari komputer Anda, bukan dari server:

```bash
bash penjaga/pasang.sh /lokasi/bot/.env https://alamat-situs
```

Skrip menampilkan alamat dan kode untuk masuk ke Cloudflare, lalu menyimpan token Telegram, chat ID, dan alamat situs sebagai rahasia
di akun itu. Jalankan ulang bila salah satunya berganti.

- Penjaga tidak bisa membedakan listrik putus, internet putus, dan tunnel Cloudflare yang mati.
- Bot yang mati sementara servernya hidup dikabarkan oleh `safe-mode-pantau` di server, bukan oleh penjaga ini.
- Restart biasa ikut dikabarkan bila lebih lama dari sekitar satu menit.
- Menghapusnya: `cd penjaga && npx wrangler delete`.
