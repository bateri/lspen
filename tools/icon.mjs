// Draws lspen's icon, its mark (a folder, faded, with a `›` in it), as PNGs, and writes them to
// src/assets/icon-<side>-<theme>.png. A terminal draws a program's icon only from the bytes it is
// given, so the program carries them (src/program/app.luau names the files); run this again after
// changing the shapes here.
//
//   node tools/icon.mjs
//
// It uses nothing but Node: the shapes are strokes along SVG paths, filled with coverage taken from
// a grid of samples in each pixel, and the PNG is written by hand around zlib.

import { writeFileSync } from "node:fs";
import { deflateSync, crc32 } from "node:zlib";

/**
 * The mark in its 24-unit box, as SVG paths: each is a stroke of this width with round ends and
 * corners, and no fill. The folder is drawn faded, the `›` inside it at full strength.
 */
const WIDTH = 2.7;
const MARK = [
  {
    path: "M3.4 7.2a2.2 2.2 0 0 1 2.2-2.2h3.8l2.2 2.3h6.8a2.2 2.2 0 0 1 2.2 2.2v8.1a2.2 2.2 0 0 1-2.2 2.2h-12.8a2.2 2.2 0 0 1-2.2-2.2z",
    opacity: 0.65,
  },
  { path: "M10.4 10.4l3.1 3.1-3.1 3.1", opacity: 1 },
];

/**
 * The part of that box an icon shows: the mark (its strokes reach x 2.05–21.95, y 3.65–21.15)
 * with what is left of a unit around it.
 */
const FRAME = { x: 2, y: 2, side: 20 };

/** One colour for each ground, as an icon's `theme` says: the ground the icon is made to stand on. */
const COLOURS = {
  dark: [0xf4, 0x8f, 0x7f],
  light: [0x9e, 0x35, 0x2b],
};

/** 32 pixels is what a terminal's strip asks for on a Retina screen; 64 for those that draw larger. */
const SIDES = [32, 64];

const SAMPLES = 8;

/** Into how many straight pieces an arc is cut. */
const CUTS = 32;

/**
 * The straight pieces of a path, each as its two ends. A path here is made of M, L, H, V, A and Z,
 * in capitals (absolute) or small letters (relative), as an SVG path has them.
 */
function pieces(path) {
  const tokens = path.match(/[a-zA-Z]|-?(?:\d+\.?\d*|\.\d+)(?:e[-+]?\d+)?/g);
  const out = [];
  let [x, y] = [0, 0];
  let start = [0, 0];
  let command;
  let i = 0;
  const number = () => Number(tokens[i++]);
  const to = (nx, ny) => {
    out.push([x, y, nx, ny]);
    [x, y] = [nx, ny];
  };
  while (i < tokens.length) {
    // A command letter goes on for as many sets of numbers as follow it.
    if (/[a-zA-Z]/.test(tokens[i])) command = tokens[i++];
    const relative = command === command.toLowerCase();
    const [ox, oy] = relative ? [x, y] : [0, 0];
    switch (command.toUpperCase()) {
      case "M":
        [x, y] = [ox + number(), oy + number()];
        start = [x, y];
        // Numbers after a move are lines.
        command = relative ? "l" : "L";
        break;
      case "L":
        to(ox + number(), oy + number());
        break;
      case "H":
        to(ox + number(), y);
        break;
      case "V":
        to(x, oy + number());
        break;
      case "A": {
        const [rx, ry, turn, large, sweep] = [number(), number(), number(), number(), number()];
        const end = [ox + number(), oy + number()];
        for (const point of arc([x, y], end, rx, ry, turn, large, sweep)) to(...point);
        break;
      }
      case "Z":
        to(...start);
        break;
      default:
        throw new Error(`a path here has no ${command}`);
    }
  }
  return out;
}

/**
 * The points along an SVG arc from `from` to `to`, after `from`: the arc's centre is found as the
 * SVG specification says (its appendix on elliptical arcs, from end points to centre).
 */
