// browser-check.mjs — play exported games in headless Chromium (backlog
// items 100 and 101). For each page: every request but the page's own files
// is refused; 300 frames are stepped with a fixed key script and the screen
// compared with the checksum SBCL's player gives; the canvas is checked to
// show that screen; then a real key press starts the game, which must run on
// its own without an error.
//
// node browser-check.mjs EXPECTED.json PAGE...
//   EXPECTED.json maps a cart name to its checksum after 300 frames.
//   A PAGE is a single-file .html (opened from file://) or a folder with
//   index.html (served from a local web server, as a web site would).
import { createRequire } from 'node:module';
const { chromium } = createRequire(import.meta.url)('playwright');
import { createServer } from 'node:http';
import { readFileSync, statSync } from 'node:fs';
import { join, basename, extname } from 'node:path';
import { pathToFileURL } from 'node:url';

const [expectedPath, ...pages] = process.argv.slice(2);
const expected = JSON.parse(readFileSync(expectedPath, 'utf8'));
const types = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm' };

function serve(dir) {
  return new Promise((resolve) => {
    const server = createServer((req, res) => {
      const file = join(dir, decodeURIComponent(new URL(req.url, 'http://x').pathname).replace(/^\/$/, '/index.html'));
      try {
        const body = readFileSync(file);
        res.writeHead(200, { 'content-type': types[extname(file)] || 'application/octet-stream' });
        res.end(body);
      } catch { res.writeHead(404); res.end(); }
    });
    server.listen(0, '127.0.0.1', () => resolve(server));
  });
}

const browser = await chromium.launch();
let failed = 0;
for (const page of pages) {
  const folder = statSync(page).isDirectory();
  const server = folder ? await serve(page) : null;
  const url = folder ? `http://127.0.0.1:${server.address().port}/` : pathToFileURL(page).href;
  const origin = folder ? new URL(url).origin : 'file://';
  const name = folder ? basename(page).replace(/-web$/, '') : basename(page, '.html');
  const tab = await browser.newPage();
  const refused = [];
  await tab.route('**/*', (route) => {
    const u = route.request().url();
    if (u.startsWith(origin) || u.startsWith('blob:') || u.startsWith('data:')) return route.continue();
    refused.push(u);
    return route.abort();
  });
  const problems = [];
  tab.on('pageerror', (e) => problems.push(e.message));
  const t0 = Date.now();
  await tab.goto(url);
  await tab.waitForFunction(() => window.clonsol, null, { timeout: 60000 });
  const readyMs = Date.now() - t0;
  const result = await tab.evaluate(() => {
    const { api, module: m, present } = window.clonsol;
    const t = performance.now();
    for (let f = 0; f < 300; f++) {
      if (f === 30) api.key('right', 1);
      if (f === 60) api.key('z', 1);
      if (f === 70) api.key('z', 0);
      api.frame();
    }
    const frameMs = (performance.now() - t) / 300;
    api.key('right', 0);
    const p = api.pixels();
    let h = 0;
    for (let i = 0; i < 128 * 128 * 4; i++) h = (h * 31 + m.HEAPU8[p + i] + i + 1) % 1000000007;
    present();
    const shown = document.getElementById('screen').getContext('2d').getImageData(0, 0, 128, 128).data;
    let same = true;
    for (let i = 0; i < shown.length; i++) if (shown[i] !== m.HEAPU8[p + i]) { same = false; break; }
    return { sum: h, canvasShowsScreen: same, frameMs: +frameMs.toFixed(1), error: api.error() };
  });
  const before = await tab.evaluate(() => window.clonsol.frames());
  await tab.keyboard.press('ArrowLeft');
  await tab.waitForTimeout(1000);
  const after = await tab.evaluate(() => window.clonsol.frames());
  const noticeHidden = await tab.evaluate(() => document.getElementById('notice').hidden);
  const ok = result.sum === expected[name] && result.canvasShowsScreen && !result.error &&
             after - before >= 20 && noticeHidden && refused.length === 0 && problems.length === 0;
  if (!ok) failed++;
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${folder ? 'folder' : 'single'} ${name}: ` + JSON.stringify({
    ...result, expected: expected[name], readyMs, framesInOneSecond: after - before, noticeHidden, refused, problems }));
  await tab.close();
  server?.close();
}
await browser.close();
process.exit(failed ? 1 : 0);
