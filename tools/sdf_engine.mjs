// ZBrush-Style SDF Clay-Sculpting Engine + Surface Nets Mesher + Analytic Normals
// + Real 3D SDF Ambient Occlusion & Curvature Baking + glTF 2.0 (.glb) Exporter + PBR PNG Preview Renderer
// Zero external dependencies (pure Node.js + built-in zlib).

import fs from 'node:fs';
import zlib from 'node:zlib';

// ---------- Fast Math & SDF Primitives ----------
export const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
export const clamp01 = (v) => (v < 0 ? 0 : v > 1 ? 1 : v);
export const lerp = (a, b, t) => a + (b - a) * t;
export const smoothstep = (e0, e1, x) => { const t = clamp01((x - e0) / (e1 - e0)); return t * t * (3 - 2 * t); };

export function smin(a, b, k) {
  if (k <= 0) return a < b ? a : b;
  const h = Math.max(k - Math.abs(a - b), 0.0) / k;
  return Math.min(a, b) - h * h * k * 0.25;
}
export function smax(a, b, k) { return -smin(-a, -b, k); }
export function ssub(dSub, dBase, k) { return smax(-dSub, dBase, k); }

// Deterministic 3D Noise for sculpted organic detail, basalt cracks, cloth wrinkles
function hash3(x, y, z) {
  let h = (x * 374761393 + y * 668265263 + z * 2147483647) | 0;
  h = ((h ^ (h >> 13)) * 1274126177) | 0;
  return ((h ^ (h >> 16)) >>> 0) / 4294967295;
}
export function noise3(x, y, z) {
  const ix = Math.floor(x), iy = Math.floor(y), iz = Math.floor(z);
  const fx = x - ix, fy = y - iy, fz = z - iz;
  const ux = fx * fx * (3 - 2 * fx), uy = fy * fy * (3 - 2 * fy), uz = fz * fz * (3 - 2 * fz);
  const n000 = hash3(ix, iy, iz), n100 = hash3(ix + 1, iy, iz);
  const n010 = hash3(ix, iy + 1, iz), n110 = hash3(ix + 1, iy + 1, iz);
  const n001 = hash3(ix, iy, iz + 1), n101 = hash3(ix + 1, iy, iz + 1);
  const n011 = hash3(ix, iy + 1, iz + 1), n111 = hash3(ix + 1, iy + 1, iz + 1);
  const x00 = n000 + (n100 - n000) * ux, x10 = n010 + (n110 - n010) * ux;
  const x01 = n001 + (n101 - n001) * ux, x11 = n011 + (n111 - n011) * ux;
  const y0 = x00 + (x10 - x00) * uy, y1 = x01 + (x11 - x01) * uy;
  return y0 + (y1 - y0) * uz;
}
export function fbm3(x, y, z, oct = 3) {
  let v = 0, a = 0.5, f = 1;
  for (let i = 0; i < oct; i++) { v += a * noise3(x * f, y * f, z * f); f *= 2.02; a *= 0.5; }
  return v;
}
export function voronoi3(x, y, z) {
  const ix = Math.floor(x), iy = Math.floor(y), iz = Math.floor(z);
  let d1 = 9, d2 = 9;
  for (let dz = -1; dz <= 1; dz++) for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
    const cx = ix + dx, cy = iy + dy, cz = iz + dz;
    const px = cx + hash3(cx * 3 + 1, cy * 5 + 7, cz * 7 + 13);
    const py = cy + hash3(cx * 7 + 11, cy * 3 + 19, cz * 5 + 23);
    const pz = cz + hash3(cx * 5 + 29, cy * 7 + 31, cz * 3 + 37);
    const d = Math.hypot(x - px, y - py, z - pz);
    if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) d2 = d;
  }
  return { d1, edge: d2 - d1 };
}

// Exact Tapered Capsule SDF (backbone of anatomical muscles, limbs, claws, fingers, horns!)
export function sdCapsule(px, py, pz, ax, ay, az, bx, by, bz, r1, r2 = r1) {
  const pax = px - ax, pay = py - ay, paz = pz - az;
  const bax = bx - ax, bay = by - ay, baz = bz - az;
  const baDot = bax * bax + bay * bay + baz * baz;
  const h = baDot > 1e-8 ? clamp01((pax * bax + pay * bay + paz * baz) / baDot) : 0;
  const dx = pax - bax * h, dy = pay - bay * h, dz = paz - baz * h;
  return Math.hypot(dx, dy, dz) - (r1 + (r2 - r1) * h);
}

// Ellipsoid SDF (accurate bound)
export function sdEllipsoid(px, py, pz, cx, cy, cz, rx, ry, rz) {
  const x = px - cx, y = py - cy, z = pz - cz;
  const k0 = Math.hypot(x / rx, y / ry, z / rz);
  if (k0 < 1e-6) return -Math.min(rx, ry, rz);
  const k1 = Math.hypot(x / (rx * rx), y / (ry * ry), z / (rz * rz));
  return k0 * (k0 - 1.0) / k1;
}

