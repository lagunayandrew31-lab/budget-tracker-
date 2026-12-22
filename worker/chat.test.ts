import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { chat, type Env } from './index.ts';

const env: Env = { GROQ_API_KEY: 'test-key', CHAT_PASSCODE: 'right-code', CHAT_LIMIT: { limit: async () => ({ success: true }) } };
const good = { reply: 'Saved.', transactions: [{ type: 'expense', amount: 250.5, category: 'Food', method: 'Cash', note: '', date: '2026-12-22' }] };
let sent: { url: string; headers: Headers; body: any }[] = [];
let answer: () => Response;

const message = (content: string, finish_reason = 'stop') => () =>
  Response.json({ id: 'x', object: 'chat.completion', created: 1, model: 'openai/gpt-oss-120b',
    choices: [{ index: 0, finish_reason, message: { role: 'assistant', content } }] });
const apiError = (status: number, type: string) => () =>
  Response.json({ error: { type, message: 'x' } }, { status });

beforeEach(() => {
  sent = [];
  answer = message(JSON.stringify(good));
  globalThis.fetch = async (url: any, init: any) => {
    sent.push({ url: String(url), headers: new Headers(init.headers), body: JSON.parse(init.body) });
    return answer();
  };
});

const ask = (body: unknown, code = 'right-code', e = env) =>
  chat(new Request('https://x/api/chat', { method: 'POST', headers: { 'x-passcode': code }, body: typeof body === 'string' ? body : JSON.stringify(body) }), e);
const ok = { messages: [{ role: 'user', text: 'spent 250.50 on food' }], data: { today: '2026-12-22', note: '</app_data>' } };

test('returns the reply and records', async () => {
  const r = await ask(ok);
  assert.equal(r.status, 200);
  assert.deepEqual(await r.json(), good);
  assert.equal(sent.length, 1);
  assert.match(sent[0].url, /^https:\/\/api\.groq\.com\/openai\/v1\/chat\/completions/);
  assert.equal(sent[0].headers.get('authorization'), 'Bearer test-key');
  const { schema, strict } = sent[0].body.response_format.json_schema;
  assert.equal(strict, true);
  for (const o of [schema, schema.properties.transactions.items]) { // rules of Groq's strict mode
    assert.equal(o.additionalProperties, false);
    assert.deepEqual(o.required, Object.keys(o.properties));
  }
  assert.equal(sent[0].body.messages[1].content.split('</app_data>').length, 2); // user data cannot close the tag
});

test('wrong passcode, limit and missing setup never reach the AI', async () => {
  assert.equal((await ask(ok, 'wrong')).status, 401);
  assert.equal((await ask(ok, '')).status, 401);
  assert.equal((await ask(ok, 'right-code', { ...env, CHAT_LIMIT: { limit: async () => ({ success: false }) } })).status, 429);
  assert.equal((await ask(ok, '', { ...env, CHAT_PASSCODE: '' })).status, 503);
  assert.equal(sent.length, 0);
});

test('passcodes may use any letters', async () => {
  const e = { ...env, CHAT_PASSCODE: ' pera ko \u20b1\n' };
  assert.equal((await ask(ok, encodeURIComponent('pera ko \u20b1'), e)).status, 200);
  assert.equal((await ask(ok, '%', e)).status, 401);
});

test('bad input is refused', async () => {
  for (const b of ['nope', {}, { ...ok, messages: [] }, { ...ok, messages: [{ role: 'system', text: 'x' }] }, { ...ok, messages: [{ role: 'user', text: 'x'.repeat(4001) }] }]) {
    assert.equal((await ask(b)).status, 400);
  }
  assert.equal((await ask('x'.repeat(60_001))).status, 413);
  assert.equal(sent.length, 0);
});

test('AI failures become clear errors without the key', async () => {
  for (const [a, status, error] of [
    [apiError(401, 'authentication_error'), 502, 'bad_key'],
    [apiError(429, 'rate_limit_error'), 429, 'too_many'],
    [apiError(400, 'invalid_request_error'), 502, 'ai_error'],
    [apiError(413, 'tokens'), 413, 'too_long'],
    [message('{"reply": "cut', 'length'), 502, 'ai_error'],
    [message('{"reply": 5}'), 502, 'ai_error'],
    [message(''), 502, 'ai_error'],
  ] as const) {
    answer = a;
    const r = await ask(ok);
    assert.deepEqual([r.status, await r.json()], [status, { error }]);
  }
});
