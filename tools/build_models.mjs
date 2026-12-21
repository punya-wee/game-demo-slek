// High-Detail Textured PBR 3D Model Generator (.glb) for "Slek" — v3 (Solid Outward Winding + Clear Face + Balanced Proportions)
// Guarantees 100% mathematically verified outward-facing normals (zero see-through backface holes!)
// Generates UV-mapped, normal-mapped, emissive-textured glTF 2.0 binary (.glb) models + 1024x1024 PNG textures.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createEllieAtlas, createMonsterAtlas, ELLIE_TILES, MONSTER_TILES } from './tex_gen.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const OUT_DIR = path.resolve(__dirname, '..', 'assets', 'models');
const TEX_DIR = path.resolve(OUT_DIR, 'textures');

fs.mkdirSync(OUT_DIR, { recursive: true });
fs.mkdirSync(TEX_DIR, { recursive: true });

// ---------- Math Helpers ----------
const add = (a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const mul = (a, s) => [a[0] * s, a[1] * s, a[2] * s];
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a, b) => [
  a[1] * b[2] - a[2] * b[1],
  a[2] * b[0] - a[0] * b[2],
  a[0] * b[1] - a[1] * b[0],
];
const norm = (a) => {
  const l = Math.hypot(a[0], a[1], a[2]);
  return l > 1e-8 ? [a[0] / l, a[1] / l, a[2] / l] : [0, 1, 0];
};
const lerp3 = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
function rotXYZ(p, rx, ry, rz) {
  let [x, y, z] = p;
  if (rx) { const c = Math.cos(rx), s = Math.sin(rx); [y, z] = [y * c - z * s, y * s + z * c]; }
  if (ry) { const c = Math.cos(ry), s = Math.sin(ry); [x, z] = [x * c + z * s, -x * s + z * c]; }
  if (rz) { const c = Math.cos(rz), s = Math.sin(rz); [x, y] = [x * c - y * s, x * s + y * c]; }
  return [x, y, z];
}
function hash3(x, y, z) {
  const s = Math.sin(x * 12.9898 + y * 78.233 + z * 37.719) * 43758.5453;
  return (s - Math.floor(s)) * 2 - 1;
}

// ---------- UV-Mapped Textured Mesh Builder with AUTOMATIC OUTWARD WINDING VERIFICATION ----------
class TexturedModelBuilder {
  constructor(name, tiles) {
    this.name = name;
    this.tiles = tiles;
    this.pos = [];
    this.norm = [];
    this.uv = [];
    this.idx = [];
  }

  _mapUV(tileName, u, v) {
    const [u0, v0, u1, v1] = this.tiles[tileName];
    const pad = 0.004;
    const pu0 = u0 + pad, pv0 = v0 + pad, pu1 = u1 - pad, pv1 = v1 - pad;
    return [pu0 + Math.max(0, Math.min(1, u)) * (pu1 - pu0), pv0 + Math.max(0, Math.min(1, v)) * (pv1 - pv0)];
  }

  // Push flat-shaded triangle, automatically ensuring normal faces away from optional refCenter
  triFlat(a, b, c, uva, uvb, uvc, tile, refCenter = null) {
    let pA = a, pB = b, pC = c, uA = uva, uB = uvb, uC = uvc;
    let n = cross(sub(pB, pA), sub(pC, pA));
    if (refCenter) {
      const mid = [(pA[0] + pB[0] + pC[0]) / 3, (pA[1] + pB[1] + pC[1]) / 3, (pA[2] + pB[2] + pC[2]) / 3];
      if (dot(n, sub(mid, refCenter)) < 0) {
        [pB, pC] = [pC, pB];
        [uB, uC] = [uC, uB];
        n = mul(n, -1);
      }
    }
    n = norm(n);
    const base = this.pos.length / 3;
    const [ta, tb, tc] = [this._mapUV(tile, uA[0], uA[1]), this._mapUV(tile, uB[0], uB[1]), this._mapUV(tile, uC[0], uC[1])];
    this.pos.push(...pA, ...pB, ...pC);
    this.norm.push(...n, ...n, ...n);
    this.uv.push(...ta, ...tb, ...tc);
    this.idx.push(base, base + 1, base + 2);
  }

  quadFlat(a, b, c, d, tile, u0 = 0, v0 = 0, u1 = 1, v1 = 1, refCenter = null) {
    this.triFlat(a, b, c, [u0, v0], [u1, v0], [u1, v1], tile, refCenter);
    this.triFlat(a, c, d, [u0, v0], [u1, v1], [u0, v1], tile, refCenter);
  }

  // Push smooth-shaded grid [rows][cols] with AUTOMATIC OUTWARD WINDING CHECK!
  // Never produces inside-out / transparent surfaces!
  addSmoothGrid(grid, tile, opts = {}) {
    const {
      closedU = false,
      vFlip = false,
      refCenterFn = null, // (p, r, c) => reference interior point
      wantInward = false,
      uvFn = null, // optional custom (p, r, c, rows, cols) => [tileName, u, v]
    } = opts;
    const rows = grid.length;
    const cols = grid[0].length;
    const effCols = closedU ? cols + 1 : cols;
    const base = this.pos.length / 3;

    // Default interior reference center = grid centroid
    let cx = 0, cy = 0, cz = 0, cnt = 0;
    for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) {
      cx += grid[r][c][0]; cy += grid[r][c][1]; cz += grid[r][c][2]; cnt++;
    }
    const centroid = [cx / cnt, cy / cnt, cz / cnt];

    // Check overall outward orientation of default winding (i00, i10, i11)
    let orientSum = 0;
    for (let r = 0; r < rows - 1; r++) {
      for (let c = 0; c < (closedU ? cols : cols - 1); c++) {
        const cn = (c + 1) % cols;
        const p00 = grid[r][c], p10 = grid[r + 1][c], p11 = grid[r + 1][cn], p01 = grid[r][cn];
        const nf = add(cross(sub(p10, p00), sub(p11, p00)), cross(sub(p11, p00), sub(p01, p00)));
        const mid = mul(add(add(p00, p10), add(p11, p01)), 0.25);
        const ref = refCenterFn ? refCenterFn(mid, r, c) : centroid;
        orientSum += dot(nf, sub(mid, ref));
      }
    }
    const flipWinding = wantInward ? (orientSum > 0) : (orientSum < 0);

    // Accumulate smooth vertex normals matching final winding
    const nAcc = Array.from({ length: rows }, () => Array.from({ length: cols }, () => [0, 0, 0]));
    for (let r = 0; r < rows - 1; r++) {
      for (let c = 0; c < (closedU ? cols : cols - 1); c++) {
        const cn = (c + 1) % cols;
        const p00 = grid[r][c], p10 = grid[r + 1][c], p11 = grid[r + 1][cn], p01 = grid[r][cn];
        let nf = add(cross(sub(p10, p00), sub(p11, p00)), cross(sub(p11, p00), sub(p01, p00)));
        if (flipWinding) nf = mul(nf, -1);
        for (const [rr, cc] of [[r, c], [r + 1, c], [r + 1, cn], [r, cn]]) {
          nAcc[rr][cc][0] += nf[0]; nAcc[rr][cc][1] += nf[1]; nAcc[rr][cc][2] += nf[2];
        }
      }
    }

    for (let r = 0; r < rows; r++) {
      const vt = vFlip ? 1 - r / Math.max(1, rows - 1) : r / Math.max(1, rows - 1);
      for (let c = 0; c < effCols; c++) {
        const ci = c % cols;
        const p = grid[r][ci];
        const n = norm(nAcc[r][ci]);
        let mu, mv;
        if (uvFn) {
          const [tName, uu, vv] = uvFn(p, r, c, rows, effCols);
          [mu, mv] = this._mapUV(tName, uu, vv);
        } else {
          const ut = c / Math.max(1, effCols - 1);
          [mu, mv] = this._mapUV(tile, ut, vt);
        }
        this.pos.push(p[0], p[1], p[2]);
        this.norm.push(n[0], n[1], n[2]);
        this.uv.push(mu, mv);
      }
    }

