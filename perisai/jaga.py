#!/usr/bin/env python3
"""Memblokir sementara alamat yang membanjiri server atau mencari celah.

Membaca catatan nginx, lalu menaruh satu berkas per alamat di folder blokir. nginx menolak alamat yang punya berkas.
  jaga.py               berjalan terus (dipakai layanan systemd)
  jaga.py daftar        menampilkan yang sedang diblokir
  jaga.py lepas <ip>    membuka blokir
"""
import ipaddress
import json
import os
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

BANJIR = 100          # permintaan yang ditolak karena terlalu cepat, per menit
CELAH = 5             # percobaan mencari celah, per 10 menit
RAMAI = 3000          # permintaan seluruh situs per menit; hari biasa paling tinggi sekitar 650
JAM, HARI = 3600, 86400
SIMPAN = Path(os.environ.get("PERISAI_DATA", "/var/lib/multifunction-perisai"))
LOG = Path(os.environ.get("PERISAI_LOG", "/var/log/nginx"))


def kunci(ip):
    """Nama yang sama dengan $klien di nginx: IPv4 utuh, IPv6 per blok /64."""
    a = ipaddress.ip_address(ip)
    bagian = str(a).split(":")
    return ":".join(bagian[:4]) + "::" if a.version == 6 and len(bagian) > 4 and all(bagian[:4]) else str(a)


class Blokir:
    def __init__(self, folder=SIMPAN):
        self.folder, self.riwayat = folder / "blokir", folder / "riwayat.json"
        self.folder.mkdir(parents=True, exist_ok=True)
        try:
            self.lama = json.loads(self.riwayat.read_text())
        except (OSError, ValueError):
            self.lama = {}

    def pasang(self, ip, now):
        """Satu jam, lalu dua kali lipat setiap mengulang, paling lama tujuh hari."""
        kali = min(self.lama.get(ip, [0])[0] + 1, 20)
        lama = min(JAM * 2 ** (kali - 1), 7 * HARI)
        self._tulis(self.folder / ip, str(int(now + lama)))
        self.lama[ip] = [kali, int(now)]
        self.lama = {k: v for k, v in self.lama.items() if now - v[1] < 30 * HARI}
        self._tulis(self.riwayat, json.dumps(self.lama))
        return lama

    def _tulis(self, berkas, isi):
        sementara = self.riwayat.with_suffix(".baru")
        sementara.write_text(isi)
        sementara.replace(berkas)

    def daftar(self):
        hasil = {}
        for f in self.folder.iterdir():
            try:
                hasil[f.name] = int(f.read_text())
            except FileNotFoundError:
                pass
            except ValueError:
                hasil[f.name] = 0
        return hasil

    def bersihkan(self, now):
        for ip, sampai in self.daftar().items():
            if sampai <= now:
                self.lepas(ip)

    def lepas(self, ip):
        (self.folder / ip).unlink(missing_ok=True)


class Penghitung:
    """Menghitung per jendela waktu yang dikosongkan berkala, jadi memori tidak tumbuh saat diserang banyak alamat."""

    def __init__(self, batas, detik):
        self.batas, self.detik, self.mulai, self.isi = batas, detik, 0, {}

    def tambah(self, ip, now):
        if now - self.mulai >= self.detik:
            self.mulai, self.isi = now, {}
        self.isi[ip] = self.isi.get(ip, 0) + 1
        return self.isi[ip] == self.batas