function arc([x1, y1], [x2, y2], rx, ry, turn, large, sweep) {
  const phi = (turn * Math.PI) / 180;
  const [cos, sin] = [Math.cos(phi), Math.sin(phi)];
  const [mx, my] = [(x1 - x2) / 2, (y1 - y2) / 2];
  const [px, py] = [cos * mx + sin * my, -sin * mx + cos * my];
  // Radii too small for the ends are made just large enough.
  const reach = (px * px) / (rx * rx) + (py * py) / (ry * ry);
  if (reach > 1) [rx, ry] = [rx * Math.sqrt(reach), ry * Math.sqrt(reach)];
  const sign = large === sweep ? -1 : 1;
  const [rxx, ryy, pxx, pyy] = [rx * rx, ry * ry, px * px, py * py];
  const ratio = sign * Math.sqrt(Math.max(0, (rxx * ryy - rxx * pyy - ryy * pxx) / (rxx * pyy + ryy * pxx)));
  const [qx, qy] = [(ratio * rx * py) / ry, (-ratio * ry * px) / rx];
  const [cx, cy] = [cos * qx - sin * qy + (x1 + x2) / 2, sin * qx + cos * qy + (y1 + y2) / 2];
  const from = Math.atan2((py - qy) / ry, (px - qx) / rx);
  let span = Math.atan2((-py - qy) / ry, (-px - qx) / rx) - from;
  if (sweep && span < 0) span += 2 * Math.PI;
  if (!sweep && span > 0) span -= 2 * Math.PI;
  const out = [];
  for (let cut = 1; cut <= CUTS; cut++) {
    const angle = from + (span * cut) / CUTS;
    const [ex, ey] = [rx * Math.cos(angle), ry * Math.sin(angle)];
    out.push(cut === CUTS ? [x2, y2] : [cx + cos * ex - sin * ey, cy + sin * ex + cos * ey]);
  }
  return out;
}

const STROKES = MARK.map(({ path, opacity }) => ({ opacity, pieces: pieces(path) }));

/** Whether a point lies on a stroke: within half its width of one of its pieces. */
function inside(px, py, stroke) {
  const reach = (WIDTH / 2) ** 2;
  for (const [ax, ay, bx, by] of stroke.pieces) {
    const [dx, dy] = [bx - ax, by - ay];
    const length = dx * dx + dy * dy;
    const along =
      length === 0 ? 0 : Math.min(1, Math.max(0, ((px - ax) * dx + (py - ay) * dy) / length));
    const [ox, oy] = [px - (ax + along * dx), py - (ay + along * dy)];
    if (ox * ox + oy * oy <= reach) return true;
  }
  return false;
}

function draw(side, [red, green, blue]) {
  const scale = FRAME.side / side;
  const rows = [];
  for (let row = 0; row < side; row++) {
    const line = Buffer.alloc(1 + side * 4); // a leading 0: no filter
    for (let column = 0; column < side; column++) {
      // The strokes are drawn one over another, each with its opacity.
      let alpha = 0;
      for (const stroke of STROKES) {
        let hits = 0;
        for (let sy = 0; sy < SAMPLES; sy++) {
          for (let sx = 0; sx < SAMPLES; sx++) {
            const px = FRAME.x + (column + (sx + 0.5) / SAMPLES) * scale;
            const py = FRAME.y + (row + (sy + 0.5) / SAMPLES) * scale;
            if (inside(px, py, stroke)) hits++;
          }
        }
        const cover = (hits / (SAMPLES * SAMPLES)) * stroke.opacity;
        alpha = cover + alpha * (1 - cover);
      }
      line.set([red, green, blue, Math.round(alpha * 255)], 1 + column * 4);
    }
    rows.push(line);
  }
  return png(side, Buffer.concat(rows));
}

function chunk(type, data) {
  const length = Buffer.alloc(4);
  length.writeUInt32BE(data.length);
  const body = Buffer.concat([Buffer.from(type, "ascii"), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body));
  return Buffer.concat([length, body, crc]);
}

function png(side, pixels) {
  const header = Buffer.alloc(13);
  header.writeUInt32BE(side, 0);
  header.writeUInt32BE(side, 4);
  header.set([8, 6, 0, 0, 0], 8); // 8 bits, RGBA, deflate, no filter method, no interlace
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk("IHDR", header),
    chunk("IDAT", deflateSync(pixels, { level: 9 })),
    chunk("IEND", Buffer.alloc(0)),
  ]);
}

let written = 0;
for (const [theme, colour] of Object.entries(COLOURS)) {
  for (const side of SIDES) {
    writeFileSync(
      new URL(`../src/assets/icon-${side}-${theme}.png`, import.meta.url),
      draw(side, colour),
    );
    written++;
  }
}
console.log(`wrote ${written} icons to src/assets`);
