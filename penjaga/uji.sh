#!/bin/bash
# Menguji pasang.sh dengan npx tiruan; tidak menyentuh Cloudflare.
set -euo pipefail
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/bin"
cat >"$T/bin/npx" <<X
#!/bin/bash
echo "\$*" >>$T/log
case "\$*" in
*whoami*) [ -e $T/masuk ] && echo "Account ID" || true ;;
*login*) [ ! -e $T/tolak ] && touch $T/masuk ;;
*deploy*) f="\${@: -1}"; cp "\$f" $T/rahasia; stat -c %a "\$f" >$T/izin; echo "\$f" >$T/lokasi ;;
esac
X
chmod +x "$T/bin/npx"
export PATH="$T/bin:$PATH"
gagal() { echo "GAGAL: $1"; exit 1; }
printf 'TELEGRAM_BOT_TOKEN=\nTELEGRAM_CHAT_ID=5\n' >"$T/.env"
bash penjaga/pasang.sh "$T/.env" https://contoh.test >/dev/null && gagal "token kosong diterima"
[ -e "$T/log" ] && gagal "Cloudflare dihubungi tanpa token"
printf 'TELEGRAM_BOT_TOKEN=12:ab-C_d\nTELEGRAM_CHAT_ID="5"\nAPI_SECRET=jangan\n' >"$T/.env"
bash penjaga/pasang.sh "$T/.env" http://contoh.test >/dev/null && gagal "alamat tanpa https diterima"
touch "$T/tolak"
bash penjaga/pasang.sh "$T/.env" https://contoh.test >/dev/null && gagal "login gagal dianggap berhasil"
grep -q deploy "$T/log" && gagal "memasang tanpa login"
rm "$T/tolak" "$T/log"
keluar=$(cd "$T" && bash "$OLDPWD/penjaga/pasang.sh" .env https://contoh.test/)
grep -q "12:ab" <<<"$keluar" && gagal "token tampil di layar"
[ "$(cat "$T/rahasia")" = '{"TELEGRAM_BOT_TOKEN":"12:ab-C_d","TELEGRAM_CHAT_ID":"5","SITUS":"https://contoh.test"}' ] || gagal "isi rahasia salah"
[ "$(cat "$T/izin")" = 600 ] || gagal "file rahasia bisa dibaca orang lain"
[ -e "$(cat "$T/lokasi")" ] && gagal "file rahasia tertinggal"
grep -q "12:ab" "$T/log" && gagal "token masuk ke argumen perintah"
[ "$(grep -c login "$T/log")" = 1 ] || gagal "login tidak diminta tepat sekali"
echo "pemasang penjaga: lolos"
