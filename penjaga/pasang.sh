#!/bin/bash
# Memasang penjaga ke akun Cloudflare Anda. Pakai: bash penjaga/pasang.sh <file .env bot> <alamat situs>
# Aman dijalankan ulang, misalnya setelah token Telegram diganti.
set -euo pipefail
ENV=${1:-} SITUS=${2:-}
SITUS=${SITUS%/}
[ -r "$ENV" ] && [[ $SITUS =~ ^https://[a-zA-Z0-9.-]+$ ]] || { echo "Pakai: bash penjaga/pasang.sh <file .env bot> https://alamat-situs"; exit 1; }
cd "$(dirname "$0")" && ENV=$(cd "$OLDPWD" && realpath "$ENV")
WRANGLER=(npx --yes wrangler@4.177.0)

ambil() { grep -E "^$1=" "$ENV" | tail -1 | cut -d= -f2- | tr -d "\"' \r"; }
TOKEN=$(ambil TELEGRAM_BOT_TOKEN || true) CHAT=$(ambil TELEGRAM_CHAT_ID || true)
[[ $TOKEN =~ ^[0-9]+:[A-Za-z0-9_-]+$ && $CHAT =~ ^-?[0-9]+$ ]] || { echo "TELEGRAM_BOT_TOKEN atau TELEGRAM_CHAT_ID di $ENV kosong atau salah."; exit 1; }

if ! "${WRANGLER[@]}" whoami 2>/dev/null | grep -qi "account id"; then
    echo "Buka alamat di bawah, masuk ke akun Cloudflare yang memegang domain Anda, lalu ketik kodenya. Waktunya 5 menit."
    "${WRANGLER[@]}" login --device --scopes account:read user:read workers_scripts:write ||
        { echo "Login belum selesai, belum ada yang dipasang. Jalankan lagi perintah yang sama."; exit 1; }
fi
umask 077
RAHASIA=$(mktemp)
trap 'rm -f "$RAHASIA"' EXIT
printf '{"TELEGRAM_BOT_TOKEN":"%s","TELEGRAM_CHAT_ID":"%s","SITUS":"%s"}' "$TOKEN" "$CHAT" "$SITUS" >"$RAHASIA"
"${WRANGLER[@]}" deploy --secrets-file "$RAHASIA"
echo
echo "Terpasang. Dalam beberapa menit Telegram menerima pesan \"Penjaga server aktif\"."
