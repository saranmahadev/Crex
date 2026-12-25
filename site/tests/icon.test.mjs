import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { test } from 'node:test';

const read = (path) => readFileSync(new URL(`../public/${path}`, import.meta.url), 'utf8');

test('ICON-3 every page links the icon and allows it', () => {
  for (const page of ['index.html', 'reset/index.html']) {
    const html = read(page);
    assert.match(html, /rel="icon"/, page);
    assert.match(html, /rel="apple-touch-icon"/, page);
    const policy = /Content-Security-Policy" content="([^"]*)"/.exec(html);
    if (policy) assert.match(policy[1], /img-src 'self'/, page);
  }
  const header = /Content-Security-Policy: (.*)/.exec(read('_headers'));
  if (header?.[1].includes('default-src')) assert.match(header[1], /img-src 'self'/);
  for (const file of ['icon.svg', 'apple-touch-icon.png']) {
    assert.ok(existsSync(new URL(`../public/${file}`, import.meta.url)), file);
  }
});
