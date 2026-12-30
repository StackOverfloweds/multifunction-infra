import assert from 'node:assert/strict'
import test from 'node:test'
import { BATAS, JEDA, JEDA_CURIGA, lama, nilai } from './nilai.mjs'

const Z = 'Asia/Makassar'
const T = Date.UTC(2026, 11, 30, 6, 0, 0)

test('pemeriksaan pertama mengabarkan penjaga aktif, lalu diam', () => {
  const a = nilai(undefined, true, T, Z)
  assert.match(a.pesan, /aktif/)
  const b = nilai(a.keadaan, true, T, Z)
  assert.equal(b.pesan, null)
  assert.equal(b.jeda, JEDA)
})

test('gangguan sesaat tidak dikabarkan', () => {
  let k = nilai(undefined, true, T, Z).keadaan
  for (let i = 1; i < BATAS; i++) {
    const h = nilai(k, false, T, Z)
    assert.equal(h.pesan, null)
    assert.equal(h.jeda, JEDA_CURIGA)
    k = h.keadaan
  }
  assert.equal(nilai(k, true, T, Z).pesan, null)
})

test('mati dikabarkan sekali dengan waktu pertama gagal, lalu pulih', () => {
  let k = nilai(undefined, true, T, Z).keadaan
  const pesan = []
  for (let i = 0; i < 10; i++) {
    const h = nilai(k, false, T + i * 10_000, Z)
    if (h.pesan) pesan.push(h.pesan)
    k = h.keadaan
  }
  assert.equal(pesan.length, 1)
  assert.match(pesan[0], /DARURAT/)
  assert.match(pesan[0], /14[.:]00[.:]00/)
  const h = nilai(k, true, T + 95 * 60_000, Z)
  assert.match(h.pesan, /terjangkau lagi/)
  assert.match(h.pesan, /1 jam 35 menit/)
  assert.equal(nilai(h.keadaan, true, T, Z).pesan, null)
})

test('server yang sudah mati saat penjaga dipasang tetap dikabarkan', () => {
  let k, h
  for (let i = 0; i < BATAS; i++) k = (h = nilai(k, false, T, Z)).keadaan
  assert.match(h.pesan, /DARURAT/)
  assert.equal(lama(1000), '1 menit')
})