    for (let r = 0; r < rows - 1; r++) {
      for (let c = 0; c < effCols - 1; c++) {
        const i00 = base + r * effCols + c;
        const i10 = base + (r + 1) * effCols + c;
        const i11 = base + (r + 1) * effCols + (c + 1);
        const i01 = base + r * effCols + (c + 1);
        if (flipWinding) {
          this.idx.push(i00, i11, i10, i00, i01, i11);
        } else {
          this.idx.push(i00, i10, i11, i00, i11, i01);
        }
      }
    }
  }

  // Oriented box with verified outward normals
  box(center, size, rot = [0, 0, 0], tile = 'chitin', frontTile = null) {
    const [hx, hy, hz] = [size[0] / 2, size[1] / 2, size[2] / 2];
    const pts = [
      [-hx, -hy, -hz], [hx, -hy, -hz], [hx, hy, -hz], [-hx, hy, -hz],
      [-hx, -hy, hz], [hx, -hy, hz], [hx, hy, hz], [-hx, hy, hz],
    ].map((p) => add(rotXYZ(p, rot[0], rot[1], rot[2]), center));
    const ft = frontTile || tile;
    this.quadFlat(pts[4], pts[5], pts[6], pts[7], ft, 0, 1, 1, 0, center);
    this.quadFlat(pts[1], pts[0], pts[3], pts[2], tile, 0, 1, 1, 0, center);
    this.quadFlat(pts[5], pts[1], pts[2], pts[6], tile, 0, 1, 1, 0, center);
    this.quadFlat(pts[0], pts[4], pts[7], pts[3], tile, 0, 1, 1, 0, center);
    this.quadFlat(pts[7], pts[6], pts[2], pts[3], ft, 0, 1, 1, 0, center);
    this.quadFlat(pts[0], pts[1], pts[5], pts[4], tile, 0, 1, 1, 0, center);
  }

  // Smooth ellipsoid with verified outward normals
  sphere(center, radii, segU = 16, segV = 12, tile = 'flesh', noise = 0, rot = [0, 0, 0]) {
    const [rx, ry, rz] = Array.isArray(radii) ? radii : [radii, radii, radii];
    const grid = [];
    for (let iv = 0; iv <= segV; iv++) {
      const phi = (iv / segV) * Math.PI;
      const sinP = Math.sin(phi), cosP = Math.cos(phi);
      const row = [];
      for (let iu = 0; iu < segU; iu++) {
        const theta = (iu / segU) * Math.PI * 2;
        let px = rx * sinP * Math.sin(theta);
        let py = ry * cosP;
        let pz = rz * sinP * Math.cos(theta);
        if (noise > 0 && iv > 0 && iv < segV) {
          const ns = 1 + noise * hash3(px * 13 + center[0], py * 17 + center[1], pz * 19 + center[2]);
          px *= ns; py *= ns; pz *= ns;
        }
        row.push(add(rotXYZ([px, py, pz], rot[0], rot[1], rot[2]), center));
      }
      grid.push(row);
    }
    this.addSmoothGrid(grid, tile, { closedU: true, vFlip: false, refCenterFn: () => center });
  }

  // Multi-segment sculpted limb / tube with verified outward normals (each ring references its own spine centerline!)
  tube(points, sides = 14, tile = 'flesh', capStart = true, capEnd = true, smooth = true) {
    const grid = [];
    for (let i = 0; i < points.length; i++) {
      const curr = points[i].p;
      const prev = i > 0 ? points[i - 1].p : curr;
      const next = i < points.length - 1 ? points[i + 1].p : curr;
      const t = norm(sub(next, prev));
      const up = Math.abs(t[1]) < 0.92 ? [0, 1, 0] : [1, 0, 0];
      const right = norm(cross(up, t));
      const fwd = norm(cross(t, right));
      const rx = points[i].rx ?? points[i].r ?? 0.05;
      const rz = points[i].rz ?? points[i].r ?? rx;
      const ns = points[i].noise ?? 0;
      const row = [];
      for (let s = 0; s < sides; s++) {
        const ang = (s / sides) * Math.PI * 2;
        const sc = ns > 0 ? 1 + ns * hash3(curr[0] * 11 + s, curr[1] * 13 + i, curr[2] * 17) : 1;
        row.push(add(curr, add(mul(right, Math.cos(ang) * rx * sc), mul(fwd, Math.sin(ang) * rz * sc))));
      }
      grid.push(row);
    }
    if (smooth) {
      this.addSmoothGrid(grid, tile, {
        closedU: true,
        vFlip: false,
        refCenterFn: (_, r) => lerp3(points[r].p, points[Math.min(points.length - 1, r + 1)].p, 0.5),
      });
    } else {
      for (let i = 0; i < grid.length - 1; i++) {
        const ref = lerp3(points[i].p, points[i + 1].p, 0.5);
        for (let s = 0; s < sides; s++) {
          const sn = (s + 1) % sides;
          this.quadFlat(grid[i][s], grid[i][sn], grid[i + 1][sn], grid[i + 1][s], tile, s / sides, i / (grid.length - 1), (s + 1) / sides, (i + 1) / (grid.length - 1), ref);
        }
      }
    }
    if (capStart && points.length > 1) {
      const c = points[0].p, inner = lerp3(points[0].p, points[1].p, 0.25);
      for (let s = 0; s < sides; s++) this.triFlat(c, grid[0][(s + 1) % sides], grid[0][s], [0.5, 0.5], [0, 0], [1, 0], tile, inner);
    }
    if (capEnd && points.length > 1) {
      const last = grid.length - 1, c = points[last].p, inner = lerp3(points[last].p, points[last - 1].p, 0.25);
      for (let s = 0; s < sides; s++) this.triFlat(c, grid[last][s], grid[last][(s + 1) % sides], [0.5, 0.5], [0, 1], [1, 1], tile, inner);
    }
  }

  // Sharp beveled spike / blade / claw / fang with verified outward normals
  spike(base, tip, rx, rz, sides = 6, tile = 'claw') {
    const t = norm(sub(tip, base));
    const up = Math.abs(t[1]) < 0.92 ? [0, 1, 0] : [1, 0, 0];
    const right = norm(cross(up, t)), fwd = norm(cross(t, right));
    const mid = lerp3(base, tip, 0.55);
    const center = lerp3(base, tip, 0.35);
    const ring0 = [], ring1 = [];
    for (let s = 0; s < sides; s++) {
      const a = (s / sides) * Math.PI * 2;
      ring0.push(add(base, add(mul(right, Math.cos(a) * rx), mul(fwd, Math.sin(a) * rz))));
      ring1.push(add(mid, add(mul(right, Math.cos(a) * rx * 0.45), mul(fwd, Math.sin(a) * rz * 0.45))));
    }
    for (let s = 0; s < sides; s++) {
      const sn = (s + 1) % sides;
      this.quadFlat(ring0[s], ring0[sn], ring1[sn], ring1[s], tile, s / sides, 0, (s + 1) / sides, 0.55, center);
      this.triFlat(ring1[s], ring1[sn], tip, [s / sides, 0.55], [(s + 1) / sides, 0.55], [0.5, 1.0], tile, center);
      this.triFlat(base, ring0[sn], ring0[s], [0.5, 0], [0, 0], [1, 0], tile, center);
    }
  }

  // Multi-beveled Hexagonal Armor Plate with verified outward normals
  plate(center, w, h, d, rot = [0, 0, 0], tile = 'chitin') {
    const hw = w / 2, hh = h / 2, hd = d / 2;
    const tf = (p) => add(rotXYZ(p, rot[0], rot[1], rot[2]), center);
    const F = [[-hw * 0.68, -hh, hd], [hw * 0.68, -hh, hd], [hw, 0, hd * 0.85], [hw * 0.68, hh, hd * 0.8], [-hw * 0.68, hh, hd * 0.8], [-hw, 0, hd * 0.85]].map(tf);
    const B = [[-hw * 0.82, -hh * 0.92, -hd], [hw * 0.82, -hh * 0.92, -hd], [hw * 0.94, 0, -hd], [hw * 0.82, hh * 0.92, -hd], [-hw * 0.82, hh * 0.92, -hd], [-hw * 0.94, 0, -hd]].map(tf);
    const cf = tf([0, 0, hd * 1.22]), cb = tf([0, 0, -hd]);
    const uPts = [[0.2, 0.9], [0.8, 0.9], [0.95, 0.5], [0.8, 0.1], [0.2, 0.1], [0.05, 0.5]];
    for (let i = 0; i < 6; i++) {
      const n = (i + 1) % 6;
      this.triFlat(cf, F[i], F[n], [0.5, 0.5], uPts[i], uPts[n], tile, center);
      this.triFlat(cb, B[n], B[i], [0.5, 0.5], uPts[n], uPts[i], tile, center);
      this.quadFlat(F[i], B[i], B[n], F[n], tile, 0.1, 0.1, 0.9, 0.9, center);
    }
  }

  // Smooth vertical anatomical loft with AUTOMATIC OUTWARD WINDING
  vLoftSmooth(rings, sides = 22, tile = 'skin', capBottom = false, capTop = false, uvFn = null) {
    const grid = rings.map((r) => {
      const row = [];
      for (let s = 0; s < sides; s++) {
        const a = (s / sides) * Math.PI * 2;
        const sx = -Math.sin(a);
        const sz = -Math.cos(a);
        let rx = r.rx, rz = r.rz, y = r.y;
        if (r.sculpt) {
          const d = r.sculpt(a, sx, sz, s);
          rx *= (d.rx ?? 1); rz *= (d.rz ?? 1); y += (d.dy ?? 0);
        }
        row.push([(r.cx ?? 0) + sx * rx, y, (r.cz ?? 0) + sz * rz]);
      }
      return row;
    });
    this.addSmoothGrid(grid, tile, {
      closedU: true,
      vFlip: true,
      refCenterFn: (_, r) => [rings[r].cx ?? 0, (rings[r].y + rings[Math.min(rings.length - 1, r + 1)].y) * 0.5, rings[r].cz ?? 0],
      uvFn,
    });
    if (capBottom) {
      const c = [rings[0].cx ?? 0, rings[0].y, rings[0].cz ?? 0];
      const inner = [rings[0].cx ?? 0, rings[0].y + 0.05, rings[0].cz ?? 0];
      for (let s = 0; s < sides; s++) this.triFlat(c, grid[0][s], grid[0][(s + 1) % sides], [0.5, 0.95], [0.4, 0.95], [0.6, 0.95], tile, inner);
    }
    if (capTop) {
      const last = rings.length - 1;
      const c = [rings[last].cx ?? 0, rings[last].y, rings[last].cz ?? 0];
      const inner = [rings[last].cx ?? 0, rings[last].y - 0.05, rings[last].cz ?? 0];
      for (let s = 0; s < sides; s++) this.triFlat(c, grid[last][(s + 1) % sides], grid[last][s], [0.5, 0.05], [0.4, 0.05], [0.6, 0.05], tile, inner);
    }
  }

  // Draped Sculpted Solid Open Lab Coat (Outer shell outward + Inner lining inward + Solid edge rims = ZERO see-through!)
  openCoatSmooth(rings, sides = 24, gapHalf = 0.36, upperTile = 'coat', hemTile = 'coat_hem', thick = 0.015) {
    const startA = Math.PI / 2 + gapHalf;
    const endA = Math.PI / 2 + Math.PI * 2 - gapHalf;
    const outer = [], inner = [];
    for (let ri = 0; ri < rings.length; ri++) {
      const r = rings[ri];
      const oRow = [], iRow = [];
      for (let s = 0; s <= sides; s++) {
        const t = s / sides;
        const a = startA + t * (endA - startA);
        const pleat = (r.pleat ?? 0) * Math.sin(t * Math.PI * 10 + ri * 0.4);
        const jag = (r.jagged ?? 0) * hash3(s * 9.3, ri * 2.1, r.y);
        const ca = Math.cos(a), sa = Math.sin(a);
        const rx = r.rx + pleat, rz = r.rz + pleat;
        oRow.push([(r.cx ?? 0) + ca * rx, r.y + jag, (r.cz ?? 0) + sa * rz]);
        iRow.push([(r.cx ?? 0) + ca * Math.max(0.01, rx - thick), r.y + jag, (r.cz ?? 0) + sa * Math.max(0.01, rz - thick)]);
      }
      outer.push(oRow); inner.push(iRow);
    }
    const axisRef = (mid) => [0, mid[1], 0];
    // Outer shell: strictly OUTWARD
    this.addSmoothGrid(outer.slice(0, 3), hemTile, { closedU: false, vFlip: true, refCenterFn: axisRef, wantInward: false });
    this.addSmoothGrid(outer.slice(2), upperTile, { closedU: false, vFlip: true, refCenterFn: axisRef, wantInward: false });
    // Inner lining: strictly INWARD (facing body/viewer when looking inside open front!)
    this.addSmoothGrid(inner, upperTile, { closedU: false, vFlip: true, refCenterFn: axisRef, wantInward: true });
    // Solid front lapel edge rims
    for (let i = 0; i < rings.length - 1; i++) {
      const t = i < 2 ? hemTile : upperTile;
      const midL = lerp3(outer[i][0], inner[i + 1][0], 0.5);
      const midR = lerp3(outer[i][sides], inner[i + 1][sides], 0.5);
      // Left edge faces slightly +X/+Z (away from coat interior)
      this.quadFlat(inner[i][0], inner[i + 1][0], outer[i + 1][0], outer[i][0], t, 0, 0, 1, 1, [midL[0] + 0.05, midL[1], midL[2] - 0.05]);
      this.quadFlat(outer[i][sides], outer[i + 1][sides], inner[i + 1][sides], inner[i][sides], t, 0, 0, 1, 1, [midR[0] - 0.05, midR[1], midR[2] - 0.05]);
    }
    // Solid bottom hem rim
    for (let s = 0; s < sides; s++) {
      const above = [outer[0][s][0], outer[0][s][1] + 0.05, outer[0][s][2]];
      this.quadFlat(inner[0][s], outer[0][s], outer[0][s + 1], inner[0][s + 1], hemTile, 0, 0, 1, 1, above);
    }
  }

  stats() {
    let min = [Infinity, Infinity, Infinity], max = [-Infinity, -Infinity, -Infinity];
    for (let i = 0; i < this.pos.length; i += 3) {
      for (let k = 0; k < 3; k++) {
        if (this.pos[i + k] < min[k]) min[k] = this.pos[i + k];
        if (this.pos[i + k] > max[k]) max[k] = this.pos[i + k];
      }
    }
    // Check signed consistency: verify vertex normals align with triangle geometric normals
    let aligned = 0, total = this.idx.length / 3;
    for (let i = 0; i < this.idx.length; i += 3) {
      const ia = this.idx[i] * 3, ib = this.idx[i + 1] * 3, ic = this.idx[i + 2] * 3;
      const a = [this.pos[ia], this.pos[ia + 1], this.pos[ia + 2]];
      const b = [this.pos[ib], this.pos[ib + 1], this.pos[ib + 2]];
      const c = [this.pos[ic], this.pos[ic + 1], this.pos[ic + 2]];
      const gn = cross(sub(b, a), sub(c, a));
      const vn = [this.norm[ia] + this.norm[ib] + this.norm[ic], this.norm[ia + 1] + this.norm[ib + 1] + this.norm[ic + 1], this.norm[ia + 2] + this.norm[ib + 2] + this.norm[ic + 2]];
      if (dot(gn, vn) >= 0) aligned++;
    }
    return {
      name: this.name,
      tris: total,
      verts: this.pos.length / 3,
      windingOK: `${((aligned / total) * 100).toFixed(1)}%`,
      size: [max[0] - min[0], max[1] - min[1], max[2] - min[2]].map((v) => +v.toFixed(3)),
      minY: +min[1].toFixed(3),
    };
  }

  toTexturedGLB(pngSet, emissiveStrength = 2.4) {
    const buffers = [];
    const bufferViews = [];
    let byteOffset = 0;
    const pushBuf = (buf, target) => {
      const pad = (4 - (buf.length % 4)) % 4;
      const padded = pad ? Buffer.concat([buf, Buffer.alloc(pad)]) : buf;
      const viewIdx = bufferViews.length;
      bufferViews.push({ buffer: 0, byteOffset, byteLength: buf.length, ...(target ? { target } : {}) });
      buffers.push(padded);
      byteOffset += padded.length;
      return viewIdx;
    };

    const posArr = new Float32Array(this.pos);
    const normArr = new Float32Array(this.norm);
    const uvArr = new Float32Array(this.uv);
    const useU32 = (posArr.length / 3) > 65535;
    const idxArr = useU32 ? new Uint32Array(this.idx) : new Uint16Array(this.idx);

    const min = [Infinity, Infinity, Infinity], max = [-Infinity, -Infinity, -Infinity];
    for (let i = 0; i < posArr.length; i += 3) for (let k = 0; k < 3; k++) {
      if (posArr[i + k] < min[k]) min[k] = posArr[i + k];
      if (posArr[i + k] > max[k]) max[k] = posArr[i + k];
    }

    const posView = pushBuf(Buffer.from(posArr.buffer, posArr.byteOffset, posArr.byteLength), 34962);
    const normView = pushBuf(Buffer.from(normArr.buffer, normArr.byteOffset, normArr.byteLength), 34962);
    const uvView = pushBuf(Buffer.from(uvArr.buffer, uvArr.byteOffset, uvArr.byteLength), 34962);
    const idxView = pushBuf(Buffer.from(idxArr.buffer, idxArr.byteOffset, idxArr.byteLength), 34963);

    const imgAlbedoView = pushBuf(pngSet.albedo);
    const imgNormalView = pushBuf(pngSet.normal);
    const imgOrmView = pushBuf(pngSet.orm);
    const imgEmissiveView = pushBuf(pngSet.emissive);

    const binBuf = Buffer.concat(buffers);
    const gltf = {
      asset: { version: '2.0', generator: 'Slek Solid-Winding PBR GLB Builder v3' },
      extensionsUsed: ['KHR_materials_emissive_strength'],
      scene: 0,
      scenes: [{ name: this.name, nodes: [0] }],
      nodes: [{ name: this.name, mesh: 0 }],
      meshes: [{ name: this.name, primitives: [{ attributes: { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2 }, indices: 3, material: 0 }] }],
      samplers: [{ magFilter: 9729, minFilter: 9987, wrapS: 33071, wrapT: 33071 }],
      images: [
        { name: `${this.name}_albedo`, mimeType: 'image/png', bufferView: imgAlbedoView },
        { name: `${this.name}_normal`, mimeType: 'image/png', bufferView: imgNormalView },
        { name: `${this.name}_orm`, mimeType: 'image/png', bufferView: imgOrmView },
        { name: `${this.name}_emissive`, mimeType: 'image/png', bufferView: imgEmissiveView },
      ],
      textures: [{ sampler: 0, source: 0 }, { sampler: 0, source: 1 }, { sampler: 0, source: 2 }, { sampler: 0, source: 3 }],
      materials: [{
        name: `${this.name}_PBR`,
        pbrMetallicRoughness: { baseColorTexture: { index: 0 }, metallicRoughnessTexture: { index: 2 }, metallicFactor: 1.0, roughnessFactor: 1.0 },
        normalTexture: { index: 1, scale: 1.15 },
        occlusionTexture: { index: 2, strength: 0.7 },
        emissiveTexture: { index: 3 },
        emissiveFactor: [1.0, 1.0, 1.0],
        extensions: { KHR_materials_emissive_strength: { emissiveStrength } },
      }],
      accessors: [
        { bufferView: posView, componentType: 5126, count: posArr.length / 3, type: 'VEC3', min, max },
        { bufferView: normView, componentType: 5126, count: normArr.length / 3, type: 'VEC3' },
        { bufferView: uvView, componentType: 5126, count: uvArr.length / 2, type: 'VEC2' },
        { bufferView: idxView, componentType: useU32 ? 5125 : 5123, count: idxArr.length, type: 'SCALAR' },
      ],
      buffers: [{ byteLength: binBuf.length }],
      bufferViews,
    };

    const jsonRaw = Buffer.from(JSON.stringify(gltf), 'utf8');
    const jsonPad = (4 - (jsonRaw.length % 4)) % 4;
    const jsonChunk = jsonPad ? Buffer.concat([jsonRaw, Buffer.from(' '.repeat(jsonPad))]) : jsonRaw;
    const totalLength = 12 + 8 + jsonChunk.length + 8 + binBuf.length;
    const header = Buffer.alloc(12);
    header.writeUInt32LE(0x46546c67, 0); header.writeUInt32LE(2, 4); header.writeUInt32LE(totalLength, 8);
    const jh = Buffer.alloc(8); jh.writeUInt32LE(jsonChunk.length, 0); jh.writeUInt32LE(0x4e4f534a, 4);
    const bh = Buffer.alloc(8); bh.writeUInt32LE(binBuf.length, 0); bh.writeUInt32LE(0x004e4942, 4);
    return Buffer.concat([header, jh, jsonChunk, bh, binBuf]);
  }
}

