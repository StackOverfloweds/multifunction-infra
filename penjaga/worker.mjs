// Memeriksa server dari luar dan mengabari lewat Telegram. Lihat docs/penjaga.md.
import { DurableObject } from 'cloudflare:workers'
import { JEDA, nilai } from './nilai.mjs'

async function terjangkau(situs) {
  try {
    const r = await fetch(`${situs}/?penjaga=${Date.now()}`, {
      redirect: 'manual', signal: AbortSignal.timeout(8000), headers: { 'cache-control': 'no-cache', 'user-agent': 'penjaga-server' },
    })
    await r.body?.cancel()
    return r.status < 500 // Cloudflare menjawab 5xx bila servernya tidak ada
  } catch {
    return false
  }
}

async function kabari(env, text) {
  const r = await fetch(`${env.TELEGRAM_API ?? 'https://api.telegram.org'}/bot${env.TELEGRAM_BOT_TOKEN}/sendMessage`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, signal: AbortSignal.timeout(8000),
    body: JSON.stringify({ chat_id: env.TELEGRAM_CHAT_ID, text }),
  })
  if (!r.ok) throw new Error(`Telegram HTTP ${r.status}`)
}

export class Penjaga extends DurableObject {
  async mulai() {
    if ((await this.ctx.storage.getAlarm()) === null) await this.ctx.storage.setAlarm(Date.now())
  }

  async alarm() {
    let jeda = JEDA
    try {
      const { SITUS, TELEGRAM_BOT_TOKEN, TELEGRAM_CHAT_ID, ZONA } = this.env
      if (!SITUS || !TELEGRAM_BOT_TOKEN || !TELEGRAM_CHAT_ID) return // rahasianya belum diisi
      const lalu = await this.ctx.storage.get('keadaan')
      const hasil = nilai(lalu, await terjangkau(SITUS), Date.now(), ZONA)
      jeda = hasil.jeda
      // Keadaan disimpan setelah pesannya terkirim, sehingga pesan yang gagal dicoba lagi.
      if (hasil.pesan) await kabari(this.env, hasil.pesan)
      if (JSON.stringify(lalu) !== JSON.stringify(hasil.keadaan)) await this.ctx.storage.put('keadaan', hasil.keadaan)
    } catch (e) {
      console.error(e.name === 'Error' ? e.message : e.name) // pesan galat jaringan bisa memuat token
    } finally {
      await this.ctx.storage.setAlarm(Date.now() + jeda)
    }
  }
}

export default {
  // Hanya menyalakan pemeriksaan bila belum berjalan atau terhenti.
  async scheduled(_event, env) {
    await env.PENJAGA.get(env.PENJAGA.idFromName('utama')).mulai()
  },
}
