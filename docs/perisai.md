# Perisai

Menahan banjir permintaan dan pencari celah sebelum sampai ke aplikasi.

| Serangan | Yang terjadi |
|---|---|
| Satu IP mengirim terlalu cepat | Di atas 30 permintaan per detik (15 untuk API), dengan kelonggaran 200 (80 untuk API), ditolak dengan 429 |
| Satu IP terus membanjiri | 100 penolakan dalam semenit: diblokir |
| Mencari celah: SQL injection, XSS, `../`, `.env`, `.git`, `wp-login.php` | Langsung ditolak 403; lima kali dalam 10 menit: diblokir |
| Banyak IP sekaligus | Halaman depan dijawab dari simpanan nginx tanpa menyentuh PHP; kabar darurat ke Telegram |
| Pengirim yang sengaja lambat, kiriman raksasa | Diputus setelah 10-30 detik; paling besar 10 MB |

Blokir pertama satu jam, lalu dua kali lipat setiap mengulang, paling lama tujuh hari, dan dibuka sendiri. Jaringan
rumah, Tailscale, dan server sendiri tidak pernah dibatasi. Bot trading tidak melewati jalur ini.

SQL injection terutama dicegah oleh backend, yang selalu memakai query berparameter. Pemeriksaan di sini hanya melihat
alamat, bukan isi kiriman.

## Memasang

```bash
ssh home@server mkdir -p perisai-pasang
scp -r nginx perisai home@server:perisai-pasang/
ssh -t home@server sudo bash perisai-pasang/perisai/pasang.sh            # kembali = membatalkan
```

Pemasang membandingkan jawaban situs sebelum dan sesudahnya, dan mengembalikan semuanya bila berbeda. Jalankan ulang
bila token Telegram berganti.

## Sehari-hari

```bash
sudo /usr/local/lib/multifunction-perisai/jaga.py daftar
sudo /usr/local/lib/multifunction-perisai/jaga.py lepas 203.0.113.9
journalctl -u multifunction-perisai
```

Kabar blokir digabung paling sering setengah jam sekali, pukul 07.00-22.00 WITA. Kabar situs dibanjiri dikirim kapan saja.

## Batasnya

Serangan yang memenuhi internet rumah atau tunnel hanya bisa ditahan Cloudflare. Di dashboard Cloudflare nyalakan
**Bot Fight Mode**, dan **Under Attack Mode** saat serangan besar berlangsung.

Ujinya: `python3 perisai/jaga_test.py` dan `bash perisai/uji.sh` (butuh Docker).
