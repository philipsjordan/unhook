// An ASCII fishing hook. Every character cell samples a shaded 3D-ish tube (the hook's wire), so the hook can
// swing for real: each frame the cells are recomputed for a new angle, and the shading moves over the metal.
// Lit from the upper right: as it swings left it sinks into shadow. Used at build time (first frame, no JS needed)
// and in the browser (the animation). Pure: no DOM.

export const COLS = 108; // wide enough that the swing never reaches the edges (same cell size as before)
export const ROWS = 61;

// World units. The hook: eye ring, shank, round bend, point with a barb, all a round wire.
const R = 21; // wire radius
const EYE = { x: 400, y: 178, r: 30, t: 10 };
const SHANK = { x: 400, y0: 210, y1: 600 };
const BEND = { cx: 268, cy: 600, r: 132 };
const POINT = { x: 136, y0: 600, y1: 470 };
const TIP = { x: 136, y0: 470, y1: 382 }; // tapers to nothing
const BARB = { x0: 138, y0: 458, x1: 184, y1: 534 }; // tapers from 11 to 0
const PIVOT = { x: 400, y: -700 };
// what part of the world the character grid shows
const VIEW = { x0: -140, y0: -40, x1: 690, y1: 800 };

// darkest to brightest; on a dark page denser characters read brighter
// an even ramp: neighbouring steps look alike, so cells don't flicker between very different glyphs as it moves
const RAMP = ' .:-=+*#%@';

type Hit = { d: number; r: number; nx: number; ny: number } | null;

function seg(px: number, py: number, ax: number, ay: number, bx: number, by: number) {
  const dx = bx - ax, dy = by - ay;
  const t = Math.max(0, Math.min(1, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)));
  const cx = ax + dx * t, cy = ay + dy * t;
  return { d: Math.hypot(px - cx, py - cy), cx, cy, t };
}

/** Nearest bit of wire: distance from its centre line, its radius there, and the direction outwards. */
function hit(px: number, py: number): Hit {
  let best: Hit = null;
  const take = (d: number, r: number, cx: number, cy: number) => {
    if (d < r && (!best || d / r < best.d / best.r)) {
      const len = d || 1;
      best = { d, r, nx: (px - cx) / len, ny: (py - cy) / len };
    }
  };
  // eye ring
  {
    const dx = px - EYE.x, dy = py - EYE.y, len = Math.hypot(dx, dy) || 1;
    const cx = EYE.x + (dx / len) * EYE.r, cy = EYE.y + (dy / len) * EYE.r;
    take(Math.abs(len - EYE.r), EYE.t, cx, cy);
  }
  // shank
  { const s = seg(px, py, SHANK.x, SHANK.y0, SHANK.x, SHANK.y1); take(s.d, R, s.cx, s.cy); }
  // bend: the lower half of a circle
  if (py >= BEND.cy - 2) {
    const dx = px - BEND.cx, dy = py - BEND.cy, len = Math.hypot(dx, dy) || 1;
    const cx = BEND.cx + (dx / len) * BEND.r, cy = BEND.cy + (dy / len) * BEND.r;
    take(Math.abs(len - BEND.r), R, cx, cy);
  }
  // point, tip (tapering), barb (tapering)
  { const s = seg(px, py, POINT.x, POINT.y0, POINT.x, POINT.y1); take(s.d, R, s.cx, s.cy); }
  { const s = seg(px, py, TIP.x, TIP.y0, TIP.x, TIP.y1); take(s.d, R * (1 - s.t) + 0.5, s.cx, s.cy); }
  { const s = seg(px, py, BARB.x0, BARB.y0, BARB.x1, BARB.y1); take(s.d, 11 * (1 - s.t) + 0.5, s.cx, s.cy); }
  return best;
}

/** One frame: the hook swung by `angle` radians, as ROWS lines of COLS characters. */
export function frame(angle: number): string {
  const cos = Math.cos(-angle), sin = Math.sin(-angle);
  const cw = (VIEW.x1 - VIEW.x0) / COLS, ch = (VIEW.y1 - VIEW.y0) / ROWS;
  // light from the upper right, a little in front; turned with the swing so the glints slide over the metal
  const L = { x: 0.55, y: -0.5, z: 0.67 };
  const lines: string[] = [];
  for (let row = 0; row < ROWS; row++) {
    let line = '';
    for (let col = 0; col < COLS; col++) {
      const wx = VIEW.x0 + (col + 0.5) * cw, wy = VIEW.y0 + (row + 0.5) * ch;
      // into the hook's own (unswung) coordinates
      const rx = wx - PIVOT.x, ry = wy - PIVOT.y;
      const hx = PIVOT.x + rx * cos - ry * sin, hy = PIVOT.y + rx * sin + ry * cos;
      // the line it hangs from
      if (Math.abs(hx - EYE.x) < cw * 0.45 && hy < EYE.y - EYE.r - EYE.t + 4) {
        const fade = Math.max(0, Math.min(1, (hy - VIEW.y0) / 260));
        line += fade > 0.15 ? (row % 2 ? '|' : ':') : ' ';
        continue;
      }
      const h = hit(hx, hy);
      if (!h) { line += ' '; continue; }
      // a round wire: the surface faces you in the middle and turns away at the edges
      const q = h.d / h.r;
      const nz = Math.sqrt(Math.max(0, 1 - q * q));
      // the outward direction in screen space (undo the swing)
      const nx = (h.nx * cos + h.ny * sin) * q, ny = (-h.nx * sin + h.ny * cos) * q;
      const diffuse = Math.max(0, nx * L.x + ny * L.y + nz * L.z);
      const spec = Math.pow(Math.max(0, 2 * diffuse * nz - L.z), 18); // a hard glint, like polished metal
      const rim = Math.pow(1 - nz, 3) * 0.35; // a little reflected light at the edges
      // light from above: the hook darkens towards the bend (the CSS gradient over it does the rest)
      const light = Math.max(0.45, Math.min(1, 1.15 - (hy - 150) / 900));
      const b = Math.min(1, (0.14 + 0.55 * diffuse + 0.9 * spec + rim) * light);
      line += RAMP[Math.max(1, Math.round(b * (RAMP.length - 1)))];
    }
    lines.push(line); // full width, so the block's centre is the view's centre
  }
  return lines.join('\n');
}

/** The swing: a slow pendulum, in radians, `t` in seconds. */
export const swing = (t: number) => 0.14 * Math.sin((t * 2 * Math.PI) / 7.5);
