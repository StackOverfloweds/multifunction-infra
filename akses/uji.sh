#!/bin/bash
# Menguji tutup-akses.sh di server tiruan (Docker): dua jaringan sungguhan untuk nftables; systemd, situs, dan bot dipalsukan.
set -euo pipefail
cd "$(dirname "$0")"
docker run --rm -i --privileged -v "$PWD:/akses:ro" "${IMAGE:-debian:trixie-slim}" bash -s <<'D'
set -u
apt-get update -qq >/dev/null && apt-get install -y -qq nftables iproute2 python3 curl >/dev/null 2>&1 || { echo "alat uji gagal dipasang"; exit 1; }

# Jaringan: wifi dan tailscale0
for n in "wifi wlan0 10.1.0" "ts tailscale0 10.2.0"; do
    set -- $n
    ip netns add $1; ip link add $2 type veth peer name eth0 netns $1
    ip addr add $3.1/24 dev $2; ip link set $2 up
    ip -n $1 addr add $3.2/24 dev eth0; ip -n $1 link set eth0 up
done
for p in 5432 6379 80; do python3 -m http.server $p >/dev/null 2>&1 & done

# Server tiruan
useradd -m home; H=/home/home/safe-mode; W=/var/www/my-app; F=/palsu; mkdir -p $H $W $F /etc/cloudflared
echo "API_TOKEN=rahasia
API_ADDR=10.2.0.1:8080" >$H/.env
echo "TRADING_BOT_URL=http://10.2.0.1:8080
APP_KEY=rahasia" >$W/.env
mkdir -p $W/bootstrap/cache; echo rahasia >$W/bootstrap/cache/config.php
chown -R home $H $W; chown -R www-data:www-data $W/bootstrap/cache; chmod 775 $W/.env; chmod 2775 $W/bootstrap/cache
printf 'ingress:\n  - hostname: situs.test\n    service: http://localhost:80\n' >/etc/cloudflared/config.yml
touch $F/on-cloudflared $F/on-cloudflared-quick $F/on-quick-tunnel
echo '"pairs":[],"idr_held":0' >$F/status

cat >/usr/local/bin/bot.py <<'P'
import http.server, os
env = dict(l.strip().split("=", 1) for l in open("/home/home/safe-mode/.env") if "=" in l)
host, port = env["API_ADDR"].split(":")
if os.path.exists("/palsu/bot-rusak") and host == "127.0.0.1": raise SystemExit
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(s):
        ok = s.headers.get("Authorization") == "Bearer rahasia"
        s.send_response(200 if ok else 401); s.end_headers()
        s.wfile.write(('{"cycle":{"count":3},' + open("/palsu/status").read().strip() + "}").encode() if ok else b"")
    def log_message(s, *a): pass
http.server.HTTPServer.allow_reuse_address = True
http.server.HTTPServer((host, int(port)), H).serve_forever()
P
cat >/usr/local/bin/systemctl <<'P'
#!/bin/bash
F=/palsu; echo "$*" >>$F/log; a=(); now=
for x; do case $x in --now) now=1 ;; -q | --user) ;; *) a+=("$x") ;; esac; done
bot() { [ -f $F/pid ] && kill $(cat $F/pid) 2>/dev/null; sleep 0.3; python3 /usr/local/bin/bot.py >/dev/null 2>&1 & echo $! >$F/pid; }
case ${a[0]} in
    restart) case ${a[1]} in safe-mode-bot) bot ;; multifunction-akses) nft -f /etc/multifunction-akses.nft ;; esac ;;
    is-active | is-enabled) [ -f $F/on-${a[1]} ] ;;
    enable) for u in "${a[@]:1}"; do touch $F/on-$u; done ;;
    disable) for u in "${a[@]:1}"; do rm -f $F/on-$u; [ $u != multifunction-akses ] || nft delete table inet multifunction_akses; done ;;