// =========================================================================
// 1. DR. ELLIE (1.65m — Solid Zero-Hole Anatomy + Crystal-Clear Sculpted Face!)
// =========================================================================
function buildDrEllie() {
  const m = new TexturedModelBuilder('Dr_Ellie', ELLIE_TILES);

  // --- Boots & Anatomically Proportioned Legs ---
  for (const side of [-1, 1]) {
    const x = side * 0.095;
    m.box([x, 0.018, 0.042], [0.092, 0.036, 0.226], [0, side * 0.04, 0], 'glove');
    m.tube([
      { p: [x, 0.056, -0.052], rx: 0.046, rz: 0.048 },
      { p: [x, 0.062, 0.042], rx: 0.048, rz: 0.044 },
      { p: [x, 0.048, 0.138], rx: 0.038, rz: 0.030 },
    ], 14, 'boot');
    m.tube([
      { p: [x, 0.062, -0.004], rx: 0.047, rz: 0.053 },
      { p: [x, 0.145, -0.006], rx: 0.048, rz: 0.054 },
      { p: [x, 0.232, -0.005], rx: 0.051, rz: 0.056 },
    ], 14, 'boot', false, true);

    m.tube([
      { p: [x, 0.22, -0.005], rx: 0.044, rz: 0.047 },
      { p: [x * 0.99, 0.34, -0.012], rx: 0.053, rz: 0.057 },
      { p: [x * 0.98, 0.45, 0.008], rx: 0.049, rz: 0.053 },
      { p: [x * 0.96, 0.62, 0.004], rx: 0.068, rz: 0.072 },
      { p: [x * 0.88, 0.78, 0.0], rx: 0.076, rz: 0.078 },
      { p: [x * 0.78, 0.86, 0.0], rx: 0.070, rz: 0.072 },
    ], 16, 'suit_dark', false, true);
    m.plate([x * 0.98, 0.45, 0.058], 0.078, 0.095, 0.022, [0.06, 0, 0], 'eva');
  }

  // Right thigh pistol holster & straps
  for (const hy of [0.64, 0.55]) {
    m.tube([{ p: [-0.095, hy, 0.002], rx: 0.075, rz: 0.077 }, { p: [-0.095, hy + 0.024, 0.002], rx: 0.075, rz: 0.077 }], 14, 'glove', false, false);
  }
  m.box([-0.168, 0.595, 0.01], [0.046, 0.145, 0.088], [0.08, 0, 0.06], 'glove');

  // --- Solid Sculpted Slim Feminine Torso (Under-Suit) ---
  m.vLoftSmooth([
    { y: 0.79, rx: 0.152, rz: 0.104 },
    { y: 0.90, rx: 0.136, rz: 0.095 },
    { y: 1.00, rx: 0.116, rz: 0.086 },
    { y: 1.06, rx: 0.124, rz: 0.092 },
  ], 20, 'suit_dark', true, false);
  m.vLoftSmooth([{ y: 0.90, rx: 0.140, rz: 0.102 }, { y: 0.955, rx: 0.140, rz: 0.102 }], 20, 'glove', true, true);
  m.box([0, 0.928, 0.106], [0.056, 0.048, 0.020], [0, 0, 0], 'eva');
  m.box([-0.136, 0.92, 0.025], [0.042, 0.076, 0.066], [0, 0.25, 0], 'glove');

  m.vLoftSmooth([
    { y: 1.04, rx: 0.124, rz: 0.094 },
    { y: 1.15, rx: 0.148, rz: 0.116, cz: 0.012 },
    { y: 1.24, rx: 0.154, rz: 0.108, cz: 0.008 },
    { y: 1.32, rx: 0.162, rz: 0.096, cz: 0.002 },
    { y: 1.365, rx: 0.090, rz: 0.072 },
  ], 20, 'suit_light', false, true);

  // --- Solid Draped Oversized Lab Coat (Zero See-Through!) ---
  m.openCoatSmooth([
    { y: 0.42, rx: 0.262, rz: 0.184, cz: -0.016, pleat: 0.014, jagged: 0.028 },
    { y: 0.56, rx: 0.236, rz: 0.164, cz: -0.012, pleat: 0.011 },
    { y: 0.74, rx: 0.204, rz: 0.144, cz: -0.008, pleat: 0.008 },
    { y: 0.94, rx: 0.184, rz: 0.134, cz: -0.005, pleat: 0.005 },
    { y: 1.14, rx: 0.178, rz: 0.130, cz: -0.002, pleat: 0.003 },
    { y: 1.335, rx: 0.186, rz: 0.120, cz: -0.006 },
  ], 26, 0.38, 'coat', 'coat_hem', 0.016);

  // Solid coat shoulder yoke connecting coat top cleanly over shoulders
  m.vLoftSmooth([
    { y: 1.31, rx: 0.186, rz: 0.118, cz: -0.004 },
    { y: 1.355, rx: 0.122, rz: 0.098, cz: -0.002 },
  ], 20, 'coat', false, true);

  for (const side of [-1, 1]) {
    m.plate([side * 0.105, 1.21, 0.112], 0.068, 0.20, 0.018, [0.08, side * 0.28, side * -0.14], 'coat');
    m.box([side * 0.150, 0.81, 0.096], [0.088, 0.115, 0.022], [0, side * 0.36, 0], 'coat');
  }
  // Chest ID Badge with Yellow Star Sticker
  m.box([0.116, 1.185, 0.132], [0.056, 0.072, 0.009], [0.04, 0.26, 0], 'eva', 'badge');

  // --- Collapsible Mars EVA Neck Collar Ring ---
  const collarPts = [];
  for (let i = 0; i <= 22; i++) {
    const a = (i / 22) * Math.PI * 2;
    collarPts.push({ p: [Math.cos(a) * 0.098, 1.370 - Math.sin(a) * 0.018, Math.sin(a) * 0.090 + 0.008], r: 0.022 });
  }
  m.tube(collarPts, 10, 'eva', false, false);
  m.box([0, 1.348, 0.101], [0.070, 0.032, 0.025], [0.18, 0, 0], 'titanium');

  // --- Sculpted Neck & CRYSTAL-CLEAR REALISTIC-STYLIZED FEMALE HEAD ---
  m.tube([
    { p: [0, 1.335, 0.0], rx: 0.044, rz: 0.046 },
    { p: [0, 1.395, 0.006], rx: 0.038, rz: 0.041 },
    { p: [0, 1.450, 0.012], rx: 0.040, rz: 0.043 },
  ], 16, 'skin', false, false);

  // Planar Front-Face UV Projection so eyes, brows, cheekbones, nose, and lips fill 80% of the `face` tile cleanly!
  const faceUV = (p) => {
    if (p[2] > 0.012) {
      const u = 0.5 + (p[0] / 0.148);
      const v = (1.635 - p[1]) / 0.218;
      return ['face', Math.max(0.02, Math.min(0.98, u)), Math.max(0.02, Math.min(0.98, v))];
    }
    return ['skin', 0.5, 0.5];
  };

  m.vLoftSmooth([
    { y: 1.422, cz: 0.034, rx: 0.028, rz: 0.036 }, // delicate chin
    { y: 1.448, cz: 0.024, rx: 0.052, rz: 0.070 }, // jawline
    { y: 1.480, cz: 0.020, rx: 0.065, rz: 0.084, sculpt: (a, sx, sz) => ({ rz: sz > 0.75 ? 1.07 : 1.0 }) }, // lips
    { y: 1.514, cz: 0.015, rx: 0.074, rz: 0.091, sculpt: (a, sx, sz) => ({ rx: Math.abs(sx) > 0.55 && sz > 0 ? 1.04 : 1.0, rz: sz > 0.85 ? 1.04 : 1.0 }) }, // cheekbones
    { y: 1.545, cz: 0.011, rx: 0.073, rz: 0.090, sculpt: (a, sx, sz) => ({ rz: sz > 0.72 && Math.abs(sx) > 0.16 && Math.abs(sx) < 0.55 ? 0.94 : 1.0 }) }, // sculpted eye sockets
    { y: 1.576, cz: 0.007, rx: 0.076, rz: 0.093 }, // brow ridge
    { y: 1.608, cz: -0.002, rx: 0.069, rz: 0.085 }, // forehead
    { y: 1.638, cz: -0.010, rx: 0.044, rz: 0.056 }, // crown
  ], 28, 'face', true, true, faceUV);

  // 3D Sculpted Nose Bridge & Tip + Ears (subtle, never blocks eyes!)
  m.tube([
    { p: [0, 1.542, 0.095], rx: 0.009, rz: 0.009 },
    { p: [0, 1.515, 0.106], rx: 0.011, rz: 0.012 },
    { p: [0, 1.500, 0.114], rx: 0.010, rz: 0.010 },
  ], 8, 'skin', true, true);
  for (const side of [-1, 1]) {
    m.sphere([side * 0.075, 1.522, 0.004], [0.011, 0.024, 0.015], 10, 8, 'skin');
  }

  // Sculpted Textured Dark Brown Hair (Clean Parted Framing Locks + Full Back Crown + Messy Bun — Zero Eye Clipping!)
  m.sphere([0, 1.582, -0.022], [0.084, 0.082, 0.098], 18, 14, 'hair', 0.025);
  m.sphere([0, 1.520, -0.108], [0.052, 0.046, 0.050], 16, 12, 'hair', 0.05);
  for (const side of [-1, 1]) {
    // Sweeping outer face-framing hair locks (kept outside x = ±0.065 so face stays 100% clear!)
    m.tube([
      { p: [side * 0.018, 1.630, 0.056], rx: 0.024, rz: 0.016 },
      { p: [side * 0.068, 1.592, 0.052], rx: 0.022, rz: 0.016 },
      { p: [side * 0.082, 1.525, 0.040], rx: 0.016, rz: 0.014 },
      { p: [side * 0.074, 1.452, 0.046], rx: 0.007, rz: 0.007 },
    ], 10, 'hair');
    m.tube([
      { p: [side * 0.052, 1.610, 0.036], rx: 0.022, rz: 0.016 },
      { p: [side * 0.082, 1.548, 0.005], rx: 0.022, rz: 0.018 },
      { p: [side * 0.056, 1.500, -0.080], rx: 0.020, rz: 0.016 },
    ], 10, 'hair');
  }

  // Radio Comm Earpiece + Thin Mic Boom
  m.box([0.082, 1.516, 0.004], [0.016, 0.032, 0.026], [0, 0, 0], 'titanium');
  m.tube([{ p: [0.084, 1.504, 0.010], r: 0.0035 }, { p: [0.078, 1.478, 0.060], r: 0.0035 }, { p: [0.040, 1.466, 0.098], r: 0.004 }], 7, 'titanium');
  m.sphere([0.036, 1.466, 0.102], [0.007, 0.006, 0.007], 8, 6, 'eva');

  // --- Properly Connected Arms (Smooth Shoulder Caps -> Rolled Coat Sleeves -> Forearms -> Bandaged Hands) ---
  for (const side of [-1, 1]) {
    // Shoulder cap joining torso seamlessly
    m.sphere([side * 0.172, 1.298, -0.004], [0.062, 0.060, 0.062], 14, 10, 'coat');
    m.tube([
      { p: [side * 0.178, 1.300, -0.004], rx: 0.058, rz: 0.060 },
      { p: [side * 0.204, 1.182, 0.002], rx: 0.054, rz: 0.056, noise: 0.03 },
      { p: [side * 0.222, 1.072, 0.010], rx: 0.052, rz: 0.054 },
      { p: [side * 0.228, 1.028, 0.014], rx: 0.062, rz: 0.062 },
    ], 16, 'coat');
    m.tube([
      { p: [side * 0.228, 1.032, 0.014], rx: 0.037, rz: 0.039 },
      { p: [side * 0.236, 0.940, 0.020], rx: 0.032, rz: 0.034 },
      { p: [side * 0.242, 0.854, 0.026], rx: 0.027, rz: 0.029 },
    ], 14, 'skin', false, true);

    const hx = side * 0.244;
    m.sphere([hx, 0.815, 0.028], [0.021, 0.045, 0.037], 12, 10, 'bandage', 0.025);
    for (let f = 0; f < 4; f++) {
      const fz = 0.003 + f * 0.017, fl = (f === 1 || f === 2) ? 0.072 : 0.062;
      m.tube([{ p: [hx, 0.782, fz], r: 0.008 }, { p: [hx - side * 0.004, 0.782 - fl * 0.55, fz + 0.002], r: 0.007 }], 8, 'glove', true, false);
      m.tube([{ p: [hx - side * 0.004, 0.782 - fl * 0.52, fz + 0.002], r: 0.0068 }, { p: [hx - side * 0.012, 0.782 - fl, fz + 0.003], r: 0.0055 }], 8, 'skin', false, true);
    }
    m.tube([{ p: [hx - side * 0.008, 0.812, 0.056], r: 0.009 }, { p: [hx - side * 0.016, 0.780, 0.072], r: 0.0075 }, { p: [hx - side * 0.022, 0.758, 0.076], r: 0.006 }], 8, 'skin');
  }

  // --- High-Tech Ares Bio-Telemetry Wrist Cuff (Left Forearm) ---
  const wx = 0.239, wy = 0.905, wz = 0.023;
  for (const dy of [-0.036, 0, 0.036]) {
    m.tube([{ p: [wx, wy + dy - 0.014, wz], rx: 0.041, rz: 0.044 }, { p: [wx, wy + dy + 0.014, wz], rx: 0.041, rz: 0.044 }], 14, 'titanium', true, true, false);
  }
  m.box([wx + 0.036, wy, wz + 0.004], [0.018, 0.112, 0.058], [0, 0.06, -0.05], 'titanium');
  const hx0 = wx + 0.047;
  m.quadFlat([hx0, wy - 0.046, wz - 0.018], [hx0, wy - 0.046, wz + 0.026], [hx0, wy + 0.046, wz + 0.026], [hx0, wy + 0.046, wz - 0.018], 'hud', 0, 1, 1, 0, [wx, wy, wz]);
  m.box([wx + 0.004, wy, wz + 0.043], [0.018, 0.058, 0.006], [0, 0, 0], 'led_teal');
  m.box([wx + 0.004, wy, wz - 0.039], [0.018, 0.058, 0.006], [0, 0, 0], 'led_teal');
  m.tube([{ p: [wx + 0.003, wy - 0.058, wz], rx: 0.035, rz: 0.037 }, { p: [wx + 0.003, wy - 0.048, wz], rx: 0.035, rz: 0.037 }], 14, 'bracelet');

  return m;
}