// Rotated Rounded Box SDF (beveled sci-fi/armor plate)
export function sdRoundBox(px, py, pz, cx, cy, cz, bx, by, bz, r = 0.004, rx = 0, ry = 0, rz = 0) {
  let x = px - cx, y = py - cy, z = pz - cz;
  if (rz) { const c = Math.cos(-rz), s = Math.sin(-rz); const nx = x * c - y * s; y = x * s + y * c; x = nx; }
  if (ry) { const c = Math.cos(-ry), s = Math.sin(-ry); const nx = x * c + z * s; z = -x * s + z * c; x = nx; }
  if (rx) { const c = Math.cos(-rx), s = Math.sin(-rx); const ny = y * c - z * s; z = y * s + z * c; y = ny; }
  const qx = Math.abs(x) - bx, qy = Math.abs(y) - by, qz = Math.abs(z) - bz;
  return Math.hypot(Math.max(qx, 0), Math.max(qy, 0), Math.max(qz, 0)) + Math.min(Math.max(qx, qy, qz), 0) - r;
}

// Sculpted Angular Tapered Armor Plate SDF (NEVER looks like a boxy Lego brick — sloped diamond/hex facets!)
export function sdArmorPlate(px, py, pz, cx, cy, cz, bx, by, bz, taperZ = 0.35, bevel = 0.012, rx = 0, ry = 0, rz = 0) {
  let x = px - cx, y = py - cy, z = pz - cz;
  if (rz) { const c = Math.cos(-rz), s = Math.sin(-rz); const nx = x * c - y * s; y = x * s + y * c; x = nx; }
  if (ry) { const c = Math.cos(-ry), s = Math.sin(-ry); const nx = x * c + z * s; z = -x * s + z * c; x = nx; }
  if (rx) { const c = Math.cos(-rx), s = Math.sin(-rx); const ny = y * c - z * s; z = y * s + z * c; y = ny; }
  // Taper width & height along Z/Y for sleek organic carapace silhouette
  const tz = clamp((z / Math.max(bz, 1e-4)) * 0.5 + 0.5, 0, 1);
  const wScale = lerp(1.0, 1.0 - taperZ, tz);
  const ty = clamp((y / Math.max(by, 1e-4)) * 0.5 + 0.5, 0, 1);
  const xHalf = bx * wScale * lerp(0.82, 1.0, Math.sin(ty * Math.PI));
  // Subtle dome arch across X so armor wraps smoothly around body
  const archZ = (x * x) / Math.max(bx, 0.05) * 0.18;
  const qx = Math.abs(x) - xHalf;
  const qy = Math.abs(y) - by;
  const qz = Math.abs(z + archZ) - bz;
  // Chamfered 45-degree ridge cut on outer corners
  const dBox = Math.hypot(Math.max(qx, 0), Math.max(qy, 0), Math.max(qz, 0)) + Math.min(Math.max(qx, qy, qz), 0);
  const dChamfer = (Math.abs(x) * 0.65 + Math.abs(y) * 0.65 + Math.max(0, z) * 0.75) - (bx * 0.78 + by * 0.55);
  return Math.max(dBox, dChamfer) - bevel;
}

// Sharp Curved Blade / Carapace Fin / Horn SDF (Swept tapered blade along 3-point curve!)
export function sdCurvedBlade(px, py, pz, p0, p1, p2, r0, r1, r2, flatX = 0.45) {
  const d1 = sdCapsule(px, py, pz, p0[0], p0[1], p0[2], p1[0], p1[1], p1[2], r0, r1);
  const d2 = sdCapsule(px, py, pz, p1[0], p1[1], p1[2], p2[0], p2[1], p2[2], r1, r2);
  // Pinch laterally so it reads as a razor-sharp blade/fin instead of a round noodle!
  const midX = (p0[0] + p1[0] + p2[0]) / 3;
  const dFlat = Math.abs(px - midX) - Math.max(r0, r1) * flatX;
  return smax(smin(d1, d2, Math.max(r1, 0.01)), dFlat, 0.008);
}

// Torus SDF (EVA collar ring, wrist cuff rings, valve wheel, shackle)
export function sdTorus(px, py, pz, cx, cy, cz, R, r, axis = 'y') {
  const x = px - cx, y = py - cy, z = pz - cz;
  let qx, qy;
  if (axis === 'y') { qx = Math.hypot(x, z) - R; qy = y; }
  else if (axis === 'z') { qx = Math.hypot(x, y) - R; qy = z; }
  else { qx = Math.hypot(y, z) - R; qy = x; }
  return Math.hypot(qx, qy) - r;
}

// Hollow Open Coat Shell SDF (draped tapered cylinder shell with open front slot & cloth pleats!)
export function sdOpenCoat(px, py, pz, yBot, yTop, rBotX, rBotZ, rTopX, rTopZ, thick, gapHalfRad, pleatAmp = 0.008) {
  const t = clamp01((py - yBot) / (yTop - yBot));
  const rx = lerp(rBotX, rTopX, t), rz = lerp(rBotZ, rTopZ, t);
  const ang = Math.atan2(px, pz); // 0 = +Z front!
  const pleat = pleatAmp * (1 - t * 0.7) * Math.sin(ang * 9 + py * 5);
  const rad = Math.hypot(px / (rx + pleat), pz / (rz + pleat));
  const rApprox = (rad - 1.0) * Math.min(rx, rz);
  const dShell = Math.abs(rApprox) - thick;
  const dY = Math.max(yBot - py, py - yTop);
  // Carve front opening around +Z (|ang| < gapHalfRad)
  const dGap = (gapHalfRad - Math.abs(ang)) * rx;
  // Jagged torn bottom hem
  const jag = 0.018 * (noise3(px * 18, 1.3, pz * 18) - 0.5) * (1 - smoothstep(yBot, yBot + 0.08, py));
  const dHem = (yBot + jag) - py;
  return Math.max(dShell, dY, dGap, dHem);
}

