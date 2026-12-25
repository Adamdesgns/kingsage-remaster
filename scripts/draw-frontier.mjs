// node --experimental-strip-types scripts/draw-frontier.mjs [--check]
// Render one fixed study. No terrain, town or transport changes in Emberfall.
import assert from "node:assert/strict";
import { readFile, writeFile } from "node:fs/promises";
import { WORLD_SIZE } from "../packages/game-core/src/contracts.ts";
import { generateFrontierRegion, previewFrontierRoad } from "../packages/game-core/src/frontier.ts";

const check = process.argv[2] === "--check";
assert.equal(process.argv.length, check ? 3 : 2, "Expected no arguments or --check");
const file = new URL("../docs/plans/arthurs-marches.svg", import.meta.url);
const seed = "gate-b-emberfall";
const places = Array.from({ length: 9 }, (_, i) => generateFrontierRegion(seed, i % 3 + 1, Math.floor(i / 3) + 2));
const highlighted = new Set([2, 3].map(y => previewFrontierRoad(seed, 2, y, "S").id));
const size = 350, tile = size / WORLD_SIZE, edge = 3 * size;
const ink = "#233c39", ochre = "#98652d", red = "#9b2f1e", paper = "#fff2d1";
const serif = "Georgia, 'Times New Roman', 'Liberation Serif', serif";
const sans = "Arial, 'Liberation Sans', sans-serif";
const parts = [];
const add = line => parts.push(line);
const stamp = (id, x, y, attrs = "") => `<use xlink:href="#${id}" x="${x}" y="${y}" ${attrs}/>`;
const label = (x, y, content, height, options = "") => add(
  `<text x="${x}" y="${y}" font-size="${height}" ${options}>${content}</text>`);
const line = (d, color, width, extra = "") =>
  add(`<path d="${d}" fill="none" stroke="${color}" stroke-width="${width}" ${extra}/>`);

