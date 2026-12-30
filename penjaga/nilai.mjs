// Keputusan penjaga, terpisah dari Cloudflare agar mudah diuji.
export const BATAS = 3 // gagal berturut-turut sebelum dikabarkan, agar gangguan sesaat tidak dilaporkan
export const JEDA = 30_000
export const JEDA_CURIGA = 10_000

const jam = (t, zona) =>
  new Intl.DateTimeFormat('id-ID', { timeZone: zona, hour: '2-digit', minute: '2-digit', second: '2-digit', timeZoneName: 'short' }).format(t)

export function lama(ms) {
  const menit = Math.max(1, Math.round(ms / 60_000))
  return menit < 60 ? `${menit} menit` : `${Math.floor(menit / 60)} jam ${menit % 60} menit`
}

/**
 * lalu: { gagal, sejak, mati } atau undefined pada pemeriksaan pertama.
 * Mengembalikan keadaan baru, pesan (null bila tidak ada), dan jeda sampai pemeriksaan berikutnya.
 */
export function nilai(lalu, hidup, kini, zona) {
  const baru = { gagal: 0, sejak: null, mati: false }
  if (hidup) {
    let pesan = null
    if (!lalu) pesan = 'Penjaga server aktif\nServer diperiksa setiap 30 detik dari luar.'
    else if (lalu.mati) pesan = `Server terjangkau lagi\nPukul ${jam(kini, zona)}, setelah sekitar ${lama(kini - lalu.sejak)}.`
    return { keadaan: baru, pesan, jeda: JEDA }
  }
  const k = { ...baru, ...lalu, gagal: (lalu?.gagal ?? 0) + 1, sejak: lalu?.sejak ?? kini }
  if (k.mati) return { keadaan: k, pesan: null, jeda: JEDA }
  if (k.gagal < BATAS) return { keadaan: k, pesan: null, jeda: JEDA_CURIGA }
  return {
    keadaan: { ...k, mati: true },
    pesan: `DARURAT: server tidak terjangkau\nSejak pukul ${jam(k.sejak, zona)}. Server mati, atau listrik atau internetnya putus.\nStop loss mungkin tidak dijaga. Periksa server sekarang.`,
    jeda: JEDA_CURIGA,
  }
}