// ---------- Material PBR Presets ----------
export const PBR_MATS = {
  // Organic & Character materials
  skin:         { rough: 0.48, metal: 0.00, em: 0.0 },
  eye:          { rough: 0.06, metal: 0.00, em: 0.0 },
  hair:         { rough: 0.62, metal: 0.00, em: 0.0 },
  fabric:       { rough: 0.86, metal: 0.00, em: 0.0 },
  suit:         { rough: 0.55, metal: 0.14, em: 0.0 },
  leather:      { rough: 0.72, metal: 0.04, em: 0.0 },
  alloy:        { rough: 0.30, metal: 0.82, em: 0.0 },
  hud_emissive: { rough: 0.10, metal: 0.10, em: 2.2 },

  // Monster materials
  chitin:       { rough: 0.72, metal: 0.22, em: 0.0 },
  flesh_wet:    { rough: 0.20, metal: 0.03, em: 0.0 },
  bone_claw:    { rough: 0.38, metal: 0.05, em: 0.0 },
  rusted_iron:  { rough: 0.64, metal: 0.72, em: 0.0 },
  glow_crimson: { rough: 0.08, metal: 0.00, em: 3.2 },
  glow_acid:    { rough: 0.10, metal: 0.00, em: 2.6 },
  glow_amber:   { rough: 0.10, metal: 0.00, em: 3.4 },
};

