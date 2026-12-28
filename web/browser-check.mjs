// browser-check.mjs — play the example carts in headless Chromium (backlog
// items 099, 100, 101 and 203). web/replay-sbcl.lisp has written a page for
// each as (export-web) does. On each page 300 frames are stepped with a fixed
// key script: the screen must be the one SBCL's player gives, with 22050 samples
// a second and no error, and the canvas must show it. Then a real key starts
// the game, which must run on its own. Every request but the page's own
// files is refused.
//
// node browser-check.mjs DIR      where checks.web-player in flake.nix sets PLAYWRIGHT_MODULE
import { createRequire } from "node:module";
const { chromium } = createRequire(import.meta.url)(process.env.PLAYWRIGHT_MODULE ?? "playwright");
import { createServer } from "node:http";
import { readFileSync, readdirSync } from "node:fs";
import { join, extname, basename, resolve } from "node:path";
import { pathToFileURL } from "node:url";

const dir = resolve(process.argv[2]);
const expected = JSON.parse(readFileSync(join(dir, "expected.json"), "utf8"));
// Carts that call CL:RANDOM: SBCL and ECL give different sequences, so their
// screens differ until clonsol has a generator of its own (item 099).
const random = ["fang-3", "fang-4", "fang-5", "romskyting"];

const types = { ".html": "text/html", ".js": "text/javascript", ".wasm": "application/wasm" };
const server = createServer((req, res) => {
  const file = join(dir, decodeURIComponent(new URL(req.url, "http://x").pathname));
  try {
    const body = readFileSync(file);
    res.writeHead(200, { "content-type": types[extname(file)] || "application/octet-stream" });
    res.end(body);
  } catch { res.writeHead(404); res.end(); }
});
await new Promise((done) => server.listen(0, "127.0.0.1", done));
const site = `http://127.0.0.1:${server.address().port}`;

// Mesa draws, on the processor.
const browser = await chromium.launch({ args: ["--use-gl=angle", "--use-angle=gl-egl", "--ignore-gpu-blocklist"] });
let failed = 0;
const report = (ok, what, details) => { if (!ok) failed++; console.log(`${ok ? "ok  " : "FAIL"} ${what}: ${JSON.stringify(details)}`); };

async function openPage(url, options = {}) {
  const tab = await browser.newPage({ viewport: { width: 560, height: 420 }, ...options });
  const refused = [], problems = [];
  await tab.route("**/*", (route) => {
    const u = route.request().url();
    if (u.startsWith(url.startsWith("file:") ? "file:" : site) || u.startsWith("blob:") || u.startsWith("data:")) return route.continue();
    refused.push(u);
    return route.abort();
  });
  // Count the seconds of sound the page plays.
  await tab.addInitScript(() => {
    window.soundSeconds = 0;
    const start = AudioBufferSourceNode.prototype.start;
    AudioBufferSourceNode.prototype.start = function (...when) { window.soundSeconds += this.buffer.duration; return start.apply(this, when); };
  });
  tab.on("pageerror", (e) => problems.push(e.message));
  const start = Date.now();
  await tab.goto(url);
  await tab.waitForFunction(() => window.clonsol, null, { timeout: 60000 });
  const lisp = (form) => tab.evaluate((text) => window.clonsol.evaluate(text), form);
  return { tab, refused, problems, lisp, readyMs: Date.now() - start };
}

const replay = `(let ((samples 0))
  (clonsol::player-load (clonsol.page::read-text "/game.cart"))
  (dotimes (f 300)
    (case f (30 (clonsol::player-key :right t)) (60 (clonsol::player-key :z t)) (70 (clonsol::player-key :z nil)))
    (incf samples (clonsol::player-frame)))
  (clonsol::player-key :right nil)
  (setf clonsol::*player-running* nil clonsol.page::*begun* t)
  (clonsol.page::copy-screen)
  samples)`;

async function checkPage(url, name) {
  const { tab, refused, problems, lisp, readyMs } = await openPage(url);
  const samples = Number(await lisp(replay));
  const error = await lisp("(clonsol::player-error)");
  const screen = JSON.parse(await lisp('(map (quote string) (lambda (c) (char "0123456789abcdef" c)) clonsol::*screen*)'));
  const palette = (await lisp("(loop for i below 16 collect (clonsol::color-rgb i))")).slice(1, -1).split(" ").map(Number);
  let sum = 0;
  for (let i = 0; i < screen.length; i++) {
    const rgb = palette[parseInt(screen[i], 16)];
    [rgb >> 16, (rgb >> 8) & 255, rgb & 255, 255].forEach((byte, j) => { sum = (sum * 31 + byte + 4 * i + j + 1) % 1000000007; });
  }
  // What the canvas shows, at the middle of each of the game's pixels.
  await tab.waitForTimeout(200);
  const picture = (await tab.screenshot({ clip: { x: 88, y: 18, width: 384, height: 384 } })).toString("base64");
  const wrong = await tab.evaluate(async ([picture, screen, palette]) => {
    const image = await createImageBitmap(await (await fetch("data:image/png;base64," + picture)).blob());
    const context = new OffscreenCanvas(384, 384).getContext("2d");
    context.drawImage(image, 0, 0);
    const shown = context.getImageData(0, 0, 384, 384).data;
    let wrong = 0;
    for (let i = 0; i < 128 * 128; i++) {
      const at = 4 * (384 * (3 * (i >> 7) + 1) + 3 * (i & 127) + 1), rgb = palette[parseInt(screen[i], 16)];
      if (shown[at] !== rgb >> 16 || shown[at + 1] !== ((rgb >> 8) & 255) || shown[at + 2] !== (rgb & 255)) wrong++;
    }
    return wrong;
  }, [picture, screen, palette]);

  await lisp('(progn (clonsol::player-load (clonsol.page::read-text "/game.cart")) (setf clonsol.page::*begun* nil))');
  await tab.waitForTimeout(200);
  const waiting = Number(await lisp("clonsol::*cart-frames*"));
  await tab.keyboard.press("ArrowLeft");
  await tab.waitForTimeout(300);
  const before = Number(await lisp("clonsol::*cart-frames*")), soundBefore = await tab.evaluate(() => window.soundSeconds);
  await tab.waitForTimeout(2000);
  const framesInTwoSeconds = Number(await lisp("clonsol::*cart-frames*")) - before;
  const sound = await tab.evaluate((before) => window.soundSeconds - before, soundBefore);
  const after = await lisp("(clonsol::player-error)");
  const same = sum === expected[name];
  // The byline may cover a few of the lowest pixels.
  report((same || random.includes(name)) && samples === 220500 && error === "NIL" && after === "NIL" && wrong < 100 && waiting === 0 &&
         framesInTwoSeconds >= 50 && sound > 1.7 && !refused.length && !problems.length,
         (url.startsWith("file:") ? "single " : "") + name,
         { sum, expected: expected[name], samples, error, after, wrong, waiting, framesInTwoSeconds, sound, readyMs, refused, problems });
  await tab.close();
}

