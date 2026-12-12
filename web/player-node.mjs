// player-node.mjs — run a cart in the WebAssembly player under Node, for
// checks and measurements (backlog items 098-100).
// Usage: node player-node.mjs player.mjs game.cart [frames]
// Prints how long loading took, the time per frame, the samples given and a
// checksum of the last screen.
import { pathToFileURL } from 'node:url';
import { readFileSync } from 'node:fs';

const [playerPath, cartPath, framesArg] = process.argv.slice(2);
const frames = Number(framesArg ?? 300);
const t0 = performance.now();
const m = await (await import(pathToFileURL(playerPath).href)).default();
const t1 = performance.now();
const load = m.cwrap('player_load', 'number', ['string']);
const frame = m.cwrap('player_frame', 'number', []);
const pixels = m.cwrap('player_pixels', 'number', []);
const key = m.cwrap('player_key', null, ['string', 'number']);
const error = m.cwrap('player_error', 'string', []);

const started = load(readFileSync(cartPath, 'utf8'));
const t2 = performance.now();
let samples = 0, slowest = 0;
for (let f = 0; f < frames; f++) {
  if (f === 30) key('right', 1);
  if (f === 60) key('z', 1);
  if (f === 70) key('z', 0);
  const s = performance.now();
  samples += frame();
  slowest = Math.max(slowest, performance.now() - s);
}
const t3 = performance.now();
const p = pixels();
let h = 0;
for (let i = 0; i < 128 * 128 * 4; i++) h = (h * 31 + m.HEAPU8[p + i] + i + 1) % 1000000007;
console.log(JSON.stringify({
  cart: cartPath.split('/').pop(), started: !!started, error: error(),
  bootMs: Math.round(t1 - t0), loadMs: Math.round(t2 - t1),
  frameMs: +((t3 - t2) / frames).toFixed(1), slowestMs: Math.round(slowest), samples, sum: h,
}));
