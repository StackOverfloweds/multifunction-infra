// Memeriksa apakah repo yang saling memanggil masih cocok.
// Pemakaian: node kontrak/cek.mjs <bot> <backend> <frontend> <dashboard>   (folder tiap repo)
//
// Yang diperiksa hanya "yang dipakai harus disediakan", jadi menambah jalur atau field baru tidak pernah menggagalkan.
import { readFileSync, readdirSync } from 'node:fs'
import { join } from 'node:path'
import { pathToFileURL } from 'node:url'
import { buildSchema, parse, validate, specifiedRules, NoUnusedFragmentsRule } from 'graphql'
import { parse as yaml } from 'yaml'

const API = '/api/v1/'

// Field API bot yang dibaca Laravel di ServiceStatusController.
const BACKEND_FIELDS = { status: ['mode', 'cycle.count', 'cycle.finished_at'], agent: ['mode', 'error'] }

/** Jalur yang diteruskan TradingController: { get: [...], post: [...] } */
export function forwarded(php) {
  const list = (name) => {
    const m = php.match(new RegExp(`const ${name} = \\[([^\\]]*)\\]`))
    if (!m) throw new Error(`daftar ${name} tidak ditemukan di TradingController.php`)
    return [...m[1].matchAll(/'([^']+)'/g)].map((x) => x[1])
  }
  return { get: list('READ'), post: list('CONTROL') }
}

/** Jalur yang dipanggil dashboard, dari call('/...') dan call(`/...`). */
export function dashboardPaths(ts) {
  const out = new Set()
  for (const [, path] of ts.matchAll(/call(?:<[^>]*>)?\(\s*[`'"]\/([^`'"?]*(?:\$\{[^}]*\})?)/g)) {
    if (path.startsWith('entries/')) out.add('entries/pause').add('entries/resume')
    else out.add(path.replace(/\$\{.*$/, ''))
  }
  return [...out]
}

function resolve(doc, node) {
  while (node?.$ref) node = node.$ref.slice(2).split('/').reduce((n, k) => n?.[k], doc)
  return node
}

export function checkBot(doc, routes) {
  const errors = []
  for (const [method, paths] of Object.entries(routes)) {
    for (const p of paths) if (!doc.paths?.[API + p]?.[method]) errors.push(`backend meneruskan ${method.toUpperCase()} ${p}, tetapi bot tidak menyediakannya`)
  }
  for (const [p, fields] of Object.entries(BACKEND_FIELDS)) {
    const top = resolve(doc, doc.paths?.[API + p]?.get?.responses?.['200'])?.content?.['application/json']?.schema
    for (const f of fields) {
      const found = f.split('.').reduce((n, k) => {
        const s = resolve(doc, n)
        return s?.required?.includes(k) ? s.properties?.[k] : undefined
      }, top)
      if (!found) errors.push(`backend membaca ${p}.${f}, tetapi kontrak bot tidak menjaminnya`)
    }
  }
  return errors
}

export function checkDashboard(paths, routes) {
  if (!paths.length) return ['tidak ada jalur API yang ditemukan di dashboard']
  const open = new Set([...routes.get, ...routes.post])
  return paths.filter((p) => !open.has(p)).map((p) => `dashboard memanggil ${p}, tetapi backend tidak meneruskannya`)
}

/** Memeriksa semua operasi GraphQL frontend terhadap skema backend. */
export function checkGraphQL(sdl, sources) {
  const schema = buildSchema(sdl, { assumeValidSDL: true }) // directive Lighthouse tidak dikenal graphql-js
  const fragments = new Map()
  const blocks = sources.flatMap((s) => [...s.matchAll(/(\w+)\s*=\s*gql`([\s\S]*?)`/g)].map((m) => ({ name: m[1], body: m[2] })))
  for (const b of blocks) fragments.set(b.name, b.body)
  const expand = (body) => body.replace(/\$\{(\w+)\}/g, (_, n) => {
    if (!fragments.has(n)) throw new Error(`fragment ${n} tidak ditemukan`)
    return expand(fragments.get(n))
  })
  if (!blocks.length) return ['tidak ada operasi GraphQL yang ditemukan di frontend']
  const rules = specifiedRules.filter((r) => r !== NoUnusedFragmentsRule)
  return blocks.flatMap((b) => validate(schema, parse(expand(b.body)), rules).map((e) => `frontend ${b.name}: ${e.message}`))
}

/** Memeriksa apiFetch('/...') frontend terhadap routes/api.php. */
export function checkRest(php, sources) {
  const routes = [...php.matchAll(/Route::\w+\((?:\[[^\]]*\],\s*)?'([^']+)'/g)].map((m) => m[1])
  const known = routes.map((r) => new RegExp(`^${r.replace(/\{\w+\}/g, '[^/]+')}$`))
  const used = sources.flatMap((s) => [...s.matchAll(/apiFetch\(\s*[`'"](\/[^`'"?]*)/g)].map((m) => m[1].replace(/\$\{[^}]*\}/g, 'x')))
  if (!used.length) return ['tidak ada pemanggilan REST yang ditemukan di frontend']
  return [...new Set(used)].filter((p) => !known.some((k) => k.test(p))).map((p) => `frontend memanggil /api${p}, tetapi backend tidak menyediakannya`)
}

const tree = (dir) => readdirSync(dir, { recursive: true }).filter((f) => /\.(js|vue)$/.test(f)).map((f) => readFileSync(join(dir, f), 'utf8'))

export function checkAll([bot, backend, frontend, dashboard]) {
  const read = (...p) => readFileSync(join(...p), 'utf8')
  const routes = forwarded(read(backend, 'app/Http/Controllers/TradingController.php'))
  const src = tree(join(frontend, 'src'))
  return [
    ...checkBot(yaml(read(bot, 'docs/openapi.yaml')), routes),
    ...checkDashboard(dashboardPaths(read(dashboard, 'src/lib/source.ts')), routes),
    ...checkGraphQL(read(backend, 'graphql/schema.graphql'), src),
    ...checkRest(read(backend, 'routes/api.php'), src),
  ]
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  if (process.argv.length !== 6) {
    console.error('Pemakaian: node kontrak/cek.mjs <bot> <backend> <frontend> <dashboard>')
    process.exit(2)
  }
  const errors = checkAll(process.argv.slice(2))
  for (const e of errors) console.log(process.env.GITHUB_ACTIONS ? `::error::${e}` : `GAGAL ${e}`)
  console.log(errors.length ? `${errors.length} ketidakcocokan.` : 'Semua layanan cocok.')
  process.exit(errors.length ? 1 : 0)
}