esac
P
cat >/usr/local/bin/sudo <<'P'
#!/bin/bash
shift; u=$1; shift; exec setpriv --reuid=$u --regid=$u --init-groups env "$@"
P
cat >/usr/local/bin/php <<'P'
#!/bin/bash
echo "php $* $PWD" >>/palsu/log
P
cat >/usr/local/bin/curl <<'P'
#!/bin/bash
[[ "$*" == *situs.test* ]] || exec /usr/bin/curl "$@"
[ ! -f /palsu/situs-mati ] && { [ ! -f /palsu/butuh-quick ] || [ -f /palsu/on-quick-tunnel ]; }
P
chmod 755 /usr/local/bin/*; chmod 777 $F; touch $F/log; chmod 666 $F/log
systemctl restart safe-mode-bot; sleep 1; chmod 666 $F/pid; chown home $F/pid; kill $(cat $F/pid); setpriv --reuid=home --regid=home --clear-groups systemctl --user restart safe-mode-bot; sleep 1

bad=0
ok() { if eval "$2"; then echo "ok    $1"; else echo "GAGAL $1"; bad=1; fi; }
run() { SUDO_USER=home WAIT=6 bash /akses/tutup-akses.sh "$@" >$F/out 2>&1; }
from() { ip netns exec $1 /usr/bin/curl -s -m 1 -o /dev/null http://$2/; }
addr() { grep API_ADDR $H/.env | cut -d= -f2; }

ok "tanpa sudo dari pengguna ditolak" '! SUDO_USER= bash /akses/tutup-akses.sh >/dev/null'
A=$(cat $H/.env $W/.env | md5sum); L=$(wc -l <$F/log)
run; ok "periksa berhasil dan tidak mengubah apa pun" '[ $? = 0 ] && [ "$A" = "$(cat $H/.env $W/.env | md5sum)" ] && ! tail -n +$((L + 1)) $F/log | grep -qvE "^is-" && [ ! -d /var/lib/multifunction-akses ]'
ok "wifi awalnya bisa ke database" 'from wifi 10.1.0.1:5432'

echo '"pairs":[{"pair":"btc_idr","position":{"qty":1}}],"idr_held":0' >$F/status
run pasang bot; ok "bot yang memegang koin tidak disentuh" '[ $? = 1 ] && [ $(addr) = 10.2.0.1:8080 ] && grep -q btc_idr $F/out'
echo '"pairs":[],"idr_held":0' >$F/status
touch $F/bot-rusak; run pasang bot; ok "bot yang gagal dikembalikan ke alamat lama" '[ $? = 1 ] && [ $(addr) = 10.2.0.1:8080 ] && grep -q "=http://10.2.0.1:8080" $W/.env && ! grep -q BAHAYA $F/out'
rm $F/bot-rusak
touch $F/situs-mati; run pasang tunnel; ok "tunnel dibiarkan bila situs tidak sehat" '[ $? = 1 ] && [ -f $F/on-quick-tunnel ]'; rm $F/situs-mati
touch $F/butuh-quick; run pasang tunnel; ok "tunnel dinyalakan lagi bila ternyata dibutuhkan" '[ $? = 1 ] && [ -f $F/on-quick-tunnel ] && [ -f $F/on-cloudflared-quick ]'; rm $F/butuh-quick

for i in 1 2; do run pasang; ok "pasang ke-$i" '[ $? = 0 ]'; done
ok "database tertutup dari wifi" '! from wifi 10.1.0.1:5432 && ! from wifi 10.1.0.1:6379'
ok "database terbuka dari Tailscale dan server" 'from ts 10.2.0.1:5432 && from ts 10.2.0.1:6379 && /usr/bin/curl -s -o /dev/null 127.0.0.1:5432'
ok "web tetap terbuka dari wifi" 'from wifi 10.1.0.1:80'
ok "API bot hanya dari server" '! from ts 10.2.0.1:8080 && [ $(addr) = 127.0.0.1:8080 ] && grep -q "=http://127.0.0.1:8080" $W/.env && /usr/bin/curl -s -o /dev/null 127.0.0.1:8080'
ok "tunnel sementara mati, yang utama hidup" '[ ! -f $F/on-quick-tunnel ] && [ ! -f $F/on-cloudflared-quick ] && [ -f $F/on-cloudflared ]'
ok "izin .env" '[ "$(stat -c "%a %U:%G" $W/.env)" = "640 home:www-data" ] && [ "$(stat -c %U $H/.env)" = home ]'
ok "salinan .env hanya untuk PHP dan pemiliknya" '! setpriv --reuid=nobody --regid=nogroup --clear-groups cat $W/bootstrap/cache/config.php 2>/dev/null && setpriv --reuid=www-data --regid=www-data --clear-groups cat $W/bootstrap/cache/config.php >/dev/null && setpriv --reuid=www-data --regid=www-data --clear-groups touch $W/bootstrap/cache/baru'
ok "konfigurasi backend dimuat ulang" 'grep -q "php artisan config:cache /var/www/my-app" $F/log'

run kembali; ok "kembali" '[ $? = 0 ] && [ $(addr) = 10.2.0.1:8080 ] && [ -f $F/on-quick-tunnel ] && from wifi 10.1.0.1:5432 && from ts 10.2.0.1:8080 && [ $(stat -c %a $W/.env) = 775 ] && [ $(stat -c %a $W/bootstrap/cache) = 2775 ]'
[ $bad = 0 ] || cat $F/out
exit $bad
D
