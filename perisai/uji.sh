#!/bin/bash
# Menguji perisai di server tiruan (Docker) dengan nginx, PHP, dan penjaga sungguhan. Hanya systemd yang dipalsukan.
set -euo pipefail
cd "$(dirname "$0")/.."
docker run --rm -i -v "$PWD:/repo:ro" "${IMAGE:-debian:trixie-slim}" bash -s <<'D'
set -u
apt-get update -qq >/dev/null && apt-get install -y -qq --no-install-recommends nginx php-fpm python3 curl >/dev/null 2>&1 || { echo "alat uji gagal dipasang"; exit 1; }
# Server lama: satu situs sederhana, PHP yang menjawab alamat pengunjung menurut Laravel.
mkdir -p /run/php /var/www/my-app/public /var/www/multifunction-fr/assets /root/safe-mode
$(ls /usr/sbin/php-fpm*) && ln -sf "$(ls /run/php/php8*-fpm.sock)" /var/run/php/php8.5-fpm.sock
cat >/var/www/my-app/public/index.php <<'P'
<?php if (str_contains($_SERVER['REQUEST_URI'], 'portfolio')) file_put_contents('/var/hitung/n', 'x', FILE_APPEND);
echo json_encode([$_SERVER['REMOTE_ADDR'], $_SERVER['HTTP_X_FORWARDED_FOR'] ?? '', strlen(file_get_contents('php://input'))]);
P
install -d -o www-data /var/hitung
echo vue >/var/www/multifunction-fr/index.html; echo js >/var/www/multifunction-fr/assets/a.js
printf 'API_SECRET=jangan-tersalin\nTELEGRAM_BOT_TOKEN=\nTELEGRAM_CHAT_ID=\n' >/root/safe-mode/.env
S=/etc/nginx/sites-available/my-app; rm /etc/nginx/sites-enabled/default; ln -s $S /etc/nginx/sites-enabled/
cat >$S <<'N'
server { listen 80 default_server; root /var/www/multifunction-fr;
  location / { try_files $uri /index.html; }
  location /api/ { include fastcgi_params; fastcgi_pass unix:/var/run/php/php8.5-fpm.sock; fastcgi_param SCRIPT_FILENAME /var/www/my-app/public/index.php; } }
N
cp $S /tmp/lama; nginx
cat >/usr/local/bin/systemctl <<'P'
#!/bin/bash
mati() { [ ! -f /tmp/pid ] || kill "$(cat /tmp/pid)" 2>/dev/null; rm -f /tmp/pid; }
case "$*" in
    restart*) mati; [ ! -f /tmp/rusak ] || exit 0
        install -d -o perisai -m 755 /var/lib/multifunction-perisai
        setpriv --reuid=perisai --regid=perisai --groups="$(getent group adm | cut -d: -f3)" python3 -I /usr/local/lib/multifunction-perisai/jaga.py >/tmp/jaga.log 2>&1 & echo $! >/tmp/pid ;;
    is-active*) [ -f /tmp/pid ] && kill -0 "$(cat /tmp/pid)" ;;
    disable*) mati ;;
esac
P
chmod +x /usr/local/bin/systemctl

gagal=0
ok() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "GAGAL $1: ingin $3, dapat $2"; gagal=1; fi; }
# minta <ip pengunjung> <alamat> [pilihan curl]
minta() { local ip=$1 u=$2; shift 2; curl -s --path-as-is -o /dev/null -w '%{http_code}' -H "CF-Connecting-IP: $ip" "$@" "http://127.0.0.1$u"; }
# banjir <ip> <jumlah> <alamat>: serentak; menulis jumlah per status
banjir() { seq "$2" | sed "s|.*|url=http://127.0.0.1$3\noutput=/dev/null|" >/tmp/daftar; curl -s -Z --parallel-max 40 -H "CF-Connecting-IP: $1" -w '%{http_code}\n' -K /tmp/daftar | sort | uniq -c | awk '{printf "%s=%s ", $2, $1}'; }
ada() { [[ "$2" == *"$1="* ]] && echo ya || echo tidak; }

