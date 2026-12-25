import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

const script = fileURLToPath(new URL('../build.sh', import.meta.url));
const build = (url, key) =>
  spawnSync('bash', [script], {
    encoding: 'utf8',
    env: { ...process.env, SUPABASE_URL: url, SUPABASE_PUBLISHABLE_KEY: key },
  });

test('WEB-7 untidy settings are cleaned up', () => {
  for (const url of [
    'https://abc.supabase.co',
    ' https://abc.supabase.co/ \n',
    'https://abc.supabase.co/rest/v1/\r\n',
  ]) {
    const result = build(url, ' sb_publishable_x-1\n');
    assert.equal(result.status, 0, result.stdout + result.stderr);
    const config = readFileSync(new URL('../dist/config.js', import.meta.url), 'utf8');
    assert.equal(
      config,
      'window.CREX_CONFIG = { url: "https://abc.supabase.co", key: "sb_publishable_x-1" };\n',
    );
  }
});

test('WEB-7 a wrong setting is named', () => {
  const badUrl = build('abc.example.com', 'sb_publishable_x');
  assert.notEqual(badUrl.status, 0);
  assert.match(badUrl.stdout, /SUPABASE_URL/);
  const secret = build('https://abc.supabase.co', 'sb_secret_x');
  assert.notEqual(secret.status, 0);
  assert.match(secret.stdout, /publishable/);
});
