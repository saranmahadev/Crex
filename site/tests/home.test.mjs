import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

const at = (path) => new URL(path, import.meta.url);
const read = (path) => readFileSync(at(path), 'utf8');
const page = read('../public/index.html');

test('HOME-1 download buttons match the release files', () => {
  const linked = new Set(
    [...page.matchAll(/releases\/latest\/download\/([^"]+)/g)].map((m) => m[1]),
  );
  const attached = new Set(
    [...read('../../.github/workflows/release.yml').matchAll(/ dist\/(crex-[a-z-]+\.[a-z]+)$/gm)]
      .map((m) => m[1]),
  );
  assert.equal(linked.size, 4);
  assert.deepEqual([...linked].sort(), [...attached].sort());
});

// The build test writes dist at the same time, so this one checks the sources.
test('HOME-2 everything the page uses is part of the site', () => {
  const used = [...page.matchAll(/(?:src|href)="(?!https:|#)([^"]+)"/g)].map((m) => m[1]);
  used.push(...[...read('../public/home.css').matchAll(/url\(([^)]+)\)/g)].map((m) => m[1]));
  assert.ok(used.length > 40);
  for (const path of used) {
    const source = path.startsWith('fonts/')
      ? `../../assets/${path}`
      : path.startsWith('img/r/')
        ? `../../assets/emoji/${path.slice(6)}`
        : `../public/${path}`;
    assert.ok(existsSync(at(source)), path);
  }
  const build = read('../build.sh');
  assert.match(build, /assets\/fonts/);
  assert.match(build, /assets\/emoji\/\*\.png dist\/img\/r\//);
});

test('HOME-3 a reset link on the home page goes to the reset page', () => {
  assert.match(page, /<script src="forward\.js"><\/script>/);
  const run = (hash) => {
    let to = null;
    const result = new Function('location', read('../public/forward.js'));
    result({ hash, replace: (url) => (to = url) });
    return to;
  };
  assert.equal(run('#access_token=x'), 'reset/#access_token=x');
  assert.equal(run('#features'), null);
});