touch /tmp/rusak; bash /repo/perisai/pasang.sh >/tmp/p.log 2>&1; ok "penjaga rusak: pemasang gagal" $? 1
cmp -s $S /tmp/lama; ok "penjaga rusak: nginx dikembalikan" $? 0; rm /tmp/rusak
bash /repo/perisai/pasang.sh >/tmp/p.log 2>&1; r=$?; ok "pemasangan" $r 0; [ $r = 0 ] || { cat /tmp/p.log /tmp/jaga.log; exit 1; }
ok "kunci bursa tidak tersalin" "$(grep -c SECRET /etc/multifunction-perisai.env)" 0
ok "izin rahasia" "$(stat -c %a /etc/multifunction-perisai.env)" 600

ok "alamat palsu kiriman pengunjung diganti" "$(curl -s -H 'CF-Connecting-IP: 198.51.100.1' -H 'X-Forwarded-For: 1.2.3.4' http://127.0.0.1/api/x)" '["198.51.100.1","198.51.100.1",0]'
r=$(banjir 198.51.100.2 150 /assets/a.js); ok "membuka halaman berat tidak ditolak" "$r" "200=150 "
head -c 2200000 /dev/zero >/tmp/potong
ok "unggah potongan 2 MB" "$(minta 198.51.100.3 /graphql --data-binary @/tmp/potong)" 200
head -c 11000000 /dev/zero >/tmp/besar
ok "kiriman raksasa ditolak" "$(minta 198.51.100.3 /graphql --data-binary @/tmp/besar)" 413
 r=$(for i in $(seq 60); do minta 198.51.100.$((i + 20)) "/api/portfolio?x=$i"; echo; done | sort | uniq -c | xargs)
ok "data umum: 60 pengunjung dijawab" "$r" "60 200"
ok "data umum: PHP hampir tidak tersentuh" "$(n=$(wc -c </var/hitung/n) && [ "$n" -ge 1 ] && [ "$n" -le 8 ] && echo ya)" ya

r=$(banjir 203.0.113.9 1500 /); echo "      1500 permintaan: $r"; ok "banjir ditolak" "$(ada 429 "$r")" ya; sleep 2.5
ok "pembanjir diblokir" "$(minta 203.0.113.9 /)" 403
ok "pengunjung lain tetap masuk" "$(minta 198.51.100.4 /)" 200
r=$(banjir 192.168.0.5 1500 /); ok "jaringan rumah tidak dibatasi" "$r" "200=1500 "
n=$(wc -l </var/log/nginx/access.log); banjir 203.0.113.9 300 / >/dev/null; ok "yang diblokir tidak memenuhi catatan" "$(($(wc -l </var/log/nginx/access.log) - n))" 0

for u in "/?id=1%27%20OR%20%271%27=%271" "/?id=1+union+all+select+1,2" "/?q=%3Cscript%3E" "/?f=..%2f..%2frahasia" "/.env"; do ok "ditolak: $u" "$(minta 2001:db8:a:b::1 "$u")" 403; done
for u in "/?q=toko+buku+and+kopi" "/?pair=btc_idr&limit=50" "/login" "/?q=O%27Brien"; do ok "dibiarkan: $u" "$(minta 198.51.100.5 "$u")" 200; done
sleep 2.5
ok "pencari celah diblokir" "$(minta 2001:db8:a:b::1 /)" 403
ok "alamat lain di blok IPv6 yang sama" "$(minta 2001:db8:a:b:9:8:7:6 /)" 403
ok "blok IPv6 lain" "$(minta 2001:db8:a:c::1 /)" 200

J="python3 -I /usr/local/lib/multifunction-perisai/jaga.py"
ok "daftar blokir" "$($J daftar | wc -l)" 2
$J lepas 203.0.113.9 >/dev/null; ok "blokir dilepas" "$(minta 203.0.113.9 /)" 200
mv /var/log/nginx/perisai.log /var/log/nginx/perisai.log.1; nginx -s reopen; sleep 1.5
for i in 1 2 3 4 5; do minta 203.0.113.77 /.env >/dev/null; done; sleep 2.5
ok "tetap berjaga sesudah catatan berganti" "$(minta 203.0.113.77 /)" 403

bash /repo/perisai/pasang.sh kembali >/dev/null 2>&1; cmp -s $S /tmp/lama; ok "dibatalkan: nginx seperti semula" $? 0
sleep 1; ok "dibatalkan: situs menjawab" "$(minta 203.0.113.77 /)" 200
exit $gagal
D