// ---------- Surface Nets Isosurface Extractor (Watertight, Smooth, Fast!) ----------
export function extractSurfaceNets(evalSDF, evalShade, bounds, nx, ny, nz, smoothIters = 2) {
  const [minX, minY, minZ] = bounds.min;
  const [maxX, maxY, maxZ] = bounds.max;
  const dx = (maxX - minX) / (nx - 1);
  const dy = (maxY - minY) / (ny - 1);
  const dz = (maxZ - minZ) / (nz - 1);

  // 1. Sample 3D SDF grid
  const grid = new Float32Array(nx * ny * nz);
  const gIdx = (x, y, z) => (z * ny + y) * nx + x;
  for (let z = 0; z < nz; z++) {
    const wz = minZ + z * dz;
    for (let y = 0; y < ny; y++) {
      const wy = minY + y * dy;
      const base = (z * ny + y) * nx;
      for (let x = 0; x < nx; x++) {
        grid[base + x] = evalSDF(minX + x * dx, wy, wz);
      }
    }
  }

  // 2. Place one dual vertex per sign-changing cell (exact edge-crossing average!)
  const cellVert = new Int32Array((nx - 1) * (ny - 1) * (nz - 1)).fill(-1);
  const cIdx = (x, y, z) => (z * (ny - 1) + y) * (nx - 1) + x;
  const verts = []; // flat [x, y, z, ...]

  const EDGES = [
    [0, 1], [2, 3], [4, 5], [6, 7],
    [0, 2], [1, 3], [4, 6], [5, 7],
    [0, 4], [1, 5], [2, 6], [3, 7],
  ];
  const CORNERS = [
    [0, 0, 0], [1, 0, 0], [0, 1, 0], [1, 1, 0],
    [0, 0, 1], [1, 0, 1], [0, 1, 1], [1, 1, 1],
  ];

  const vals = new Float32Array(8);
  for (let z = 0; z < nz - 1; z++) {
    for (let y = 0; y < ny - 1; y++) {
      for (let x = 0; x < nx - 1; x++) {
        let mask = 0;
        for (let c = 0; c < 8; c++) {
          const v = grid[gIdx(x + CORNERS[c][0], y + CORNERS[c][1], z + CORNERS[c][2])];
          vals[c] = v;
          if (v < 0) mask |= (1 << c);
        }
        if (mask === 0 || mask === 255) continue;

        let sx = 0, sy = 0, sz = 0, cnt = 0;
        for (let e = 0; e < 12; e++) {
          const a = EDGES[e][0], b = EDGES[e][1];
          const va = vals[a], vb = vals[b];
          if ((va < 0) !== (vb < 0)) {
            const t = va / (va - vb);
            sx += CORNERS[a][0] + (CORNERS[b][0] - CORNERS[a][0]) * t;
            sy += CORNERS[a][1] + (CORNERS[b][1] - CORNERS[a][1]) * t;
            sz += CORNERS[a][2] + (CORNERS[b][2] - CORNERS[a][2]) * t;
            cnt++;
          }
        }
        const vi = verts.length / 3;
        cellVert[cIdx(x, y, z)] = vi;
        verts.push(minX + (x + sx / cnt) * dx, minY + (y + sy / cnt) * dy, minZ + (z + sz / cnt) * dz);
      }
    }
  }

  // 3. Emit quads across every interior sign-changing grid edge (guaranteed manifold!)
  const rawTris = [];
  const pushQuad = (a, b, c, d, flip) => {
    if (a < 0 || b < 0 || c < 0 || d < 0) return;
    if (flip) rawTris.push(a, c, b, a, d, c);
    else rawTris.push(a, b, c, a, c, d);
  };

  for (let z = 1; z < nz - 1; z++) {
    for (let y = 1; y < ny - 1; y++) {
      for (let x = 1; x < nx - 1; x++) {
        const v0 = grid[gIdx(x, y, z)];
        // Edge along +X
        if (x < nx - 1) {
          const v1 = grid[gIdx(x + 1, y, z)];
          if ((v0 < 0) !== (v1 < 0)) {
            pushQuad(cIdx(x, y - 1, z - 1), cIdx(x, y, z - 1), cIdx(x, y, z), cIdx(x, y - 1, z), v0 > 0);
          }
        }
        // Edge along +Y
        if (y < ny - 1) {
          const v1 = grid[gIdx(x, y + 1, z)];
          if ((v0 < 0) !== (v1 < 0)) {
            pushQuad(cIdx(x - 1, y, z - 1), cIdx(x - 1, y, z), cIdx(x, y, z), cIdx(x, y, z - 1), v0 > 0);
          }
        }
        // Edge along +Z
        if (z < nz - 1) {
          const v1 = grid[gIdx(x, y, z + 1)];
          if ((v0 < 0) !== (v1 < 0)) {
            pushQuad(cIdx(x - 1, y - 1, z), cIdx(x, y - 1, z), cIdx(x, y, z), cIdx(x - 1, y, z), v0 > 0);
          }
        }
      }
    }
  }
  // Map cell indices to vertex indices
  for (let i = 0; i < rawTris.length; i++) rawTris[i] = cellVert[rawTris[i]];

  // 4. Taubin Smoothing (removes voxel stair-stepping WITHOUT shrinking thin fingers/spikes!)
  const vCount = verts.length / 3;
  const pos = new Float32Array(verts);
  if (smoothIters > 0 && vCount > 0) {
    const adj = Array.from({ length: vCount }, () => []);
    for (let i = 0; i < rawTris.length; i += 3) {
      const a = rawTris[i], b = rawTris[i + 1], c = rawTris[i + 2];
      adj[a].push(b, c); adj[b].push(a, c); adj[c].push(a, b);
    }
    const tmp = new Float32Array(pos.length);
    const step = (lambda) => {
      for (let i = 0; i < vCount; i++) {
        const nb = adj[i], n = nb.length;
        if (!n) { tmp[i * 3] = pos[i * 3]; tmp[i * 3 + 1] = pos[i * 3 + 1]; tmp[i * 3 + 2] = pos[i * 3 + 2]; continue; }
        let ax = 0, ay = 0, az = 0;
        for (let k = 0; k < n; k++) { const j = nb[k] * 3; ax += pos[j]; ay += pos[j + 1]; az += pos[j + 2]; }
        const inv = 1 / n;
        tmp[i * 3] = pos[i * 3] + lambda * (ax * inv - pos[i * 3]);
        tmp[i * 3 + 1] = pos[i * 3 + 1] + lambda * (ay * inv - pos[i * 3 + 1]);
        tmp[i * 3 + 2] = pos[i * 3 + 2] + lambda * (az * inv - pos[i * 3 + 2]);
      }
      pos.set(tmp);
    };
    for (let it = 0; it < smoothIters; it++) { step(0.42); step(-0.44); }
    // Project vertices back onto exact SDF=0 isosurface for razor-sharp silhouettes!
    const eps = Math.min(dx, dy, dz) * 0.45;
    for (let i = 0; i < vCount; i++) {
      const px = pos[i * 3], py = pos[i * 3 + 1], pz = pos[i * 3 + 2];
      const d = evalSDF(px, py, pz);
      const gx = evalSDF(px + eps, py, pz) - evalSDF(px - eps, py, pz);
      const gy = evalSDF(px, py + eps, pz) - evalSDF(px, py - eps, pz);
      const gz = evalSDF(px, py, pz + eps) - evalSDF(px, py, pz - eps);
      const gl = Math.hypot(gx, gy, gz);
      if (gl > 1e-6) {
        const move = clamp(d, -eps * 1.2, eps * 1.2);
        pos[i * 3] -= (gx / gl) * move;
        pos[i * 3 + 1] -= (gy / gl) * move;
        pos[i * 3 + 2] -= (gz / gl) * move;
      }
    }
  }

  // 5. Compute Exact Analytic SDF Gradient Normals + 5-Tap Real 3D SDF Ambient Occlusion + Curvature!
  const normals = new Float32Array(vCount * 3);
  const colors = new Float32Array(vCount * 3);
  const matIds = new Array(vCount);
  const eps = Math.min(dx, dy, dz) * 0.55;

  for (let i = 0; i < vCount; i++) {
    const px = pos[i * 3], py = pos[i * 3 + 1], pz = pos[i * 3 + 2];
    const gx = evalSDF(px + eps, py, pz) - evalSDF(px - eps, py, pz);
    const gy = evalSDF(px, py + eps, pz) - evalSDF(px, py - eps, pz);
    const gz = evalSDF(px, py, pz + eps) - evalSDF(px, py, pz - eps);
    const gl = Math.hypot(gx, gy, gz) || 1;
    const nxv = gx / gl, nyv = gy / gl, nzv = gz / gl;
    normals[i * 3] = nxv; normals[i * 3 + 1] = nyv; normals[i * 3 + 2] = nzv;

    // 5-tap 3D SDF Ambient Occlusion (gives true ZBrush-grade crevice shadows!)
    let occ = 0, weight = 0.52;
    const taps = [eps * 1.4, eps * 3.0, eps * 6.0, eps * 11.0, eps * 19.0];
    for (const h of taps) {
      const dd = evalSDF(px + nxv * h, py + nyv * h, pz + nzv * h);
      occ += clamp01((h - dd) / h) * weight;
      weight *= 0.62;
    }
    const ao = clamp(1.0 - occ * 0.85, 0.22, 1.0);

    // Local mean curvature (positive = sharp raised ridge/edge wear, negative = recessed cavity)
    const curv = clamp((evalSDF(px + eps * 1.5, py, pz) + evalSDF(px - eps * 1.5, py, pz)
      + evalSDF(px, py + eps * 1.5, pz) + evalSDF(px, py - eps * 1.5, pz)
      + evalSDF(px, py, pz + eps * 1.5) + evalSDF(px, py, pz - eps * 1.5)) / (eps * 3.0), -1, 1);

    const sh = evalShade(px, py, pz, nxv, nyv, nzv, ao, curv);
    matIds[i] = sh.mat;
    const isEm = PBR_MATS[sh.mat]?.em > 0;
    const aoMul = isEm ? 1.0 : ao;
    colors[i * 3]     = clamp01(sh.c[0] * aoMul);
    colors[i * 3 + 1] = clamp01(sh.c[1] * aoMul);
    colors[i * 3 + 2] = clamp01(sh.c[2] * aoMul);
  }

  // 6. Verify Every Triangle's Winding Matches Analytic Outward Normal (100% Solid Guaranteed!)
  const buckets = new Map(); // matName -> { pos:[], norm:[], col:[], idx:[] }
  const ensureBucket = (m) => {
    if (!buckets.has(m)) buckets.set(m, { pos: [], norm: [], col: [], idx: [], map: new Map() });
    return buckets.get(m);
  };
  const pushVertToBucket = (bk, vi) => {
    let local = bk.map.get(vi);
    if (local === undefined) {
      local = bk.pos.length / 3;
      bk.map.set(vi, local);
      bk.pos.push(pos[vi * 3], pos[vi * 3 + 1], pos[vi * 3 + 2]);
      bk.norm.push(normals[vi * 3], normals[vi * 3 + 1], normals[vi * 3 + 2]);
      bk.col.push(colors[vi * 3], colors[vi * 3 + 1], colors[vi * 3 + 2]);
    }
    return local;
  };

  let minY2 = Infinity, maxY2 = -Infinity, minX2 = Infinity, maxX2 = -Infinity, minZ2 = Infinity, maxZ2 = -Infinity;
  for (let i = 0; i < vCount; i++) {
    const x = pos[i * 3], y = pos[i * 3 + 1], z = pos[i * 3 + 2];
    if (x < minX2) minX2 = x; if (x > maxX2) maxX2 = x;
    if (y < minY2) minY2 = y; if (y > maxY2) maxY2 = y;
    if (z < minZ2) minZ2 = z; if (z > maxZ2) maxZ2 = z;
  }

  // Shift so feet touch exactly Y = 0 (unless preserveY is set)
  const yShift = bounds.preserveY ? 0 : -minY2;
  if (yShift !== 0) {
    for (let i = 0; i < vCount; i++) pos[i * 3 + 1] += yShift;
    maxY2 += yShift; minY2 = 0;
  }

  for (let i = 0; i < rawTris.length; i += 3) {
    let a = rawTris[i], b = rawTris[i + 1], c = rawTris[i + 2];
    if (a === b || b === c || c === a) continue;
    const ax = pos[a * 3], ay = pos[a * 3 + 1], az = pos[a * 3 + 2];
    const bx = pos[b * 3], by = pos[b * 3 + 1], bz = pos[b * 3 + 2];
    const cx = pos[c * 3], cy = pos[c * 3 + 1], cz = pos[c * 3 + 2];
    const abx = bx - ax, aby = by - ay, abz = bz - az;
    const acx = cx - ax, acy = cy - ay, acz = cz - az;
    const gnx = aby * acz - abz * acy, gny = abz * acx - abx * acz, gnz = abx * acy - aby * acx;
    const vnx = normals[a * 3] + normals[b * 3] + normals[c * 3];
    const vny = normals[a * 3 + 1] + normals[b * 3 + 1] + normals[c * 3 + 1];
    const vnz = normals[a * 3 + 2] + normals[b * 3 + 2] + normals[c * 3 + 2];
    if (gnx * vnx + gny * vny + gnz * vnz < 0) { const tmp = b; b = c; c = tmp; }

    // Majority material for triangle
    const ma = matIds[a], mb = matIds[b], mc = matIds[c];
    const triMat = (mb === mc) ? mb : ma;
    const bk = ensureBucket(triMat);
    bk.idx.push(pushVertToBucket(bk, a), pushVertToBucket(bk, b), pushVertToBucket(bk, c));
  }

  return {
    buckets,
    stats: {
      tris: rawTris.length / 3,
      verts: vCount,
      size: [+(maxX2 - minX2).toFixed(3), +(maxY2 - minY2).toFixed(3), +(maxZ2 - minZ2).toFixed(3)],
      min: [+minX2.toFixed(3), +minY2.toFixed(3), +minZ2.toFixed(3)],
      max: [+maxX2.toFixed(3), +maxY2.toFixed(3), +maxZ2.toFixed(3)],
    },
  };
}

