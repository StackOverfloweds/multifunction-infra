#!/bin/bash
# Memasang perisai: aturan nginx dan penjaga pemblokir. Jalankan di server:
#   sudo bash perisai/pasang.sh            memasang atau memperbarui
#   sudo bash perisai/pasang.sh kembali    membatalkan semuanya
# Folder nginx/ dari repo ini harus berada di sebelah folder perisai/.
set -euo pipefail

[ "$(id -u)" = 0 ] || { echo "Jalankan dengan sudo."; exit 1; }
HERE=$(cd "$(dirname "$0")" && pwd)
SITE=${SITE:-/etc/nginx/sites-available/my-app}
BOT_ENV=${BOT_ENV:-$(getent passwd "${SUDO_USER:-root}" | cut -d: -f6)/safe-mode/.env}
OLD=$SITE.sebelum-perisai
APP=/usr/local/lib/multifunction-perisai/jaga.py
ENVF=/etc/multifunction-perisai.env
UNIT=/etc/systemd/system/multifunction-perisai.service

status() { curl -s -m 20 -o /dev/null -w '%{http_code}' "http://127.0.0.1$1" || true; }
kembali() {
    [ -f "$OLD" ] || { echo "Tidak ada cadangan $OLD."; return 1; }
    cp "$OLD" "$SITE"
    nginx -t && nginx -s reload && rm "$OLD"
    systemctl disable -q --now multifunction-perisai || true
    rm -f "$UNIT" "$ENVF" "$APP"
    systemctl daemon-reload
}

if [ "${1:-}" = kembali ]; then
    kembali
    echo "Perisai dilepas; pengaturan nginx sebelumnya dipakai lagi."
    exit
fi

halaman=$(status /); data=$(status /api/portfolio)
[ -f "$OLD" ] || cp "$SITE" "$OLD"

# Pengguna sendiri yang hanya bisa membaca catatan nginx (grup adm).
id perisai >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin perisai
install -D -m 755 "$HERE/jaga.py" "$APP"
# Hanya dua baris Telegram yang disalin; kunci bursa tidak ikut.
(umask 077; grep -E '^TELEGRAM_(BOT_TOKEN|CHAT_ID)=' "$BOT_ENV" >"$ENVF" 2>/dev/null) || echo "Telegram belum diisi di $BOT_ENV; perisai tetap bekerja tanpa pesan."
cat >"$UNIT" <<U
[Unit]
Description=Memblokir alamat yang menyerang situs
After=nginx.service

[Service]
ExecStart=/usr/bin/python3 -I $APP
User=perisai
SupplementaryGroups=adm
EnvironmentFile=-$ENVF
StateDirectory=multifunction-perisai
StateDirectoryMode=0755
Restart=always
RestartSec=5
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
MemoryMax=150M

[Install]
WantedBy=multi-user.target
U

sehat() {
    SITE=$SITE bash "$HERE/../nginx/pasang.sh" || return 1
    systemctl daemon-reload && systemctl enable -q multifunction-perisai && systemctl restart multifunction-perisai || return 1
    sleep 3
    systemctl is-active -q multifunction-perisai || { echo "Penjaga tidak mau menyala."; return 1; }
    [ "$(status /)" = "$halaman" ] && [ "$(status /api/portfolio)" = "$data" ] || { echo "Situs menjawab berbeda dari sebelumnya."; return 1; }
}
if ! sehat; then
    kembali
    echo "GAGAL. Semua dikembalikan seperti semula."
    exit 1
fi
echo "Perisai terpasang. Untuk membatalkan: sudo bash $0 kembali"