// Small pen drawings. Landmarks use the generator's trace identifiers.
// Text stays selectable, and texture repeats within each tract.
const country = {
  greenwood: ["Greenwood", "#abc392", "#3f6247", "M-14 5q-7-6 2-11q5-10 11 0q8 7 0 11ZM-7-4V10M-4 4Q-7-6 0-8Q6-20 12-7Q21-1 13 4ZM7-7V8M4-3l3 3l4-5M-12 10h10M3 8h8"],
  riverlands: ["Riverlands", "#a4cacc", "#32646f", "M-20 0q5-5 10 0t10 0t10 0t10 0M-12 7q5-5 10 0t10 0M-9-7q5-5 10 0t10 0"],
  uplands: ["Uplands", "#e8c68a", "#925f31", "M-22 7l12-13l6 6l8-13l10 14l3-3l6 9M-10 7l6-7M-6 7l7-10M0 6l3-5M3-12l3 9l4-2M-18 10h18M7 9h8"],
  fen: ["Fen", "#c5c68c", "#5b6537", "M-19 5h10m3 0h17m3 0h6M-11 10h17M-9 3q0-9-5-11M-6 3q0-12-1-16M-3 3q-1-10 4-13M5 3q0-7-3-8M10 3q0-7 5-9M7 3v-13"],
};
const crossings = {
  "oak-bridge": ["Oak bridge", "M-10-9v18M10-9v18M-7-6H7M-7-2H7M-7 2H7M-7 6H7"],
  "stepping-stones": ["Stepping stones", "M-9 7l3 1M1 2l6-2M-6-6l4-2"],
  "ridge-track": ["Ridge track", "M-11 6L-2-8L4 1L7-3L12 6M-6 6L-2 0"],
  "roman-causeway": ["Roman causeway", "M-11-6h22M-11-2h22M-11 7V3a5.5 5.5 0 0 1 11 0V7V3a5.5 5.5 0 0 1 11 0V7"],
};
const marks = {
  "hollow-oak": ["Hollow Oak", "M-8 13l6-7v-8l-7 2q-10-3-4-10q-2-7 6-6q5-8 11-1q10-3 9 6q9 6-1 11L4-1v8l6 6ZM-2 12V7q2-6 4 0v5M-8-8l7 6l7-9M0-3l8-3M-12 14h25"],
  "round-table-carving": ["Round Table|Carving", "M0-16a16 16 0 1 0 .1 0ZM0-10a10 10 0 1 0 .1 0ZM0-16v6M0 10v6M10 0h6M-16 0h6M7 7l4 4M-7 7l-4 4M7-7l4-4M-7-7l-4-4M0-6V6M-3-3h6"],
  "broken-aqueduct": ["Broken Aqueduct", "M-18 12V-11h17l-3 4l4 4L-3 4h-2a5 5 0 0 0-10 0v8ZM18 12V-11H8l2 4l-5 3l2 5q8-6 8 5v6ZM-18-7h14M11-7h7M-18 13h14m10 0h13"],
  "cwm-cairn": ["Cwm Cairn", "M-16 12l2-7l12-2l4 9ZM2 12l-1-8l11 1l4 7ZM-11 4l2-7l15-2l4 9ZM-5-4l2-8h6l2 7ZM-18 13h36M-1-16v-4M-8-11l-3-3M8-11l3-3"],
  "ring-fort": ["Ring Fort", "M-16-7q14-11 32 0v13q-16 12-32 0ZM-16-7q13 12 32 0M-8-2v-6l-6-1M8-2v-6l6-1M-3 10V5q3-5 6 0v5M0-8v-10l8 3l-8 2M-12-1v6m24-6v6"],
  "drowned-bell": ["Drowned Bell", "M-13 7q4-4 4-11q0-8 9-8q9 0 9 8q0 7 4 11ZM-9 3H9M-2-12v-4h4v4M-3 7q3 6 6 0M-16 14q4-4 8 0t8 0t8 0t8 0"],
  "pendragon-beacon": ["Pendragon|Beacon", "M-11 15l3-13l-3-5h22L8 2l3 13ZM-8 2H8M0 7v4M-5-5q-6-5 1-10l1 4q3-3 2-10Q11-10 5-5M-12 15h24"],
  "reed-chapel": ["Reed Chapel", "M-15 12V-3l8-10L1-3V12ZM-15-3H1L14-1l-4-8H-3M13-1V12H1M-7-12v-8M-10-17h6M-10 12V5q3-6 6 0v7M7 2v5M-17 13h33"],
};
add(`<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="1200" height="1540" viewBox="0 0 1200 1540" role="img" aria-labelledby="title desc">
<title id="title">Arthur’s Marches • Kingsmarch frontier study</title>
<desc id="desc">Generated preview of nine regions from ${seed}, separate from the live world. The red road leads south from the Round Table Carving across stepping stones to a Ring Fort, then over a Roman causeway to the Pendragon Beacon.</desc>
<defs>
<linearGradient id="vellum" x2="100%" y2="100%"><stop stop-color="#f4e4bd"/><stop offset=".5" stop-color="#fff6dc"/><stop offset="1" stop-color="#eddbb5"/></linearGradient>
<g id="star"><path d="M0-9L2-2L9 0L2 2L0 9L-2 2L-9 0L-2-2Z" fill="${ochre}"/></g>`);
for (const [id, [, base, pen, d]] of Object.entries(country)) {
  add(`<g id="pen-${id}"><path d="${d}" fill="none" stroke="${pen}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></g>
<pattern id="${id}" width="170" height="138" patternUnits="userSpaceOnUse">
<rect width="170" height="138" fill="${base}"/>
<g opacity=".49">${stamp("pen-" + id, 30, 29)}${stamp("pen-" + id, 118, 51)}${stamp("pen-" + id, 70, 112)}</g>
<path d="M57 65h7m-3 4h13m60 38h17m-22 5h11M6 94h11m4 0h2M91 11h7" fill="none" stroke="${pen}" stroke-width="2" opacity=".32"/>
</pattern>`);
}
for (const [id, [, d]] of Object.entries(crossings)) {
  add(`<g id="${id}"><circle r="18" stroke="${paper}" stroke-width="2" fill="${ink}"/><path d="${d}" fill="none" stroke="${paper}" stroke-width="${id === "stepping-stones" ? 5 : 2.3}" stroke-linecap="round" stroke-linejoin="round"/></g>`);
}
for (const [id, [, d]] of Object.entries(marks)) {
  add(`<g id="${id}"><circle r="27" stroke="${ink}" stroke-width="3" fill="${paper}"/><circle r="23" stroke="${ochre}" stroke-width="1" fill="none"/><path d="${d}" fill="none" stroke="${ink}" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></g>`);
}
add(`</defs>
<g font-family="${serif}" fill="${ink}" text-anchor="middle">
<rect width="1200" height="1540" fill="url(#vellum)"/>
<rect x="14" y="14" width="1172" height="1512" fill="none" stroke="${ink}" stroke-width="3"/>
<rect x="21" y="21" width="1158" height="1498" fill="none" stroke="${ochre}"/>`);
for (const x of [39, 1161]) for (const y of [39, 1501]) add(stamp("star", x, y));
add(`<g transform="translate(125 101)" stroke="${ochre}">
<circle r="44" fill="none"/><circle r="38" fill="none" stroke-dasharray="2 4"/>
<path d="M-28-28L0-7L28-28L7 0L28 28L0 7L-28 28L-7 0Z" fill="${ochre}"/>
<path d="M0-48L9-9L57 0L9 9L0 56L-9 9L-57 0L-9-9Z" fill="${paper}"/>
<path d="M0-48L9-9L0 0ZM57 0L9 9L0 0ZM0 56L-9 9L0 0ZM-57 0L-9-9L0 0Z" stroke="none"/>
<circle r="5" fill="${red}"/></g>`);
label(125, 49, "N", 21, 'font-weight="bold"');
const caps = `font-family="${sans}" font-weight="bold" letter-spacing="3"`;
label(600, 63, "KINGSMARCH   •   FRONTIER ATLAS", 21, `${caps} fill="${red}"`);
label(600, 132, "Arthur’s Marches", 74, 'font-weight="bold"');
label(1052, 87, "PLATE", 20, caps);
label(1052, 136, "I", 51);
line("M220 155H580M620 155H980", ochre, 1.5);
add(stamp("star", 600, 155));
add('<g transform="translate(75 207)">');
for (let i = 0; i < 3; i++) {
  label(size * (i + .5), -14, "X " + (i + 1), 20, caps);
  label(-27, size * (i + .5) + 7, "Y" + (i + 2), 19, caps);
}
for (const p of places) {
  add(`<rect x="${size * (p.x - 1)}" y="${size * (p.y - 2)}" width="${size}" height="${size}" fill="url(#${p.terrain})"/>`);
}
for (const i of [size, size * 2]) line(`M0 ${i}h${edge}M${i} 0v${edge}`, ink, 1.6, 'stroke-dasharray="8 7" opacity=".72"');
const center = (p, point) => [(p.x - 1) * size + (point.x + .5) * tile, (p.y - 2) * size + (point.y + .5) * tile];
const passes = new Map();
const routes = [[], []];
for (const p of places) {
  const hub = center(p, p.junction);
  for (const c of Object.values(p.crossings)) {
    const exit = center(p, c.exit), entry = center(c.to, c.entry);
    const x = (exit[0] + entry[0]) / 2, y = (exit[1] + entry[1]) / 2;
    routes[Number(highlighted.has(c.id))].push(`M${hub}L${exit}L${x},${y}`);
    if (x > 0 && x < edge && y > 0 && y < edge) {
      if (passes.has(c.id)) assert.deepEqual(passes.get(c.id), [x, y, c.kind]);
      passes.set(c.id, [x, y, c.kind]);
    }
  }
}
assert.equal(passes.size, 12);
assert.equal(new Set(places.map(p => p.terrain)).size, 4);
assert.equal(new Set(Array.from(passes.values(), ([, , kind]) => kind)).size, 4);
assert.deepEqual(places.filter(p => p.x === 2).map(p => p.junction.trace),
  ["round-table-carving", "ring-fort", "pendragon-beacon"]);
