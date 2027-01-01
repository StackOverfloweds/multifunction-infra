#!/bin/bash
# Menguji nginx.conf di dalam Docker: ke mana setiap alamat diarahkan. PHP sengaja tidak ada, jadi 502 = sampai ke Laravel.
set -euo pipefail
cd "$(dirname "$0")"
W=$(mktemp -d); N=nginx-uji-$$
trap 'docker rm -f $N >/dev/null 2>&1 || true; rm -rf "$W"' EXIT
mkdir -p "$W"/{multifunction-fr/assets,trading-app,my-app/public}
echo vue >"$W/multifunction-fr/index.html"; echo js >"$W/multifunction-fr/assets/a.js"; echo rahasia >"$W/multifunction-fr/.env"
echo trading >"$W/trading-app/index.html"; echo rahasia >"$W/my-app/.env"
chmod -R a+rX "$W"
docker run -d --name $N -p 127.0.0.1::80 -v "$PWD/nginx.conf:/etc/nginx/conf.d/default.conf:ro" -v "$W:/var/www:ro" "${IMAGE:-nginx:1.28-alpine}" >/dev/null
U=http://$(docker port $N 80 | head -1)
for _ in $(seq 50); do curl -so /dev/null "$U/" && break; sleep 0.1; done

gagal=0
cek() { # cek <alamat> <status> [isi]
    local got; got=$(curl -s --path-as-is -w '\n%{http_code}' "$U$1")
    if [ "${got##*$'\n'}" = "$2" ] && [[ "$got" == *"${3:-}"* ]]; then echo "ok    $1 $2"; else echo "GAGAL $1: ingin $2 ${3:-}, dapat $got"; gagal=1; fi
}
cek / 200 vue
cek /trading 200 vue
cek /assets/a.js 200 js
cek /assets/lama.js 404
cek /trading-app/ 200 trading
cek /graphql 502
cek /api/server-metrics 502
cek /index.php 403
cek /wp-admin/ 403
cek '/?id=1%20UNION%20SELECT%201' 403
cek '/?q=select%20warna%20union' 200 vue
cek /.well-known/security.txt 200 vue
cek /.env 403
cek /trading-app../my-app/.env 403
curl -sI "$U/" | grep -qi '^x-frame-options: SAMEORIGIN' || { echo "GAGAL header keamanan"; gagal=1; }
curl -sI "$U/assets/a.js" | grep -qi immutable || { echo "GAGAL cache assets"; gagal=1; }
exit $gagal