export function mergeSculpts(a, b, alignYZero = true) {
  const buckets = new Map();
  const copyInto = (src) => {
    for (const [m, bk] of src.buckets.entries()) {
      if (!buckets.has(m)) buckets.set(m, { pos: [], norm: [], col: [], idx: [] });
      const dst = buckets.get(m);
      const base = dst.pos.length / 3;
      for (let i = 0; i < bk.pos.length; i++) {
        dst.pos.push(bk.pos[i]);
        dst.norm.push(bk.norm[i]);
        dst.col.push(bk.col[i]);
      }
      for (let i = 0; i < bk.idx.length; i++) dst.idx.push(base + bk.idx[i]);
    }
  };
  copyInto(a); copyInto(b);
  let minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity, minZ = Infinity, maxZ = -Infinity, tris = 0, verts = 0;
  for (const bk of buckets.values()) {
    tris += bk.idx.length / 3; verts += bk.pos.length / 3;
    for (let i = 0; i < bk.pos.length; i += 3) {
      if (bk.pos[i] < minX) minX = bk.pos[i]; if (bk.pos[i] > maxX) maxX = bk.pos[i];
      if (bk.pos[i + 1] < minY) minY = bk.pos[i + 1]; if (bk.pos[i + 1] > maxY) maxY = bk.pos[i + 1];
      if (bk.pos[i + 2] < minZ) minZ = bk.pos[i + 2]; if (bk.pos[i + 2] > maxZ) maxZ = bk.pos[i + 2];
    }
  }
  if (alignYZero && minY !== 0 && isFinite(minY)) {
    for (const bk of buckets.values()) for (let i = 1; i < bk.pos.length; i += 3) bk.pos[i] -= minY;
    maxY -= minY; minY = 0;
  }
  return {
    buckets,
    stats: { tris, verts, size: [+(maxX - minX).toFixed(3), +(maxY - minY).toFixed(3), +(maxZ - minZ).toFixed(3)], min: [+minX.toFixed(3), +minY.toFixed(3), +minZ.toFixed(3)], max: [+maxX.toFixed(3), +maxY.toFixed(3), +maxZ.toFixed(3)] },
  };
}