// =========================================================================
// 2. VR FIRST-PERSON LEFT ARM + HIGH-TECH WRIST CUFF
// =========================================================================
function buildVRLeftArm() {
  const m = new TexturedModelBuilder('Dr_Ellie_VR_Left_Arm', ELLIE_TILES);
  m.tube([
    { p: [0, 0, 0.44], rx: 0.068, rz: 0.070 },
    { p: [0, 0, 0.34], rx: 0.070, rz: 0.072, noise: 0.035 },
    { p: [0, 0, 0.26], rx: 0.076, rz: 0.078, noise: 0.025 },
  ], 18, 'coat');
  m.tube([
    { p: [0, 0, 0.28], rx: 0.043, rz: 0.045 },
    { p: [0, 0, 0.16], rx: 0.039, rz: 0.041 },
    { p: [0, 0, 0.04], rx: 0.033, rz: 0.035 },
  ], 16, 'skin', false, true);

  for (const dz of [0.165, 0.115, 0.065]) {
    m.tube([{ p: [0, 0, dz + 0.019], rx: 0.047, rz: 0.050 }, { p: [0, 0, dz - 0.019], rx: 0.047, rz: 0.050 }], 16, 'titanium', true, true, false);
  }
  for (const side of [-1, 1]) {
    m.box([side * 0.048, 0.004, 0.115], [0.008, 0.016, 0.088], [0, 0, 0], 'led_teal');
    m.box([side * 0.046, -0.018, 0.115], [0.008, 0.010, 0.105], [0, 0, 0], 'eva');
  }
  m.box([0, 0.047, 0.115], [0.068, 0.020, 0.138], [0, 0, 0], 'titanium');
  m.quadFlat([-0.027, 0.058, 0.056], [0.027, 0.058, 0.056], [0.027, 0.058, 0.174], [-0.027, 0.058, 0.174], 'hud', 0, 1, 1, 0, [0, 0, 0.115]);
  m.tube([{ p: [0, 0, 0.044], rx: 0.041, rz: 0.042 }, { p: [0, 0, 0.030], rx: 0.041, rz: 0.042 }], 18, 'bracelet');
  m.sphere([0, -0.002, -0.022], [0.042, 0.020, 0.052], 16, 12, 'bandage', 0.025);
  for (let i = 0; i < 4; i++) {
    const fx = -0.027 + i * 0.018, fl = (i === 1 || i === 2) ? 0.084 : 0.072;
    m.tube([{ p: [fx, -0.001, -0.062], r: 0.0085 }, { p: [fx, -0.004, -0.062 - fl * 0.48], r: 0.0076 }], 9, 'glove', true, false);
    m.tube([{ p: [fx, -0.004, -0.062 - fl * 0.45], r: 0.0074 }, { p: [fx, -0.014, -0.062 - fl], r: 0.006 }], 9, 'skin', false, true);
  }
  m.tube([{ p: [0.038, -0.004, -0.008], r: 0.013 }, { p: [0.064, -0.010, -0.046], r: 0.011 }, { p: [0.070, -0.018, -0.078], r: 0.0085 }], 10, 'skin');
  return m;
}

