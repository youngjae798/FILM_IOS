// Exports ../FILM_APP/films.js and lr.js to JSON for the iOS app (same fields, same order, base64 strings untouched).
// Usage: node tools/export-data.js [path to FILM_APP]
'use strict';
const fs = require('fs'), path = require('path');
const app = path.resolve(process.argv[2] || path.join(__dirname, '..', '..', 'FILM_APP'));
const out = path.join(__dirname, '..', 'Sources', 'FilmCore', 'Resources');

global.window = {};
global.atob = (s) => Buffer.from(s, 'base64').toString('binary');
(0, eval)(fs.readFileSync(path.join(app, 'films.js'), 'utf8'));
(0, eval)(fs.readFileSync(path.join(app, 'lr.js'), 'utf8'));
const films = global.window.FILMS, lr = global.window.LR_FILMS;

if (films.length !== 238 || lr.length !== 32) throw new Error('unexpected counts ' + films.length + ' / ' + lr.length);
films.forEach((f) => {
  if (Buffer.from(f.g, 'base64').length !== 2048 || f.m.length !== 9) throw new Error('bad camera film ' + f.n);
});
lr.forEach((f) => {
  if (Buffer.from(f.t, 'base64').length !== f.d * f.d * f.d * 6) throw new Error('bad Lightroom film ' + f.n);
});
fs.writeFileSync(path.join(out, 'films.json'), JSON.stringify(films));
fs.writeFileSync(path.join(out, 'lr.json'), JSON.stringify(lr));
console.log('films.json', films.length, 'lr.json', lr.length);
