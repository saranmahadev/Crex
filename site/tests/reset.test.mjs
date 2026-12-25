import assert from 'node:assert/strict';
import { test } from 'node:test';

import { createReset } from '../public/reset/logic.js';

const config = { url: 'https://p.supabase.co', key: 'sb_publishable_x' };
const link = '#access_token=abc&refresh_token=r&type=recovery';

function setup({ hash = link, respond } = {}) {
  const calls = [];
  let cleared = 0;
  const reset = createReset({
    hash,
    config,
    clearAddress: () => cleared++,
    fetch: async (url, options) => {
      calls.push({ url, ...options });
      return (respond ?? (() => ({ ok: true, status: 200 })))(url);
    },
  });
  return { reset, calls, cleared: () => cleared };
}
const refuse = (status, code) => () => ({
  ok: false,
  status,
  json: async () => ({ error_code: code }),
});

test('WEB-1 only a recovery link opens the form', () => {
  assert.equal(setup().reset.state, 'form');
  for (const hash of [
    '',
    '#access_token=abc&type=signup',
    '#error=access_denied&error_code=otp_expired',
  ]) {
    assert.equal(setup({ hash }).reset.state, 'expired', hash);
  }
});

test('WEB-2 the token leaves the address bar at once', () => {
  assert.equal(setup().cleared(), 1);
});

test('WEB-3 bad passwords never reach the server', async () => {
  const { reset, calls } = setup();
  for (const [a, b] of [
    ['short1', 'short1'],
    ['lettersonly', 'lettersonly'],
    ['newcricket1', 'newcricket2'],
  ]) {
    const result = await reset.submit(a, b);
    assert.ok(result.error, a);
  }
  assert.equal(calls.length, 0);
});

test('WEB-4 saves the password and signs out everywhere', async () => {
  const { reset, calls } = setup();
  const result = await reset.submit('newcricket1', 'newcricket1');
  assert.equal(result.error, undefined);
  assert.equal(reset.state, 'done');
  assert.equal(calls[0].url, 'https://p.supabase.co/auth/v1/user');
  assert.equal(calls[0].method, 'PUT');
  assert.equal(calls[0].headers.Authorization, 'Bearer abc');
  assert.equal(calls[0].headers.apikey, config.key);
  assert.deepEqual(JSON.parse(calls[0].body), { password: 'newcricket1' });
  assert.equal(
    calls[1].url,
    'https://p.supabase.co/auth/v1/logout?scope=global',
  );
});

test('WEB-5 failures are explained and can be retried', async () => {
  const cases = [
    [refuse(422, 'same_password'), /different/],
    [refuse(422, 'weak_password'), /stronger/],
    [refuse(429), /Too many/],
    [refuse(500), /went wrong/],
    [() => { throw new TypeError('offline'); }, /connection/],
  ];
  for (const [respond, message] of cases) {
    const { reset } = setup({ respond });
    const result = await reset.submit('newcricket1', 'newcricket1');
    assert.match(result.error, message);
    assert.equal(reset.state, 'form');
  }
  const { reset } = setup({ respond: refuse(401) });
  await reset.submit('newcricket1', 'newcricket1');
  assert.equal(reset.state, 'expired');
});

test('WEB-6 a second submit while saving is ignored', async () => {
  let release;
  const gate = new Promise((resolve) => (release = resolve));
  const { reset, calls } = setup({
    respond: () => gate.then(() => ({ ok: true, status: 200 })),
  });
  const first = reset.submit('newcricket1', 'newcricket1');
  const second = await reset.submit('newcricket1', 'newcricket1');
  assert.equal(second.ignored, true);
  assert.equal(calls.length, 1);
  release();
  await first;
});
