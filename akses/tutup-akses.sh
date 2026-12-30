#!/bin/bash
# Menutup akses yang tidak perlu di server. Jalankan di server:
#   sudo bash tutup-akses.sh                     memeriksa saja, tidak mengubah apa pun
#   sudo bash tutup-akses.sh pasang [bagian...]  menutup; tanpa bagian berarti semuanya
#   sudo bash tutup-akses.sh kembali [bagian...] mengembalikan
#
# Bagian:
#   berkas    .env backend dan salinannya hanya bisa dibaca pemiliknya dan PHP
#   database  PostgreSQL dan Redis hanya bisa dihubungi dari server ini dan Tailscale
#   tunnel    tunnel Cloudflare sementara dimatikan; tunnel utama tidak disentuh
#   bot       API bot hanya bisa dihubungi dari server ini; bot dimulai ulang beberapa detik
set -uo pipefail

[ "$(id -u)" = 0 ] || { echo "Jalankan dengan sudo."; exit 1; }
WHO=${SUDO_USER:-}
[ -n "$WHO" ] && [ "$WHO" != root ] || { echo "Jalankan lewat sudo dari pengguna pemilik bot, bukan langsung sebagai root."; exit 1; }
BOT=${BOT:-$(getent passwd "$WHO" | cut -d: -f6)/safe-mode}
WEB=${WEB:-/var/www/my-app}
SAVE=${SAVE:-/var/lib/multifunction-akses}   # nilai lama, untuk "kembali"
TUNNEL=${TUNNEL:-/etc/cloudflared/config.yml}
QUICK="cloudflared-quick quick-tunnel"
UNIT=/etc/systemd/system/multifunction-akses.service
RULES=/etc/multifunction-akses.nft

as_user() { sudo -u "$WHO" "XDG_RUNTIME_DIR=/run/user/$(id -u "$WHO")" "$@"; }
value() { grep "^$2=" "$1" | tail -1 | cut -d= -f2-; }
# Dijalankan sebagai pemiliknya supaya kepemilikan berkas tidak berubah menjadi root.
put() { as_user sed -i "s|^$2=.*|$2=$3|" "$1" && [ "$(value "$1" "$2")" = "$3" ]; }
keep() { [ -f "$SAVE/$1" ] || printf '%s\n' "$2" >"$SAVE/$1"; }
old() { cat "$SAVE/$1" 2>/dev/null; }

# ---- berkas
# Laravel menyalin isi .env ke bootstrap/cache/config.php setiap deploy, jadi yang ditutup foldernya.
CACHE=$WEB/bootstrap/cache
berkas_periksa() {
    echo "  izin $WEB/.env: $(stat -c '%a %U:%G' "$WEB/.env") (seharusnya 640)"
    echo "  izin $CACHE: $(stat -c '%a %U:%G' "$CACHE") (seharusnya berakhir 0)"
}
berkas_pasang() {
    keep berkas "$(stat -c '%a %U:%G' "$WEB/.env")"
    keep cache "$(stat -c '%a' "$CACHE")"
    chgrp www-data "$WEB/.env" && chmod 640 "$WEB/.env" && chmod o= "$CACHE"
}
berkas_kembali() {
    local m
    [ -f "$SAVE/berkas" ] || [ -f "$SAVE/cache" ] || { echo "  tidak ada yang perlu dikembalikan"; return 0; }
    if m=$(old berkas); then chown "${m#* }" "$WEB/.env" && chmod "${m%% *}" "$WEB/.env" && rm "$SAVE/berkas" || return 1; fi
    if m=$(old cache); then chmod "$m" "$CACHE" && rm "$SAVE/cache"; fi
}

# ---- database
database_periksa() {
    ss -ltnH '( sport = :5432 or sport = :6379 )' | awk '{print "  didengarkan di " $4}'
    if nft list table inet multifunction_akses >/dev/null 2>&1; then echo "  penutup: terpasang"; else echo "  penutup: belum terpasang"; fi
    if command -v ufw >/dev/null; then
        echo "  aturan ufw yang ada:"
        ufw status verbose | grep -E '^Status|^Default|5432|6379|Anywhere +ALLOW|tailscale' | sed 's/^/    /'
    fi
}
database_pasang() {
    # Tabel sendiri, jadi aturan ufw tidak diubah. Berdasarkan nama antarmuka supaya tetap berlaku
    # walau alamat berganti atau Tailscale terlambat menyala.
    cat >"$RULES" <<'R'
table inet multifunction_akses
delete table inet multifunction_akses
table inet multifunction_akses {
    chain masuk {
        type filter hook input priority -10; policy accept;
        iifname != { "lo", "tailscale0" } tcp dport { 5432, 6379 } drop
    }
}
R
    cat >"$UNIT" <<U
[Unit]
Description=Menutup PostgreSQL dan Redis dari luar server dan Tailscale
Before=postgresql.service redis-server.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/sbin/nft -f $RULES
ExecStop=/usr/sbin/nft delete table inet multifunction_akses

[Install]
WantedBy=multi-user.target
U
    nft -c -f "$RULES" && systemctl daemon-reload && systemctl enable -q multifunction-akses &&
        systemctl restart multifunction-akses && nft list table inet multifunction_akses >/dev/null
}
database_kembali() {
    [ -f "$UNIT" ] || { echo "  tidak ada yang perlu dikembalikan"; return 0; }
    systemctl disable -q --now multifunction-akses && rm -f "$UNIT" "$RULES" && systemctl daemon-reload
}

