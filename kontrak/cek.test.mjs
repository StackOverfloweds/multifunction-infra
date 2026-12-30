import assert from 'node:assert/strict'
import test from 'node:test'
import { checkBot, checkDashboard, checkGraphQL, checkRest, dashboardPaths, forwarded } from './cek.mjs'

const php = `private const READ = ['status',\n 'agent'];\n private const CONTROL = ['entries/pause', 'entries/resume'];`
const routes = forwarded(php)
const ok = (schema) => ({ responses: { 200: { content: { 'application/json': { schema } } } } })
const doc = () => ({
  paths: {
    '/api/v1/status': { get: ok({ $ref: '#/components/schemas/Status' }) },
    '/api/v1/agent': { get: ok({ required: ['mode', 'error'], properties: { mode: {}, error: {} } }) },
    '/api/v1/entries/pause': { post: {} },
    '/api/v1/entries/resume': { post: {} },
  },
  components: { schemas: {
    Status: { required: ['mode', 'cycle'], properties: { mode: {}, cycle: { $ref: '#/components/schemas/Cycle' } } },
    Cycle: { required: ['count', 'finished_at'], properties: { count: {}, finished_at: {} } },
  } },
})

test('bot', () => {
  assert.deepEqual(checkBot(doc(), routes), [])
  const d = doc()
  delete d.paths['/api/v1/entries/pause']
  d.components.schemas.Cycle.required = ['count']
  assert.equal(checkBot(d, routes).length, 2)
})

test('dashboard', () => {
  const ts = "call('/status'); call<Trace>(`/agent?after=${n}`); call(`/entries/${v ? 'pause' : 'resume'}`, 'POST')"
  assert.deepEqual(dashboardPaths(ts), ['status', 'agent', 'entries/pause', 'entries/resume'])
  assert.deepEqual(checkDashboard(dashboardPaths(ts), routes), [])
  assert.equal(checkDashboard(['rahasia'], routes).length, 1)
  assert.equal(checkDashboard([], routes).length, 1)
})

test('graphql', () => {
  const sdl = 'type User { id: ID! @asing(a: "b") } type Query { me: User @guard(with: ["api"]) }'
  const src = (f) => ['export const F = gql`fragment F on User { ' + f + ' }`\nconst Q = gql`${F} query { me { ...F } }`']
  assert.deepEqual(checkGraphQL(sdl, src('id')), [])
  assert.notEqual(checkGraphQL(sdl, src('canTrade')).length, 0)
  assert.equal(checkGraphQL(sdl, []).length, 1)
})

test('rest', () => {
  const r = "Route::get('/storage/{id}/download', X); Route::match(['get', 'post'], '/t/{path}', Y);"
  assert.deepEqual(checkRest(r, ['apiFetch(`/storage/${id}/download`)', "apiFetch('/t/a')"]), [])
  assert.equal(checkRest(r, ["apiFetch('/services')"]).length, 1)
})