assert.equal(routes[1].length, 4);
line(routes[0].join(""), "#74532b", 8);
line(routes[0].join(""), "#fff0c8", 4);
line(routes[1].join(""), paper, 15);
line(routes[1].join(""), red, 9);
for (const [id, [x, y, kind]] of passes) {
  if (highlighted.has(id)) add(`<circle cx="${x}" cy="${y}" r="23" fill="${red}"/>`);
  add(stamp(kind, x, y));
}
for (const p of places) {
  const mark = p.junction.trace;
  const [x, y] = center(p, p.junction);
  const focus = p.x === 2;
  if (focus) add(`<circle cx="${x}" cy="${y}" r="33" fill="${red}"/>`);
  add(stamp(mark, x, y));
  const lines = marks[mark][0].split("|");
  for (const [i, name] of lines.entries()) {
    const tx = focus ? x + 41 : x;
    const offset = mark === "pendragon-beacon" ? 40 : 8;
    const ty = focus ? y + offset + (i - (lines.length - 1) / 2) * 25 : y + 55;
    const style = `font-weight="bold" text-anchor="${focus ? "start" : "middle"}"`;
    label(tx, ty, name, 25, `${style} stroke="${paper}" stroke-linejoin="round" stroke-width="7" aria-hidden="true"`);
    label(tx, ty, name, 25, style);
  }
}
add(`<rect width="${edge}" height="${edge}" stroke="${ink}" stroke-width="4" fill="none"/>
<rect x="-7" y="-7" width="${edge + 14}" height="${edge + 14}" stroke="${ochre}" stroke-width="1.5" fill="none"/></g>`);
const left = 'text-anchor="start"';
for (const [i, [id, [name, color]]] of Object.entries(country).entries()) {
  const x = 91 + i * 256;
  add(`<rect x="${x - 25}" y="1292" width="50" height="34" rx="3" fill="${color}" stroke="${ink}"/>`);
  add(stamp("pen-" + id, x, 1309));
  label(x + 39, 1317, name, 25, left);
}
for (const [i, [id, [name]]] of Object.entries(crossings).entries()) {
  const x = 91 + i * 256;
  add(stamp(id, x, 1360));
  label(x + 39, 1368, name, 25, left);
}
line("M70 1402H1130", ochre, 1.5);
line("M76 1439H140", red, 8);
label(158, 1447, "South from the carving to Pendragon Beacon", 25, `${left} font-weight="bold"`);
label(1124, 1447, `${WORLD_SIZE} × ${WORLD_SIZE} tiles per region`, 21, 'font-style="italic" text-anchor="end"');
label(600, 1491, `Generated preview   •   v1   •   Seed ${seed}   •   Separate from live Emberfall`, 22, `font-family="${sans}"`);
add("</g></svg>\n");
const svg = parts.join("\n");
if (check) {
  if (await readFile(file, "utf8") !== svg) throw new Error("Frontier atlas changed. Review and redraw the SVG.");
  console.log("Frontier atlas matches nine regions, twelve shared crossings and two highlighted roads.");
} else {
  await writeFile(file, svg, "utf8");
}
