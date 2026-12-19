import test from 'node:test'
import assert from 'node:assert/strict'
import { makeServer, plan, validRequest, validStep } from './server.mjs'

const item = { id: 1, label: '강릉', editable: false }
const input = { platform: 'iphone', goal: '강릉을 찾아줘', history: [], elements: [item] }
const step = { action: 'find', id: 1, text: '', message: '강릉 위치를 표시합니다.' }
test('only bounded distinct labels cross the network boundary', () => {
  assert.ok(validRequest(input))
  assert.ok(validRequest({ ...input, platform: 'android' }))
  for (const extra of [{ history: Array(7).fill('foo') }, { elements: [item, item] },
    { elements: [{ ...item, value: 'private' }] }, { goal: ' ' }, { image: '' }])
    assert.equal(validRequest({ ...input, ...extra }), false)
})
test('never invent controls or type into non-editable labels', () => {
  assert.ok(validStep(step, input))
  for (const extra of [{ id: 3 }, { action: 'type', text: 'a' }, { action: 'eval' }, { action: 'back' }])
    assert.equal(validStep({ ...step, ...extra }, input), false)
  assert.ok(validStep({ ...step, action: 'ask', id: null }, input))
})
test('Responses format, refusals and incomplete outputs', async () => {
  const mock = body => async (url, init) => {
    const req = JSON.parse(init.body)
    assert.equal(req.store, false)
    assert.equal(req.text.format.strict, true)
    assert.deepEqual(JSON.parse(req.input), input)
    return Response.json(body)
  }
  const body = part => ({ status: 'completed', output: [{ type: 'message', content: [part] }] })
  const run = data => plan(input, 'fake', 'model', mock(data))
  assert.deepEqual(await run(body({ type: 'output_text', text: JSON.stringify(step) })), step)
  await assert.rejects(run(body({ type: 'refusal' })))
  await assert.rejects(run({ status: 'incomplete' }))
})
test('HTTP auth and fail-closed responses', async t => {
  const token = 'a'.repeat(40)
  const server = makeServer(token, payload => payload.goal === input.goal ? step : { ...step, id: -1 })
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve))
  t.after(() => server.close())
  const send = (body, auth = token) => fetch('http://127.0.0.1:' + server.address().port + '/v1/plan', {
    method: 'POST', headers: { Authorization: 'Bearer ' + auth, 'Content-Type': 'application/json' },
    body: JSON.stringify(body)
  })
  assert.equal((await send(input, 'wrong')).status, 401)
  assert.equal((await send({})).status, 400)
  assert.equal((await send({ ...input, goal: 'x' })).status, 502)
  assert.equal((await send('x'.repeat(50000))).status, 413)
  assert.deepEqual(await (await send(input)).json(), step)
})

test('do not pass along invented text or ambiguous labels', () => {
  const field = { id: 1, label: '검색창', editable: true }
  const edit = { ...input, elements: [field], goal: '부산 입력' }
  assert.ok(validStep({ ...step, action: 'type', text: '부산' }, edit))
  assert.equal(validStep({ ...step, action: 'type', text: '서울' }, edit), false)
  assert.equal(validStep(step, { ...input, elements: [item, { ...item, id: 2 }] }), false)
})
