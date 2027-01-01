import tempfile
import unittest
from pathlib import Path

import jaga

SIANG = 1798776000 - 1798776000 % 86400 + 4 * 3600  # 12.00 WITA
MALAM = SIANG + 12 * 3600


class Uji(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.dir, self.pesan, self.hasil = Path(t.name), [], True
        self.blokir = jaga.Blokir(self.dir)
        self.p = jaga.Penjaga(self.blokir, lambda s: self.pesan.append(s) or self.hasil)

    def kirim(self, n, baris, now=SIANG):
        for _ in range(n):
            self.p.baca(baris, now)

    def test_banjir_diblokir_dan_dibuka_sendiri(self):
        self.kirim(jaga.BANJIR - 1, "1.0 203.0.113.9 429 ")
        self.assertEqual(self.blokir.daftar(), {})
        self.kirim(1, "1.0 203.0.113.9 429 ")
        self.assertEqual(self.blokir.daftar(), {"203.0.113.9": SIANG + 3600})
        self.blokir.bersihkan(SIANG + 3599)
        self.assertTrue(self.blokir.daftar())
        self.blokir.bersihkan(SIANG + 3600)
        self.assertFalse(self.blokir.daftar())

    def test_sesekali_terlalu_cepat_tidak_diblokir(self):
        for menit in range(20):
            self.kirim(jaga.BANJIR - 1, "1.0 203.0.113.9 429 ", SIANG + 60 * menit)
        self.assertEqual(self.blokir.daftar(), {})

    def test_pencari_celah(self):
        self.kirim(jaga.CELAH, "1.0 2001:db8:a:b:: 403 sql")
        self.assertIn("2001:db8:a:b::", self.blokir.daftar())
        self.assertEqual(jaga.kunci("2001:DB8:a:b:1:2:3:4"), "2001:db8:a:b::")

    def test_pengulang_makin_lama_juga_sesudah_dimulai_ulang(self):
        lama = [jaga.Blokir(self.dir).pasang("203.0.113.9", SIANG) // 3600 for _ in range(10)]
        self.assertEqual(lama, [1, 2, 4, 8, 16, 32, 64, 128, 168, 168])

    def test_baris_aneh_diabaikan(self):
        for b in ("", "x", "1.0 ../../etc 403 sql", "1.0 127.0.0.1 403 sql", "1.0  403 sql"):
            self.kirim(20, b)
        self.assertEqual(self.blokir.daftar(), {})

    def test_laporan_digabung_dan_malam_menunggu_pagi(self):
        for ip in ("203.0.113.9", "203.0.113.8"):
            self.kirim(jaga.CELAH, f"1.0 {ip} 403 sql", MALAM)
        self.p.lapor(MALAM)
        self.assertEqual(self.pesan, [])
        self.hasil = False
        self.p.lapor(SIANG + 86400)
        self.hasil = True
        self.p.lapor(SIANG + 86400 + 299)
        self.p.lapor(SIANG + 86400 + 300)
        self.p.lapor(SIANG + 86400 + 9000)
        self.assertEqual(len(self.pesan), 2)
        self.assertIn("2 alamat", self.pesan[1])

    def test_situs_dibanjiri_banyak_alamat(self):
        for detik in range(60):
            self.p.ramai(20, MALAM + detik)
        self.assertEqual(self.pesan, [])
        for detik in range(60, 180):
            self.p.ramai(100, MALAM + detik)
        self.assertEqual(len(self.pesan), 1)

    def test_catatan_diikuti_saat_berganti(self):
        f = self.dir / "x.log"
        f.write_text("lama\n")
        e = jaga.Ekor(f)
        self.addCleanup(lambda: e.f.close())
        with f.open("a") as a:
            a.write("satu\ndu")
        self.assertEqual(list(e.baris()), [b"satu"])
        with f.open("a") as a:
            a.write("a\n")
        f.rename(self.dir / "x.log.1")
        f.write_text("tiga\n")
        self.assertEqual(list(e.baris()), [b"dua", b"tiga"])


if __name__ == "__main__":
    unittest.main()