for (const file of readdirSync(dir).filter((f) => f.endsWith(".html"))) await checkPage(`${site}/${file}`, basename(file, ".html"));
await checkPage(pathToFileURL(join(dir, "single", "plattform.html")).href, "plattform");

// clonsol's own texts are in the language the game was exported in.
for (const [name, lang, keyword, byline] of [["plattform", "nb", ":NO", "av "], ["platformer", "en", ":EN", "by "]]) {
  const { tab, lisp } = await openPage(`${site}/${name}.html`);
  const found = { lang: await tab.evaluate(() => document.documentElement.lang), language: await lisp("clonsol::*language*"),
                  byline: await tab.locator("#byline").textContent() };
  report(found.lang === lang && found.language === keyword && found.byline.startsWith(byline), `the language of ${name}`, found);
  await tab.close();
}

// The licences can be read in the page, also when the file is all one has; then the keys are the game's again.
{
  const { tab } = await openPage(pathToFileURL(join(dir, "single", "plattform.html")).href);
  // Pressed from inside the page: Nix's sandbox has no fonts, so the buttons' words take no room there.
  const press = (button) => tab.evaluate((button) => document.querySelector(button).click(), button);
  await press("#licenses-button");
  const opened = await tab.evaluate(() => document.getElementById("licenses").open);
  const text = await tab.locator("#licenses pre").textContent();
  const missing = ["ECL and GMP", "GNU LESSER GENERAL PUBLIC LICENSE", "END OF TERMS AND CONDITIONS", "SHA-256: ", "Symbolics",
    "Boeing", "Xerox", "Hans-J. Boehm", "Emscripten authors", "musl", "LLVM Exceptions", "SIL OPEN FONT LICENSE"].filter((part) => !text.includes(part));
  if (process.env.CLONSOL_SHOTS_DIR) await tab.screenshot({ path: join(process.env.CLONSOL_SHOTS_DIR, "licenses.png") });
  await press("#licenses form button");
  await tab.waitForTimeout(100);
  const focus = await tab.evaluate(() => document.activeElement.id);
  if (process.env.CLONSOL_SHOTS_DIR) await tab.screenshot({ path: join(process.env.CLONSOL_SHOTS_DIR, "page.png") });
  report(opened && !missing.length && focus === "raclette", "the licences in the page", { opened, length: text.length, missing, focus });
  await tab.close();
}

// A phone's buttons, a game controller and an error, on one cart.
{
  const { tab, lisp } = await openPage(site + "/hei.html", { hasTouch: true, isMobile: true });
  const held = (player, button) =>
    lisp(`(plusp (aref (clonsol::in-frames clonsol::*input*) ${player} (clonsol::button-index :${button})))`);
  const button = await tab.locator('#pad button[data-key="right"]').boundingBox();
  await tab.locator('#pad button[data-key="right"]').dispatchEvent("pointerdown", { pointerId: 1, pointerType: "touch", isPrimary: true })
    .catch(() => {});
  await tab.waitForTimeout(300);
  const touched = await held(0, "right");
  await tab.locator('#pad button[data-key="right"]').dispatchEvent("pointerup", { pointerId: 1, pointerType: "touch", isPrimary: true });
  await tab.waitForTimeout(300);
  const released = await held(0, "right");
  report(button && touched === "T" && released === "NIL", "a phone's button", { seen: !!button, touched, released });

  await tab.evaluate(() => {
    const pad = (index, pressed, axes) => ({ index, mapping: "standard", axes,
      buttons: Array.from({ length: 17 }, (_, i) => ({ pressed: i === pressed, value: 0 })) });
    navigator.getGamepads = () => [pad(0, 0, [0, 0, 0, 0]), pad(1, -1, [-0.9, 0, 0, 0])];
  });
  await tab.waitForTimeout(300);
  const pads = [await held(0, "a"), await held(1, "left"), await held(1, "a"), await held(0, "left")];
  report(pads.join() === "T,T,NIL,NIL", "two game controllers", pads);

  await lisp('(eval (read-from-string "(defun cart.hei::update () (car 1))"))');
  await tab.waitForTimeout(300);
  const error = await lisp("(clonsol::player-error)");
  report(error.includes("Feil i update:"), "an error stops the game and is shown", error);
  if (process.env.CLONSOL_SHOTS_DIR) await tab.screenshot({ path: join(process.env.CLONSOL_SHOTS_DIR, "error.png") });
  await tab.close();
}

await browser.close();
server.close();
process.exit(failed ? 1 : 0);