// ---------- Export Sculpted Mesh to Valid glTF 2.0 Binary (.glb) with COLOR_0 + PBR Materials ----------
export function exportSculptGLB(name, sculpt) {
  const buffers = [], bufferViews = [], accessors = [], primitives = [], materials = [];
  let byteOffset = 0, usesEm = false;

  const pushBuf = (typed, target) => {
    const raw = Buffer.from(typed.buffer, typed.byteOffset, typed.byteLength);
    const pad = (4 - (raw.length % 4)) % 4;
    const padded = pad ? Buffer.concat([raw, Buffer.alloc(pad)]) : raw;
    const vi = bufferViews.length;
    bufferViews.push({ buffer: 0, byteOffset, byteLength: raw.length, ...(target ? { target } : {}) });
    buffers.push(padded);
    byteOffset += padded.length;
    return vi;
  };

  for (const [matName, bk] of sculpt.buckets.entries()) {
    if (!bk.idx.length) continue;
    const def = PBR_MATS[matName] || { rough: 0.6, metal: 0, em: 0 };
    const matIdx = materials.length;
    const matObj = {
      name: matName,
      pbrMetallicRoughness: { baseColorFactor: [1, 1, 1, 1], metallicFactor: def.metal, roughnessFactor: def.rough },
      doubleSided: false,
    };
    if (def.em > 0) {
      // Emissive color comes from average bucket color, boosted with HDR emissiveStrength
      let er = 0, eg = 0, eb = 0, n = bk.col.length / 3;
      for (let i = 0; i < bk.col.length; i += 3) { er += bk.col[i]; eg += bk.col[i + 1]; eb += bk.col[i + 2]; }
      matObj.emissiveFactor = [Math.pow(er / n, 2.2), Math.pow(eg / n, 2.2), Math.pow(eb / n, 2.2)];
      matObj.extensions = { KHR_materials_emissive_strength: { emissiveStrength: def.em } };
      usesEm = true;
    }
    materials.push(matObj);

    // Convert sRGB vertex colors to linear for glTF 2.0 COLOR_0
    const linCol = new Float32Array(bk.col.length);
    for (let i = 0; i < bk.col.length; i++) linCol[i] = Math.pow(clamp01(bk.col[i]), 2.2);

    const posArr = new Float32Array(bk.pos);
    const normArr = new Float32Array(bk.norm);
    const useU32 = (posArr.length / 3) > 65535;
    const idxArr = useU32 ? new Uint32Array(bk.idx) : new Uint16Array(bk.idx);

    const min = [Infinity, Infinity, Infinity], max = [-Infinity, -Infinity, -Infinity];
    for (let i = 0; i < posArr.length; i += 3) for (let k = 0; k < 3; k++) {
      if (posArr[i + k] < min[k]) min[k] = posArr[i + k];
      if (posArr[i + k] > max[k]) max[k] = posArr[i + k];
    }

    const pv = pushBuf(posArr, 34962), nv = pushBuf(normArr, 34962), cv = pushBuf(linCol, 34962), iv = pushBuf(idxArr, 34963);
    const pa = accessors.length; accessors.push({ bufferView: pv, componentType: 5126, count: posArr.length / 3, type: 'VEC3', min, max });
    const na = accessors.length; accessors.push({ bufferView: nv, componentType: 5126, count: normArr.length / 3, type: 'VEC3' });
    const ca = accessors.length; accessors.push({ bufferView: cv, componentType: 5126, count: linCol.length / 3, type: 'VEC3' });
    const ia = accessors.length; accessors.push({ bufferView: iv, componentType: useU32 ? 5125 : 5123, count: idxArr.length, type: 'SCALAR' });

    primitives.push({ attributes: { POSITION: pa, NORMAL: na, COLOR_0: ca }, indices: ia, material: matIdx });
  }

  const binBuf = Buffer.concat(buffers);
  const gltf = {
    asset: { version: '2.0', generator: 'Slek SDF Sculpt Engine' },
    ...(usesEm ? { extensionsUsed: ['KHR_materials_emissive_strength'] } : {}),
    scene: 0, scenes: [{ name, nodes: [0] }], nodes: [{ name, mesh: 0 }],
    meshes: [{ name, primitives }], materials,
    buffers: [{ byteLength: binBuf.length }], bufferViews, accessors,
  };
  const jr = Buffer.from(JSON.stringify(gltf), 'utf8');
  const jp = (4 - (jr.length % 4)) % 4;
  const jc = jp ? Buffer.concat([jr, Buffer.from(' '.repeat(jp))]) : jr;
  const tot = 12 + 8 + jc.length + 8 + binBuf.length;
  const hd = Buffer.alloc(12); hd.writeUInt32LE(0x46546c67, 0); hd.writeUInt32LE(2, 4); hd.writeUInt32LE(tot, 8);
  const jh = Buffer.alloc(8); jh.writeUInt32LE(jc.length, 0); jh.writeUInt32LE(0x4e4f534a, 4);
  const bh = Buffer.alloc(8); bh.writeUInt32LE(binBuf.length, 0); bh.writeUInt32LE(0x004e4942, 4);
  return Buffer.concat([hd, jh, jc, bh, binBuf]);
}