class Penjaga:
    def __init__(self, blokir, kirim):
        self.blokir, self.kirim = blokir, kirim
        self.banjir, self.celah = Penghitung(BANJIR, 60), Penghitung(CELAH, 600)
        self.baru, self.coba_lagi, self.darurat, self.menit = [], 0, 0, (0, 0)

    def baca(self, baris, now):
        try:
            _, ip, status, *serangan = baris.split()
            a = ipaddress.ip_address(ip)
        except ValueError:
            return
        if a.is_loopback:
            return
        sebab = None
        if serangan:
            sebab = "mencari celah" if self.celah.tambah(ip, now) else None
        elif status == "429":
            sebab = "membanjiri permintaan" if self.banjir.tambah(ip, now) else None
        if sebab:
            lama = self.blokir.pasang(ip, now)
            self.baru.append((ip, sebab))
            print(f"diblokir {lama // JAM} jam: {ip} ({sebab})", flush=True)

    def ramai(self, jumlah, now):
        """jumlah = permintaan seluruh situs sejak pemanggilan terakhir."""
        menit, total = self.menit
        if int(now // 60) != menit:
            menit, total = int(now // 60), 0
        self.menit = menit, total + jumlah
        if total + jumlah >= RAMAI and now - self.darurat >= JAM and self.kirim(
            "🚨 Situs sedang dibanjiri\n\n"
            f"Lebih dari {RAMAI} permintaan dalam satu menit, jauh di atas biasanya. Alamat yang berlebihan diblokir "
            "otomatis.\n\nBila situs terasa lambat, nyalakan Under Attack Mode di Cloudflare. Bot trading tidak "
            "melewati jalur ini."
        ):
            self.darurat = now

    def lapor(self, now):
        """Paling sering setengah jam sekali, dan hanya pukul 07.00-22.00 WITA. Yang malam dikirim paginya."""
        if not self.baru or now < self.coba_lagi or not 7 <= (now // JAM + 8) % 24 < 22:
            return
        hitung = {}
        for _, sebab in self.baru:
            hitung[sebab] = hitung.get(sebab, 0) + 1
        alamat = list(dict.fromkeys(ip for ip, _ in self.baru))
        teks = (
            f"🛡️ {len(alamat)} alamat diblokir otomatis\n\n"
            + "\n".join(f"• {n} karena {s}" for s, n in hitung.items())
            + "\n\n" + "\n".join(alamat[:5]) + (f"\ndan {len(alamat) - 5} lainnya" if len(alamat) > 5 else "")
            + "\n\nTidak ada yang perlu dilakukan. Blokir dibuka sendiri."
        )
        if self.kirim(teks):
            self.baru, self.coba_lagi = [], now + 1800
        else:
            self.coba_lagi = now + 300


class Ekor:
    """Baris baru dari berkas catatan, tetap mengikuti saat berkasnya diganti logrotate."""

    def __init__(self, berkas):
        self.berkas, self.f, self.sisa = berkas, None, b""
        self._buka(akhir=True)

    def _buka(self, akhir=False):
        try:
            self.f = open(self.berkas, "rb")
            if akhir:
                self.f.seek(0, 2)
        except OSError:
            self.f = None

    def baris(self):
        if not self.f:
            self._buka()
            if not self.f:
                return
        yield from self._sisa()
        try:
            kini = self.berkas.stat()
        except OSError:
            return
        if kini.st_ino != os.fstat(self.f.fileno()).st_ino or kini.st_size < self.f.tell():
            self.f.close()
            self.sisa = b""
            self._buka()
            if self.f:
                yield from self._sisa()

    def _sisa(self):
        while potong := self.f.read(1 << 20):
            *utuh, self.sisa = (self.sisa + potong).split(b"\n")
            yield from utuh


def telegram(teks):
    token, chat = os.environ.get("TELEGRAM_BOT_TOKEN"), os.environ.get("TELEGRAM_CHAT_ID")
    if not token or not chat:
        return True
    data = urllib.parse.urlencode({"chat_id": chat, "text": teks}).encode()
    try:
        with urllib.request.urlopen(f"https://api.telegram.org/bot{token}/sendMessage", data, timeout=5) as r:
            return r.status == 200
    except OSError as e:
        print("Telegram gagal:", type(e).__name__, flush=True)  # isi galat bisa memuat token
        return False


def jalan():
    blokir = Blokir()
    penjaga = Penjaga(blokir, telegram)
    perisai, umum = Ekor(LOG / "perisai.log"), Ekor(LOG / "access.log")
    print("perisai berjaga", flush=True)
    while True:
        now = time.time()
        for b in perisai.baris():
            penjaga.baca(b.decode(errors="replace"), now)
        penjaga.ramai(sum(1 for _ in umum.baris()), now)
        blokir.bersihkan(now)
        penjaga.lapor(now)
        time.sleep(1)


def main(arg):
    if not arg:
        return jalan()
    blokir = Blokir()
    if arg == ["daftar"]:
        for ip, sampai in sorted(blokir.daftar().items()):
            print(ip, "sampai", time.strftime("%d-%m-%Y %H.%M", time.gmtime(sampai + 8 * JAM)), "WITA")
    elif arg[0] == "lepas" and len(arg) == 2:
        try:
            ip = arg[1] if arg[1] in blokir.daftar() else kunci(arg[1])
        except ValueError:
            sys.exit("Bukan alamat IP.")
        if ip not in blokir.daftar():
            sys.exit("Alamat itu tidak sedang diblokir.")
        blokir.lepas(ip)
        print("Dibuka.")
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