# ---- tunnel
site_ok() {
    local host i
    host=$(sed -nE 's/^[ -]*hostname: *([^ ]+).*/\1/p' "$TUNNEL" 2>/dev/null | head -1)
    [ -n "$host" ] || { echo "  alamat situs tidak ditemukan di $TUNNEL"; return 1; }
    for i in 1 2 3 4 5; do
        curl -sf -m 10 -o /dev/null "https://$host/" && return 0
        sleep 2
    done
    echo "  https://$host/ tidak menjawab"
    return 1
}
tunnel_periksa() {
    local u
    for u in cloudflared $QUICK; do echo "  $u: $(systemctl is-active "$u")"; done
    site_ok && echo "  situs utama menjawab lewat tunnel utama atau sementara"
}
tunnel_pasang() {
    local u on=""
    systemctl is-active -q cloudflared && site_ok || { echo "  tunnel utama tidak sehat; tunnel sementara dibiarkan"; return 1; }
    for u in $QUICK; do systemctl is-enabled -q "$u" 2>/dev/null && on="$on $u"; done
    [ -n "$on" ] || { echo "  sudah mati"; return 0; }
    keep tunnel "$on"
    systemctl disable -q --now $on && site_ok && return 0
    echo "  situs bermasalah sesudahnya; tunnel sementara dinyalakan lagi"
    tunnel_kembali
    return 1
}
tunnel_kembali() {
    local on; on=$(old tunnel) || { echo "  tidak ada yang perlu dikembalikan"; return 0; }
    systemctl enable -q --now $on && rm "$SAVE/tunnel"
}

# ---- bot
# Mengembalikan 0 bila bot sehat dan tidak memegang koin atau order.
idle() {
    api "$1" | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
    busy = [p["pair"] for p in d["pairs"] if p.get("position") or p.get("order")]
except Exception:
    sys.exit("  bot tidak bisa dibaca")
if busy or d["idr_held"] > 0:
    sys.exit("  bot sedang memegang koin atau order: " + ", ".join(busy))'
}
api() {
    printf 'header = "Authorization: Bearer %s"\n' "$(value "$BOT/.env" API_TOKEN)" |
        curl -sf -m 5 -K - "http://$1/api/v1/status" 2>/dev/null
}
alive() {
    local end=$((SECONDS + ${WAIT:-60}))
    while [ $SECONDS -lt $end ]; do
        api "$1" | grep -qE '"cycle":\{"count":[1-9]' && return 0
        sleep 2
    done
    return 1
}
# move <alamat bot> <url di backend>
move() {
    put "$BOT/.env" API_ADDR "$1" && put "$WEB/.env" TRADING_BOT_URL "$2" &&
        as_user systemctl --user restart safe-mode-bot && alive "$1" &&
        (cd "$WEB" && as_user php artisan config:cache >/dev/null)
}
bot_periksa() {
    local a; a=$(value "$BOT/.env" API_ADDR)
    echo "  API bot di $a (seharusnya 127.0.0.1), dipanggil backend lewat $(value "$WEB/.env" TRADING_BOT_URL)"
    idle "$a" && echo "  bot sehat dan tidak memegang koin; aman dimulai ulang"
}
bot_pasang() {
    local a url; a=$(value "$BOT/.env" API_ADDR); url=$(value "$WEB/.env" TRADING_BOT_URL)
    [ -n "$a" ] && [ -n "$url" ] || { echo "  API_ADDR atau TRADING_BOT_URL belum diisi"; return 1; }
    [ "${a%:*}" != 127.0.0.1 ] || { echo "  sudah tertutup"; return 0; }
    idle "$a" || return 1
    keep bot "$a $url"
    move "127.0.0.1:${a##*:}" "http://127.0.0.1:${a##*:}" && return 0
    echo "  bot tidak menjawab di alamat baru; dikembalikan"
    move "$a" "$url" && rm "$SAVE/bot" || echo "  BAHAYA: bot juga tidak menjawab di alamat lama. Periksa: systemctl --user status safe-mode-bot"
    return 1
}
bot_kembali() {
    local m; m=$(old bot) || { echo "  tidak ada yang perlu dikembalikan"; return 0; }
    idle "$(value "$BOT/.env" API_ADDR)" || return 1
    move "${m% *}" "${m#* }" && rm "$SAVE/bot"
}

DO=${1:-periksa}
[ $# -gt 0 ] && shift
case $DO in periksa | pasang | kembali) ;; *) echo "Pilihan: periksa, pasang, kembali"; exit 2 ;; esac
[ $# -gt 0 ] || set -- berkas database tunnel bot # bot terakhir karena dimulai ulang
for part; do
    case $part in berkas | database | tunnel | bot) ;; *) echo "Bagian tidak dikenal: $part"; exit 2 ;; esac
done
[ "$DO" = periksa ] || install -d -m 700 "$SAVE"

fail=0
for part; do
    echo "$part:"
    if "${part}_$DO"; then
        [ "$DO" = periksa ] || echo "  selesai"
    else
        [ "$DO" = periksa ] || { echo "  GAGAL"; fail=1; }
    fi
done
exit $fail
