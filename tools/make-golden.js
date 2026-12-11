// Makes Tests/FilmCoreTests/Resources/golden.json: the web page's own paint() (cut out of FILM_APP/app.js) run on a
// synthetic photo, as the reference the Swift engine is tested against.
// Usage: node tools/make-golden.js [path to FILM_APP]
'use strict';
const fs = require('fs'), path = require('path');
const app = path.resolve(process.argv[2] || path.join(__dirname, '..', '..', 'FILM_APP'));

global.window = {};
global.atob = (s) => Buffer.from(s, 'base64').toString('binary');
(0, eval)(fs.readFileSync(path.join(app, 'films.js'), 'utf8'));
(0, eval)(fs.readFileSync(path.join(app, 'lr.js'), 'utf8'));
const cam = global.window.FILMS, lr = global.window.LR_FILMS;

// the look maths of app.js: from "look maths" up to the "images" section
const js = fs.readFileSync(path.join(app, 'app.js'), 'utf8');
const a = js.indexOf('// ---------------------------------------------------------------- look maths');
const b = js.indexOf('// ---------------------------------------------------------------- images');
if (a < 0 || b < a) throw new Error('sections of app.js not found');
const m = new Function('atob', "'use strict';" + js.slice(a, b) + '\nreturn { paint: paint };')(global.atob);

// synthetic photo: a smooth blue "sky" with +-2 noise on the left (exercises the noise guard), random colours on the right
const W = 40, H = 140;   // H crosses the 64-row strips of the guard
let seed = 12345;
const rnd = () => (seed = (Math.imul(seed, 1103515245) + 12345) >>> 0) / 4294967296;
const src = new Uint8ClampedArray(W * H * 4);
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
  const p = (y * W + x) * 4;
  if (x < 20) {
    src[p] = 148 + (y % 7) + Math.floor(rnd() * 5) - 2;
    src[p + 1] = 203 + Math.floor(rnd() * 5) - 2;
    src[p + 2] = 250 - (x >> 2) + Math.floor(rnd() * 3) - 1;
  } else {
    src[p] = Math.floor(rnd() * 256); src[p + 1] = Math.floor(rnd() * 256); src[p + 2] = Math.floor(rnd() * 256);
  }
  src[p + 3] = 255;
}
const b64 = (u8) => Buffer.from(u8.buffer, u8.byteOffset, u8.length).toString('base64');

const cases = [];
// the app has no strength setting: every film at 100%
function add(kind, index, film) {
  const dst = new Uint8ClampedArray(W * H * 4);
  m.paint(src, dst, W, film, 100);
  cases.push({ kind, index, name: film.n, out: b64(dst) });
}
[0, 1, 60, 119, 200, 237].forEach((i) => add('camera', i, cam[i]));
[0, 1, 5, 13, 20, 31].forEach((i) => add('lut', i, lr[i]));

fs.writeFileSync(path.join(__dirname, '..', 'Tests', 'FilmCoreTests', 'Resources', 'golden.json'),
  JSON.stringify({ width: W, height: H, src: b64(src), cases }));
console.log('golden.json', cases.length, 'cases');