// ---------- Fast Software PBR Preview Renderer (So WE Visually Inspect Every Sculpt!) ----------
const CRC_TABLE = new Uint32Array(256);
for (let i = 0; i < 256; i++) { let c = i; for (let k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1); CRC_TABLE[i] = c >>> 0; }
function crc32(b) { let c = 0xffffffff; for (let i = 0; i < b.length; i++) c = CRC_TABLE[(c ^ b[i]) & 0xff] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; }
function pngChunk(t, d) { const l = Buffer.alloc(4); l.writeUInt32BE(d.length, 0); const bd = Buffer.concat([Buffer.from(t, 'ascii'), d]); const cr = Buffer.alloc(4); cr.writeUInt32BE(crc32(bd), 0); return Buffer.concat([l, bd, cr]); }
function encodePNG(w, h, rgba) {
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 6;
  const raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) raw.set(rgba.subarray(y * w * 4, (y + 1) * w * 4), y * (w * 4 + 1) + 1);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), pngChunk('IHDR', ihdr), pngChunk('IDAT', zlib.deflateSync(raw, { level: 5 })), pngChunk('IEND', Buffer.alloc(0))]);
}

export function renderSculptPreviewPNG(sculpt, outPath, views, W = 900, H = 480) {
  const rgba = new Uint8Array(W * H * 4);
  const zbuf = new Float32Array(W * H).fill(1e9);
  // Subtle dark studio radial gradient background
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const dx = (x / W - 0.5) * 2, dy = (y / H - 0.5) * 2;
    const g = clamp01(1 - (dx * dx + dy * dy) * 0.35);
    const i = (y * W + x) * 4;
    rgba[i] = 16 + g * 18; rgba[i + 1] = 20 + g * 22; rgba[i + 2] = 26 + g * 28; rgba[i + 3] = 255;
  }

  const vw = Math.floor(W / views.length);
  for (let vi = 0; vi < views.length; vi++) {
    const v = views[vi];
    const xOff = vi * vw;
    const yaw = v.yaw ?? 0, pitch = v.pitch ?? -0.1, dist = v.dist ?? 2.5, tgt = v.target ?? [0, 0.8, 0];
    const ex = tgt[0] + Math.sin(yaw) * Math.cos(pitch) * dist;
    const ey = tgt[1] - Math.sin(pitch) * dist;
    const ez = tgt[2] + Math.cos(yaw) * Math.cos(pitch) * dist;

    // Camera basis
    let fzx = ex - tgt[0], fzy = ey - tgt[1], fzz = ez - tgt[2];
    let fl = Math.hypot(fzx, fzy, fzz) || 1; fzx /= fl; fzy /= fl; fzz /= fl;
    let rxx = fzz, rxy = 0, rxz = -fzx;
    let rl = Math.hypot(rxx, rxy, rxz) || 1; rxx /= rl; rxz /= rl;
    const uyx = fzy * rxz - fzz * rxy, uyy = fzz * rxx - fzx * rxz, uyz = fzx * rxy - fzy * rxx;
    const fov = 1.0 / Math.tan((v.fov ?? 38) * Math.PI / 360);
    const aspect = vw / H;

    const proj = (px, py, pz) => {
      const dx = px - ex, dy = py - ey, dz = pz - ez;
      const cx = dx * rxx + dy * rxy + dz * rxz;
      const cy = dx * uyx + dy * uyy + dz * uyz;
      const cz = -(dx * fzx + dy * fzy + dz * fzz);
      if (cz <= 0.05) return null;
      const sx = xOff + (cx / (cz * aspect) * fov * 0.5 + 0.5) * vw;
      const sy = (0.5 - cy / cz * fov * 0.5) * H;
      return [sx, sy, cz];
    };

    // Light directions
    const L1 = [0.45, 0.72, 0.80]; const l1n = Math.hypot(...L1); L1[0] /= l1n; L1[1] /= l1n; L1[2] /= l1n;
    const L2 = [-0.65, 0.45, -0.55]; const l2n = Math.hypot(...L2); L2[0] /= l2n; L2[1] /= l2n; L2[2] /= l2n;

    for (const [matName, bk] of sculpt.buckets.entries()) {
      const def = PBR_MATS[matName] || { rough: 0.6, metal: 0, em: 0 };
      const pos = bk.pos, nrm = bk.norm, col = bk.col, idx = bk.idx;
      for (let t = 0; t < idx.length; t += 3) {
        const ia = idx[t] * 3, ib = idx[t + 1] * 3, ic = idx[t + 2] * 3;
        const pa = proj(pos[ia], pos[ia + 1], pos[ia + 2]);
        const pb = proj(pos[ib], pos[ib + 1], pos[ib + 2]);
        const pc = proj(pos[ic], pos[ic + 1], pos[ic + 2]);
        if (!pa || !pb || !pc) continue;
        // Backface cull in screen space (verify 100% solid winding!)
        const area = (pb[0] - pa[0]) * (pc[1] - pa[1]) - (pb[1] - pa[1]) * (pc[0] - pa[0]);
        if (area >= 0) continue; // screen Y is flipped, so CCW front faces have area < 0

        const x0 = Math.max(xOff, Math.floor(Math.min(pa[0], pb[0], pc[0])));
        const x1 = Math.min(xOff + vw - 1, Math.ceil(Math.max(pa[0], pb[0], pc[0])));
        const y0 = Math.max(0, Math.floor(Math.min(pa[1], pb[1], pc[1])));
        const y1 = Math.min(H - 1, Math.ceil(Math.max(pa[1], pb[1], pc[1])));
        const invA = 1 / area;

        for (let py = y0; py <= y1; py++) {
          for (let px = x0; px <= x1; px++) {
            const w0 = ((pb[0] - px) * (pc[1] - py) - (pb[1] - py) * (pc[0] - px)) * invA;
            const w1 = ((pc[0] - px) * (pa[1] - py) - (pc[1] - py) * (pa[0] - px)) * invA;
            const w2 = 1 - w0 - w1;
            if (w0 < 0 || w1 < 0 || w2 < 0) continue;
            const z = w0 * pa[2] + w1 * pb[2] + w2 * pc[2];
            const pi = py * W + px;
            if (z >= zbuf[pi]) continue;
            zbuf[pi] = z;

            const nx = w0 * nrm[ia] + w1 * nrm[ib] + w2 * nrm[ic];
            const ny = w0 * nrm[ia + 1] + w1 * nrm[ib + 1] + w2 * nrm[ic + 1];
            const nz = w0 * nrm[ia + 2] + w1 * nrm[ib + 2] + w2 * nrm[ic + 2];
            const nl = Math.hypot(nx, ny, nz) || 1;
            const Nx = nx / nl, Ny = ny / nl, Nz = nz / nl;
            const cr = w0 * col[ia] + w1 * col[ib] + w2 * col[ic];
            const cg = w0 * col[ia + 1] + w1 * col[ib + 1] + w2 * col[ic + 1];
            const cb = w0 * col[ia + 2] + w1 * col[ib + 2] + w2 * col[ic + 2];

            let fr, fg, fb;
            if (def.em > 0) {
              fr = cr * 1.45; fg = cg * 1.45; fb = cb * 1.45;
            } else {
              const d1 = Math.max(0, Nx * L1[0] + Ny * L1[1] + Nz * L1[2]);
              const d2 = Math.max(0, Nx * L2[0] + Ny * L2[1] + Nz * L2[2]);
              const vx = ex - (w0 * pos[ia] + w1 * pos[ib] + w2 * pos[ic]);
              const vy = ey - (w0 * pos[ia + 1] + w1 * pos[ib + 1] + w2 * pos[ic + 1]);
              const vz = ez - (w0 * pos[ia + 2] + w1 * pos[ib + 2] + w2 * pos[ic + 2]);
              const vl = Math.hypot(vx, vy, vz) || 1;
              const Vx = vx / vl, Vy = vy / vl, Vz = vz / vl;
              const hx = L1[0] + Vx, hy = L1[1] + Vy, hz = L1[2] + Vz;
              const hl = Math.hypot(hx, hy, hz) || 1;
              const ndh = Math.max(0, (Nx * hx + Ny * hy + Nz * hz) / hl);
              const spec = Math.pow(ndh, lerp(64, 8, def.rough)) * lerp(0.75, 0.08, def.rough);
              const rim = Math.pow(1 - Math.max(0, Nx * Vx + Ny * Vy + Nz * Vz), 3.0) * 0.35;
              const lR = 0.24 + d1 * 0.95 + d2 * 0.20, lG = 0.26 + d1 * 0.96 + d2 * 0.38, lB = 0.30 + d1 * 1.00 + d2 * 0.50;
              fr = cr * lR + spec + rim * 0.32;
              fg = cg * lG + spec + rim * 0.72;
              fb = cb * lB + spec + rim * 0.88;
            }
            // ACES-like filmic curve
            const tm = (x) => clamp01((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14));
            rgba[pi * 4] = tm(fr) * 255;
            rgba[pi * 4 + 1] = tm(fg) * 255;
            rgba[pi * 4 + 2] = tm(fb) * 255;
          }
        }
      }
    }
  }
  fs.writeFileSync(outPath, encodePNG(W, H, rgba));
}