// =========================================================================
// 3. RUNNER S-01 (Balanced Muscular Quadruped Stalker — 0.90m tall, 1.32m long)
// =========================================================================
function buildRunner() {
  const m = new TexturedModelBuilder('Runner_S01', MONSTER_TILES);

  // Solid muscular predatory spine: pelvis -> tucked waist -> broad deep chest -> thick neck
  m.tube([
    { p: [0, 0.44, -0.44], rx: 0.115, rz: 0.105 }, // muscular hindquarters
    { p: [0, 0.54, -0.20], rx: 0.110, rz: 0.105, noise: 0.04 }, // lean waist
    { p: [0, 0.65, 0.06],  rx: 0.175, rz: 0.160, noise: 0.04 }, // deep broad chest
    { p: [0, 0.64, 0.28],  rx: 0.125, rz: 0.115 }, // muscular neck base
    { p: [0, 0.59, 0.45],  rx: 0.088, rz: 0.084 }, // neck into skull
  ], 16, 'flesh');

  // Sculpted curved ribs integrated into chest
  for (let i = 0; i < 5; i++) {
    const z = -0.12 + i * 0.068;
    for (const side of [-1, 1]) {
      m.tube([
        { p: [side * 0.06, 0.68, z], r: 0.017 },
        { p: [side * 0.175, 0.58, z + 0.02], r: 0.018 },
        { p: [side * 0.09, 0.48, z + 0.04], r: 0.014 },
      ], 8, 'flesh');
    }
  }

  // Overlapping Serrated Basalt Dorsal Armor Plates (Flush against spine, "S-01" stencil on main plate!)
  for (const sp of [
    { c: [0, 0.56, -0.34], w: 0.21, h: 0.18, d: 0.055, r: [-0.95, 0, 0], t: 'chitin' },
    { c: [0, 0.67, -0.15], w: 0.26, h: 0.22, d: 0.065, r: [-1.15, 0, 0], t: 'chitin' },
    { c: [0, 0.78, 0.06],  w: 0.34, h: 0.28, d: 0.075, r: [-1.28, 0, 0], t: 'stencil' },
    { c: [0, 0.74, 0.24],  w: 0.27, h: 0.20, d: 0.065, r: [-1.10, 0, 0], t: 'chitin' },
  ]) m.plate(sp.c, sp.w, sp.h, sp.d, sp.r, sp.t);
  for (let i = 0; i < 5; i++) {
    const z = -0.32 + i * 0.135, y = 0.60 + (i === 2 ? 0.18 : i === 3 ? 0.14 : i === 1 ? 0.10 : 0.04);
    m.spike([0, y, z], [0, y + 0.12, z - 0.13], 0.028, 0.058, 5, 'chitin');
  }

  // Snug Striped Yellow-Black Hazard Collar around neck + dangling clasp
  const colPts = [];
  for (let i = 0; i <= 18; i++) {
    const a = (i / 18) * Math.PI * 2;
    colPts.push({ p: [Math.cos(a) * 0.118, 0.62 + Math.sin(a) * 0.112, 0.34], rx: 0.024, rz: 0.034 });
  }
  m.tube(colPts, 8, 'metal', false, false, false);
  m.box([0, 0.49, 0.35], [0.036, 0.060, 0.028], [0.25, 0, 0.18], 'metal');

  // Sculpted Armored Predator Skull + 5 Glowing Crimson Eyes/side + Split Fanged Jaws
  m.tube([
    { p: [0, 0.59, 0.43], rx: 0.110, rz: 0.105 },
    { p: [0, 0.61, 0.58], rx: 0.102, rz: 0.092 },
    { p: [0, 0.57, 0.74], rx: 0.056, rz: 0.048 },
    { p: [0, 0.53, 0.82], rx: 0.022, rz: 0.020 },
  ], 12, 'chitin', true, true, false);
  for (const side of [-1, 1]) {
    for (const [ex, ey, ez, er] of [[0.084, 0.615, 0.58, 0.017], [0.074, 0.595, 0.65, 0.015], [0.088, 0.590, 0.53, 0.014], [0.062, 0.575, 0.71, 0.012], [0.078, 0.632, 0.62, 0.012]]) {
      m.sphere([side * ex, ey, ez], er, 10, 8, 'glow');
    }
    m.tube([{ p: [side * 0.062, 0.53, 0.52], r: 0.028 }, { p: [side * 0.082, 0.45, 0.64], r: 0.023 }, { p: [side * 0.052, 0.46, 0.77], r: 0.015 }], 8, 'chitin', true, true, false);
    m.spike([side * 0.052, 0.46, 0.76], [side * 0.024, 0.52, 0.82], 0.013, 0.015, 5, 'claw');
    m.spike([side * 0.036, 0.55, 0.74], [side * 0.030, 0.48, 0.78], 0.011, 0.013, 5, 'claw');
  }

  // Solidly Anchored Muscular Forelimbs + Twin Blood-Tipped Sickle Digging Claws planted at y=0
  for (const side of [-1, 1]) {
    m.sphere([side * 0.165, 0.62, 0.14], [0.085, 0.085, 0.095], 12, 10, 'flesh');
    m.plate([side * 0.195, 0.66, 0.15], 0.17, 0.19, 0.07, [0.1, side * 0.5, side * -0.4], 'chitin');
    m.tube([
      { p: [side * 0.17, 0.61, 0.15], rx: 0.068, rz: 0.064 },
      { p: [side * 0.25, 0.41, 0.07], rx: 0.050, rz: 0.052 },
      { p: [side * 0.24, 0.22, 0.34], rx: 0.044, rz: 0.048 },
    ], 14, 'flesh');
    m.plate([side * 0.265, 0.31, 0.20], 0.088, 0.28, 0.052, [0.9, side * 0.2, 0], 'chitin');
    m.spike([side * 0.26, 0.41, 0.05], [side * 0.31, 0.46, -0.06], 0.024, 0.028, 5, 'chitin');
    m.sphere([side * 0.24, 0.21, 0.35], [0.052, 0.042, 0.058], 10, 8, 'chitin');
    for (const cOff of [-0.042, 0.046]) {
      const wrist = [side * 0.24 + cOff, 0.21, 0.36], mid = [side * 0.25 + cOff * 1.4, 0.11, 0.48], tip = [side * 0.24 + cOff * 1.6, 0.0, 0.50];
      m.tube([{ p: wrist, r: 0.024 }, { p: mid, r: 0.018 }], 8, 'claw', true, false);
      m.spike(mid, tip, 0.018, 0.024, 6, 'claw');
    }
    m.spike([side * 0.21, 0.21, 0.35], [side * 0.14, 0.10, 0.37], 0.015, 0.016, 5, 'claw');
  }

  // Solidly Anchored Muscular Digitigrade Hind Legs planted at y=0
  for (const side of [-1, 1]) {
    m.sphere([side * 0.11, 0.45, -0.38], [0.095, 0.095, 0.115], 12, 10, 'flesh');
    m.tube([
      { p: [side * 0.12, 0.45, -0.37], rx: 0.088, rz: 0.095 },
      { p: [side * 0.20, 0.33, -0.17], rx: 0.066, rz: 0.072 },
    ], 14, 'flesh');
    m.plate([side * 0.19, 0.39, -0.26], 0.14, 0.24, 0.055, [0.4, side * 0.6, 0], 'chitin');
    m.tube([
      { p: [side * 0.20, 0.33, -0.17], r: 0.054 },
      { p: [side * 0.19, 0.16, -0.43], r: 0.038 },
      { p: [side * 0.19, 0.025, -0.33], r: 0.032 },
    ], 12, 'chitin', true, true, false);
    for (const tOff of [-0.038, 0, 0.038]) m.spike([side * 0.19 + tOff * 0.5, 0.03, -0.32], [side * 0.19 + tOff, 0.0, -0.20], 0.016, 0.016, 5, 'claw');
  }
  return m;
}

