// Writes every app and site icon. Run from the repository root:
//   node tool/make_icons.mjs
// Needs Playwright with Chromium installed; it is not an app dependency.
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';

const { chromium } = createRequire(import.meta.url)('playwright');

// The same colours as lib/design/app_colors.dart.
const INK = '#0B1F17';
const LIME = '#B7F34A';
const WHITE = '#FFFFFF';

const stitches = [[27, 22], [36, 31], [44, 42], [51, 54], [57, 66], [61, 77]];
const seams = (colour) =>
  `<g fill="none" stroke="${colour}" stroke-linecap="round">
    <path stroke-width="3.5" d="M24 12c24 16 40 40 46 74M32 8c24 16 40 40 46 74"/>
    <g stroke-width="2.5">${stitches.map(([x, y]) => `<path d="M${x} ${y}l9-4"/>`).join('')}</g>
  </g>`;

// Drawn on the 108 unit canvas of an Android adaptive icon.
function art({ main, accent, seam }) {
  const ball = `<g transform="translate(30.5 51.5) scale(.25)">
    <circle cx="50" cy="50" r="48" fill="${accent}"/>${seams(seam)}</g>`;
  const hammer = `<g transform="translate(43 34) rotate(-72) scale(.86)">
    <g fill="${main}">
      <rect x="-4" y="6" width="8" height="38" rx="4"/>
      <rect x="-20" y="-10" width="40" height="20" rx="4"/>
    </g>
    <g fill="${accent}">
      <rect x="-15" y="-10" width="5" height="20"/>
      <rect x="10" y="-10" width="5" height="20"/>
    </g>
    <g fill="${main}">
      <rect x="-23" y="-12" width="6" height="24" rx="2.5"/>
      <rect x="17" y="-12" width="6" height="24" rx="2.5"/>
    </g>
  </g>`;
  const block = `<g fill="${main}">
    <rect x="24" y="82" width="38" height="7" rx="3"/>
    <rect x="30" y="76" width="26" height="7" rx="2"/>
  </g>`;
  return `<g transform="translate(57 54) scale(.74) translate(-54 -54)">${hammer}${ball}${block}</g>`;
}

const colour = art({ main: WHITE, accent: LIME, seam: INK });
// Themed icons use only transparency, so the seams and bands are cut out.
const single = `<mask id="cut" maskUnits="userSpaceOnUse" x="0" y="0" width="108" height="108">
  ${art({ main: WHITE, accent: WHITE, seam: '#000' })}</mask>
  <rect width="108" height="108" fill="${WHITE}" mask="url(#cut)"/>`;

// Launchers show the middle 72 units of the 108 canvas.
const shown = (size, radius) =>
  `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="18 18 72 72">
<rect x="18" y="18" width="72" height="72" rx="${radius}" fill="${INK}"/>${colour}</svg>`;
const layer = (size, body) =>
  `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 108 108">${body}</svg>`;

const browser = await chromium.launch();
const page = await browser.newPage();

async function png(path, size, svg) {
  await page.setViewportSize({ width: size, height: size });
  await page.setContent(`<body style="margin:0;background:transparent">${svg}</body>`);
  writeFileSync(path, await page.screenshot({ omitBackground: true }));
}

const res = 'android/app/src/main/res';
for (const dir of ['mipmap-anydpi-v26', 'drawable-xxxhdpi']) mkdirSync(`${res}/${dir}`, { recursive: true });
for (const [density, size] of [['mdpi', 48], ['hdpi', 72], ['xhdpi', 96], ['xxhdpi', 144], ['xxxhdpi', 192]]) {
  await png(`${res}/mipmap-${density}/ic_launcher.png`, size, shown(size, 16));
}
await png(`${res}/drawable-xxxhdpi/ic_launcher_foreground.png`, 432, layer(432, colour));
await png(`${res}/drawable-xxxhdpi/ic_launcher_monochrome.png`, 432, layer(432, single));
writeFileSync(`${res}/mipmap-anydpi-v26/ic_launcher.xml`, `<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@drawable/ic_launcher_foreground"/>
    <monochrome android:drawable="@drawable/ic_launcher_monochrome"/>
</adaptive-icon>
`);
writeFileSync(`${res}/values/ic_launcher_background.xml`, `<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">${INK}</color>
</resources>
`);

// iOS rounds the corners itself and rejects transparency.
const ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
for (const image of JSON.parse(readFileSync(`${ios}/Contents.json`)).images) {
  const size = Math.round(parseFloat(image.size) * parseInt(image.scale, 10));
  await png(`${ios}/${image.filename}`, size, shown(size, 0));
}

writeFileSync('site/public/icon.svg', `${shown(64, 16)}\n`);
await png('site/public/apple-touch-icon.png', 180, shown(180, 0));
await browser.close();