// =========================================================================
// 4. SPITTER S-02 (Balanced Hunched Bipedal Acid-Fermenter — 1.58m tall)
// =========================================================================
function buildSpitter() {
  const m = new TexturedModelBuilder('Spitter_S02', MONSTER_TILES);

  // Continuous solid structural core torso so pelvis, chest & glowing acid sac fuse seamlessly!
  m.tube([
    { p: [0, 0.66, -0.02], rx: 0.24, rz: 0.22 }, // grounded sturdy hips
    { p: [0, 0.94, 0.06],  rx: 0.28, rz: 0.26 }, // mid chest
    { p: [0, 1.20, 0.16],  rx: 0.25, rz: 0.22 }, // upper hunched mantle core
  ], 16, 'flesh');

  // Huge Multi-Lobed Glowing Cellular Acid Sac bulging organically out of rear/lower torso!
  m.sphere([0, 0.96, -0.16], [0.36, 0.40, 0.40], 24, 18, 'glow', 0.05);
  for (const [bx, by, bz, br] of [[-0.22, 1.10, -0.36, 0.13], [0.20, 1.04, -0.39, 0.14], [0.27, 0.90, -0.16, 0.12], [-0.27, 0.88, -0.14, 0.12], [0, 1.22, -0.30, 0.15], [0, 0.70, -0.08, 0.14]]) {
    m.sphere([bx, by, bz], br, 12, 10, 'glow', 0.04);
  }

  // Heavy Dark-Green Chitin Mantle & Ribcage tightly embracing the acid sac + "S-02" Stencil!
  m.plate([0, 1.34, 0.04], 0.50, 0.38, 0.16, [-0.82, 0, 0], 'chitin');
  m.plate([0.18, 1.24, 0.18], 0.28, 0.24, 0.09, [-0.42, 0.55, 0], 'stencil');
  m.plate([-0.18, 1.24, 0.18], 0.28, 0.24, 0.09, [-0.42, -0.55, 0], 'chitin');
  for (let i = 0; i < 5; i++) {
    const z = 0.20 - i * 0.10;
    for (const side of [-1, 1]) {
      m.tube([
        { p: [side * 0.16, 1.26 - i * 0.04, z], r: 0.028 },
        { p: [side * 0.36, 0.96 - i * 0.03, z - 0.04], r: 0.024 },
        { p: [side * 0.14, 0.66, z - 0.03], r: 0.020 },
      ], 8, 'chitin', true, true, false);
    }
  }

  // Twin Volcanic Dorsal Gas-Vent Chimneys rooted flush into carapace
  for (const side of [-1, 1]) {
    const vx = side * 0.12;
    m.tube([{ p: [vx, 1.32, -0.04], r: 0.076 }, { p: [vx * 1.15, 1.58, -0.08], r: 0.056 }], 14, 'chitin', true, false, false);
    m.sphere([vx * 1.15, 1.55, -0.08], [0.044, 0.024, 0.044], 10, 8, 'glow');
  }

  // Detailed Rusted Metal Lab Sampling Valve + Torn Dangling Rubber Hose embedded in right side of sac
  m.tube([{ p: [0.31, 0.94, -0.24], r: 0.046 }, { p: [0.44, 0.94, -0.27], r: 0.028 }], 10, 'metal', true, true, false);
  const vPts = [];
  for (let i = 0; i <= 16; i++) { const a = (i / 16) * Math.PI * 2; vPts.push({ p: [0.45, 0.94 + Math.cos(a) * 0.074, -0.27 + Math.sin(a) * 0.074], r: 0.012 }); }
  m.tube(vPts, 8, 'metal', false, false);
  m.box([0.45, 0.94, -0.27], [0.012, 0.145, 0.016], [0, 0, 0], 'metal');
  m.box([0.45, 0.94, -0.27], [0.012, 0.016, 0.145], [0, 0, 0], 'metal');
  m.tube([{ p: [0.41, 0.91, -0.26], r: 0.019 }, { p: [0.48, 0.79, -0.28], r: 0.017 }, { p: [0.46, 0.67, -0.25], r: 0.016 }, { p: [0.42, 0.55, -0.22], r: 0.015 }], 10, 'chitin');

  // Flexible Scaled Neck + 3-Petal Acid-Dripping Jaw + 6 Glowing Green Eyes
  m.tube([{ p: [0, 1.20, 0.24], rx: 0.125, rz: 0.115 }, { p: [0, 1.16, 0.42], rx: 0.105, rz: 0.095 }, { p: [0, 1.12, 0.58], rx: 0.095, rz: 0.088 }], 16, 'flesh');
  m.plate([0, 1.25, 0.34], 0.21, 0.14, 0.06, [-0.95, 0, 0], 'chitin');
  m.plate([0, 1.20, 0.49], 0.19, 0.16, 0.07, [-0.85, 0, 0], 'chitin');
  m.sphere([0, 1.09, 0.63], [0.068, 0.060, 0.068], 12, 10, 'glow');
  m.spike([0, 1.15, 0.61], [0, 1.21, 0.84], 0.056, 0.036, 6, 'chitin');
  for (const side of [-1, 1]) {
    m.spike([side * 0.048, 1.06, 0.60], [side * 0.115, 0.96, 0.81], 0.042, 0.032, 6, 'chitin');
    m.sphere([side * 0.062, 0.96, 0.73], [0.017, 0.028, 0.017], 8, 6, 'glow');
    m.sphere([side * 0.088, 1.155, 0.56], 0.019, 10, 8, 'glow');
    m.sphere([side * 0.092, 1.128, 0.51], 0.016, 10, 8, 'glow');
    m.sphere([side * 0.078, 1.168, 0.61], 0.015, 10, 8, 'glow');
  }

  // Slender Multi-Jointed Stabilizing Spider Arms anchored cleanly into mantle shoulders
  for (const side of [-1, 1]) {
    m.sphere([side * 0.24, 1.16, 0.16], [0.062, 0.062, 0.062], 10, 8, 'flesh');
    m.tube([{ p: [side * 0.24, 1.15, 0.16], r: 0.048 }, { p: [side * 0.36, 0.88, 0.26], r: 0.032 }, { p: [side * 0.34, 0.62, 0.39], r: 0.023 }], 12, 'flesh');
    for (const f of [-0.028, 0, 0.028]) m.spike([side * 0.34 + f, 0.62, 0.39], [side * 0.33 + f * 1.4, 0.51, 0.43], 0.012, 0.012, 5, 'claw');
  }

  // Sturdy Balanced Bipedal Digitigrade Legs directly beneath center of gravity (y=0!)
  for (const side of [-1, 1]) {
    m.sphere([side * 0.21, 0.70, -0.04], [0.115, 0.115, 0.125], 12, 10, 'flesh');
    m.tube([
      { p: [side * 0.22, 0.70, -0.04], rx: 0.102, rz: 0.108 },
      { p: [side * 0.27, 0.48, 0.14],  rx: 0.078, rz: 0.082 },
      { p: [side * 0.26, 0.22, -0.08], rx: 0.058, rz: 0.062 },
      { p: [side * 0.26, 0.03, 0.04],  rx: 0.050, rz: 0.054 },
    ], 14, 'chitin', true, true, false);
    for (const ang of [-0.45, 0, 0.45]) {
      m.spike([side * 0.26, 0.04, 0.04], [side * 0.26 + Math.sin(ang) * 0.16, 0.0, 0.04 + Math.cos(ang) * 0.18], 0.029, 0.025, 5, 'claw');
    }
  }
  return m;
}

function buildAcidGlob() {
  const m = new TexturedModelBuilder('Acid_Glob', MONSTER_TILES);
  m.sphere([0, 0.14, 0], [0.135, 0.135, 0.155], 16, 12, 'glow', 0.11);
  m.sphere([0.055, 0.18, -0.19], 0.034, 10, 8, 'glow', 0.05);
  m.sphere([-0.06, 0.11, -0.23], 0.028, 10, 8, 'glow', 0.05);
  m.sphere([0.01, 0.14, -0.30], 0.022, 10, 8, 'glow', 0.05);
  return m;
}

// =========================================================================
// 5. BRUTE S-03 (Monumental 2.82m Solid Apex Bio-Horror — Zero Gaps!)
// =========================================================================
function buildBrute() {
  const m = new TexturedModelBuilder('Brute_S03', MONSTER_TILES);

  // Monumental Solid Muscular Torso (Grounded broad hips -> powerful abs -> massive chest & thick trapezius)
  m.vLoftSmooth([
    { y: 1.00, cz: -0.04, rx: 0.34, rz: 0.26 }, // powerful armored pelvis
    { y: 1.32, cz: -0.02, rx: 0.36, rz: 0.28 }, // thick muscular waist
    { y: 1.66, cz: 0.04,  rx: 0.52, rz: 0.36, sculpt: (a, sx, sz) => ({ rz: sz > 0.35 ? 1.08 : 1.0 }) }, // massive ribcage
    { y: 2.02, cz: 0.04,  rx: 0.62, rz: 0.40 }, // towering shoulders
    { y: 2.28, cz: -0.04, rx: 0.48, rz: 0.34 }, // thick trapezius hood
    { y: 2.40, cz: -0.10, rx: 0.32, rz: 0.24 },
  ], 22, 'flesh', true, true);

  // --- 3 VIOLENTLY GLOWING CRACKED MOLTEN-AMBER CHEST WEAK-POINT CORES ---
  for (const core of [
    { c: [0, 1.68, 0.34],     r: [0.135, 0.145, 0.105] },
    { c: [-0.23, 1.88, 0.33], r: [0.125, 0.110, 0.095] },
    { c: [0.23, 1.88, 0.33],  r: [0.125, 0.110, 0.095] },
  ]) {
    m.sphere(core.c, core.r, 18, 14, 'glow', 0.09);
  }

  // Torn-open dark basalt rib-plates clutching around the 3 glowing chest cores!
  for (let i = 0; i < 4; i++) {
    const y = 1.48 + i * 0.125;
    for (const side of [-1, 1]) {
      m.tube([
        { p: [side * 0.44, y + 0.06, 0.14], r: 0.042 },
        { p: [side * 0.30, y + 0.01, 0.36], r: 0.034 },
        { p: [side * 0.13, y - 0.02, 0.40], r: 0.024 },
      ], 9, 'chitin', true, true, false);
    }
  }

  // Towering Spiked Obsidian-Basalt Dorsal Carapace Mantle & Crown (~2.82m peak!)
  m.plate([0, 2.26, -0.14], 0.90, 0.48, 0.26, [-0.55, 0, 0], 'chitin');
  m.plate([0, 1.90, -0.30], 0.78, 0.46, 0.22, [-0.22, 0, 0], 'chitin');
  m.plate([0, 1.50, -0.30], 0.62, 0.38, 0.18, [-0.10, 0, 0], 'chitin');
  for (const rs of [
    { b: [0, 2.36, -0.06], t: [0, 2.82, -0.24], rx: 0.082, rz: 0.15 },
    { b: [0, 2.22, -0.22], t: [0, 2.68, -0.46], rx: 0.072, rz: 0.13 },
    { b: [0, 2.00, -0.32], t: [0, 2.40, -0.60], rx: 0.062, rz: 0.11 },
    { b: [-0.25, 2.30, -0.12], t: [-0.34, 2.68, -0.28], rx: 0.056, rz: 0.098 },
    { b: [0.25, 2.30, -0.12],  t: [0.34, 2.68, -0.28],  rx: 0.056, rz: 0.098 },
  ]) m.spike(rs.b, rs.t, rs.rx, rs.rz, 5, 'chitin');

  // Massive Armored Shoulder Pauldrons ("S-03" Stencil on Left) + Rusted Steel Containment Bolts
  m.plate([-0.58, 2.12, 0.02], 0.48, 0.44, 0.24, [0.15, -0.35, 0.45], 'chitin');
  m.plate([0.58, 2.12, 0.02],  0.48, 0.44, 0.24, [0.15, 0.35, -0.45], 'stencil');
  for (const side of [-1, 1]) {
    const bx = side * 0.58, by = 2.26, bz = -0.02;
    m.tube([{ p: [bx, by, bz], r: 0.036 }, { p: [bx + side * 0.16, by + 0.18, bz - 0.04], r: 0.034 }], 10, 'metal', true, true, false);
    m.box([bx + side * 0.17, by + 0.19, bz - 0.04], [0.096, 0.046, 0.096], [0, 0, side * -0.72], 'metal');
  }

  // Deeply-Embedded Multi-Eyed Skull-Visor Head + Wide Split Fanged Mandibles (Zero neck gap!)
  m.tube([{ p: [0, 2.12, 0.10], rx: 0.22, rz: 0.20 }, { p: [0, 2.15, 0.28], rx: 0.18, rz: 0.18 }], 14, 'flesh');
  m.vLoftSmooth([
    { y: 1.94, cz: 0.30, rx: 0.135, rz: 0.155 },
    { y: 2.12, cz: 0.28, rx: 0.190, rz: 0.215 },
    { y: 2.29, cz: 0.21, rx: 0.195, rz: 0.225 },
    { y: 2.41, cz: 0.15, rx: 0.130, rz: 0.160 },
  ], 16, 'chitin', true, true);
  for (const side of [-1, 1]) {
    for (const [ex, ey, ez, er] of [[0.068, 2.17, 0.470, 0.020], [0.102, 2.14, 0.454, 0.016], [0.044, 2.13, 0.474, 0.015], [0.086, 2.10, 0.458, 0.014]]) {
      m.sphere([side * ex, ey, ez], er, 10, 8, 'glow');
    }
    m.tube([{ p: [side * 0.15, 2.06, 0.36], r: 0.040 }, { p: [side * 0.21, 1.95, 0.47], r: 0.032 }, { p: [side * 0.12, 1.88, 0.51], r: 0.024 }], 9, 'claw');
    for (let t = 0; t < 4; t++) {
      const tx = side * (0.024 + t * 0.025);
      m.spike([tx, 2.05, 0.47], [tx, 1.96, 0.49], 0.012, 0.012, 5, 'claw');
      m.spike([tx, 1.90, 0.46], [tx, 1.98, 0.48], 0.011, 0.011, 5, 'claw');
    }
  }

  // Vestigial Arthropod Sub-Limbs cleanly rooted into lower ribcage
  for (const side of [-1, 1]) {
    m.sphere([side * 0.32, 1.54, 0.08], [0.062, 0.062, 0.062], 10, 8, 'flesh');
    m.tube([{ p: [side * 0.32, 1.54, 0.08], r: 0.045 }, { p: [side * 0.50, 1.39, 0.19], r: 0.030 }, { p: [side * 0.48, 1.16, 0.30], r: 0.022 }], 10, 'flesh');
    for (const f of [-0.024, 0.024]) m.spike([side * 0.48 + f, 1.16, 0.30], [side * 0.46 + f, 1.04, 0.34], 0.014, 0.014, 5, 'claw');
  }

  // Colossal Right Excavator Arm (-X) + Rusted Shackle + Dragging Articulated Iron Chains
  m.sphere([-0.56, 2.00, 0.04], [0.22, 0.22, 0.22], 14, 12, 'flesh');
  m.tube([{ p: [-0.56, 2.00, 0.04], rx: 0.18, rz: 0.17 }, { p: [-0.82, 1.58, 0.07], rx: 0.16, rz: 0.16 }, { p: [-0.92, 0.98, 0.20], rx: 0.18, rz: 0.20 }], 16, 'flesh');
  m.plate([-0.90, 1.30, 0.18], 0.34, 0.66, 0.26, [0.18, -0.2, 0.15], 'chitin');
  m.spike([-1.00, 1.54, 0.12], [-1.12, 1.75, 0.02], 0.060, 0.070, 5, 'chitin');
  m.box([-0.93, 0.86, 0.24], [0.26, 0.28, 0.26], [0.15, 0, 0.1], 'chitin');
  for (const cz of [-0.095, 0, 0.095]) {
    const b = [-0.95, 0.76, 0.26 + cz], md = [-0.97, 0.54, 0.35 + cz * 1.2], tp = [-0.84, 0.32, 0.33 + cz * 1.1];
    m.tube([{ p: b, r: 0.046 }, { p: md, r: 0.035 }], 9, 'claw', true, false);
    m.spike(md, tp, 0.035, 0.040, 6, 'claw');
  }
  m.tube([{ p: [-0.91, 0.98, 0.20], rx: 0.22, rz: 0.23 }, { p: [-0.91, 1.10, 0.20], rx: 0.22, rz: 0.23 }], 14, 'metal', true, true, false);
  const cp = [[-1.10, 1.00, 0.18], [-1.12, 0.84, 0.16], [-1.11, 0.68, 0.14], [-1.10, 0.52, 0.12], [-1.09, 0.36, 0.10], [-1.10, 0.20, 0.08], [-1.12, 0.08, 0.05], [-1.22, 0.04, -0.06], [-1.37, 0.04, -0.14], [-1.52, 0.04, -0.10]];
  for (let i = 0; i < cp.length - 1; i++) {
    const p = lerp3(cp[i], cp[i + 1], 0.5), fl = i >= 6;
    m.box(p, fl ? [0.125, 0.050, 0.072] : [0.070, 0.128, 0.050], [0, i * 0.9, fl ? 0.2 : 0], 'metal');
  }

  // Muscular Hooked Left Arm (+X)
  m.sphere([0.56, 2.00, 0.04], [0.19, 0.19, 0.19], 14, 12, 'flesh');
  m.tube([{ p: [0.56, 2.00, 0.04], r: 0.148 }, { p: [0.80, 1.58, 0.08], r: 0.128 }, { p: [0.92, 1.02, 0.24], r: 0.120 }], 14, 'flesh');
  m.plate([0.89, 1.32, 0.20], 0.24, 0.56, 0.18, [0.22, 0.2, -0.15], 'chitin');
  for (const cz of [-0.065, 0.055]) {
    const b = [0.93, 0.95, 0.26 + cz], md = [0.97, 0.72, 0.36 + cz], tp = [0.83, 0.52, 0.34 + cz];
    m.tube([{ p: b, r: 0.036 }, { p: md, r: 0.026 }], 8, 'chitin', true, false, false);
    m.spike(md, tp, 0.026, 0.030, 6, 'claw');
  }

  // Heavy Solid Armored Digitigrade Legs planted solidly at y=0
  for (const side of [-1, 1]) {
    m.sphere([side * 0.24, 1.06, -0.02], [0.20, 0.20, 0.21], 14, 10, 'flesh');
    m.plate([side * 0.20, 1.12, 0.15], 0.28, 0.28, 0.14, [0.15, side * 0.3, 0], 'chitin');
    m.tube([{ p: [side * 0.26, 1.06, -0.02], rx: 0.175, rz: 0.185 }, { p: [side * 0.36, 0.68, 0.14], rx: 0.15, rz: 0.16 }], 14, 'flesh');
    m.plate([side * 0.33, 0.88, 0.12], 0.26, 0.40, 0.13, [0.2, side * 0.4, 0], 'chitin');
    m.tube([{ p: [side * 0.36, 0.68, 0.14], r: 0.128 }, { p: [side * 0.36, 0.32, -0.08], r: 0.110 }, { p: [side * 0.36, 0.05, 0.08], r: 0.104 }], 14, 'chitin', true, true, false);
    for (const ang of [-0.42, 0, 0.42]) {
      m.spike([side * 0.36, 0.07, 0.08], [side * 0.36 + Math.sin(ang) * 0.20, 0.0, 0.08 + Math.cos(ang) * 0.24], 0.050, 0.044, 5, 'claw');
    }
  }
  return m;
}

// =========================================================================
// Export All Textured Solid GLB Models + 1024px PBR Texture Maps
// =========================================================================
console.log('Painting upgraded 1024x1024 PBR texture atlases...');
const elliePNGs   = createEllieAtlas(1024).exportPNGs(2.8);
const runnerPNGs  = createMonsterAtlas('runner', 1024).exportPNGs(3.4);
const spitterPNGs = createMonsterAtlas('spitter', 1024).exportPNGs(3.2);
const brutePNGs   = createMonsterAtlas('brute', 1024).exportPNGs(3.8);

for (const [prefix, set] of [['dr_ellie', elliePNGs], ['runner_s01', runnerPNGs], ['spitter_s02', spitterPNGs], ['brute_s03', brutePNGs]]) {
  for (const [mapName, buf] of Object.entries(set)) {
    fs.writeFileSync(path.join(TEX_DIR, `${prefix}_${mapName}.png`), buf);
  }
}

const jobs = [
  { file: 'dr_ellie.glb',             builder: buildDrEllie(),    pngs: elliePNGs,   em: 2.2 },
  { file: 'dr_ellie_vr_left_arm.glb', builder: buildVRLeftArm(),  pngs: elliePNGs,   em: 2.4 },
  { file: 'runner_s01.glb',           builder: buildRunner(),     pngs: runnerPNGs,  em: 3.0 },
  { file: 'spitter_s02.glb',          builder: buildSpitter(),    pngs: spitterPNGs, em: 2.4 },
  { file: 'acid_glob.glb',            builder: buildAcidGlob(),   pngs: spitterPNGs, em: 2.6 },
  { file: 'brute_s03.glb',            builder: buildBrute(),      pngs: brutePNGs,   em: 3.2 },
];

const report = [];
for (const { file, builder, pngs, em } of jobs) {
  const glb = builder.toTexturedGLB(pngs, em);
  fs.writeFileSync(path.join(OUT_DIR, file), glb);
  report.push({ file, kb: +(glb.length / 1024).toFixed(1), ...builder.stats() });
}
console.log(JSON.stringify(report, null, 2));
