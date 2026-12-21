// ============================================================================
// SLEK Mars Bio-Horror Monsters Builder — Iteration 4 (Detailed Articulated Joints!)
// Every shoulder, elbow, wrist, hip, knee, hock/ankle, jaw hinge, and 2-segment
// clawed finger/toe features explicit overlapping armored joint cuffs, sculpted
// patella/olecranon/calcaneus joint plates, recessed sinew sockets & tendons!
// ============================================================================

import fs from 'fs';
import path from 'path';
import {
  PS2Model, TexCanvas, clamp, lerp, smoothstep, fbm2, noise2,
  vAdd, vSub, vScale, vDot, vCross, vNorm, vLerp, rotVec, renderTexturedTurnaroundPNG,
} from './ps2_engine.mjs';

const OUT_MODELS = 'd:/slek/game-demo-slek/assets/models';
const OUT_PREV = 'C:/Users/ch02e/.gemini/antigravity/brain/30edc53f-3562-493b-b180-2334d02507cf/scratch/ps2_previews';
fs.mkdirSync(OUT_MODELS, { recursive: true });
fs.mkdirSync(OUT_PREV, { recursive: true });

// ---- Seamless Periodic 2D Noise & Voronoi Cellular Helpers ----
function pNoise(u, v, freq) {
  const x = u * freq, y = v * freq;
  const ix = Math.floor(x), iy = Math.floor(y);
  const fx = x - ix, fy = y - iy;
  const sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy);
  const h = (a, b) => {
    const px = ((a % freq) + freq) % freq;
    const py = ((b % freq) + freq) % freq;
    let n = Math.imul(px, 374761393) + Math.imul(py, 668265263);
    n = (n ^ (n >>> 13)) * 1274126177;
    return ((n ^ (n >>> 16)) >>> 0) / 4294967296;
  };
  return lerp(lerp(h(ix, iy), h(ix + 1, iy), sx), lerp(h(ix, iy + 1), h(ix + 1, iy + 1), sx), sy);
}
function pFbm(u, v, baseFreq = 6, oct = 4) {
  let val = 0, amp = 0.5, f = baseFreq;
  for (let i = 0; i < oct; i++) { val += amp * pNoise(u, v, f); f *= 2; amp *= 0.5; }
  return val;
}
function pVoronoi(u, v, cells = 7) {
  const x = u * cells, y = v * cells;
  const ix = Math.floor(x), iy = Math.floor(y);
  let d1 = 9, d2 = 9;
  const h2 = (a, b, s) => {
    const px = ((a % cells) + cells) % cells;
    const py = ((b % cells) + cells) % cells;
    let n = Math.imul(px + s * 17, 374761393) + Math.imul(py + s * 31, 668265263);
    n = (n ^ (n >>> 13)) * 1274126177;
    return ((n ^ (n >>> 16)) >>> 0) / 4294967296;
  };
  for (let oy = -1; oy <= 1; oy++) {
    for (let ox = -1; ox <= 1; ox++) {
      const cx = ix + ox + 0.15 + 0.7 * h2(ix + ox, iy + oy, 1);
      const cy = iy + oy + 0.15 + 0.7 * h2(ix + ox, iy + oy, 2);
      const d = Math.hypot(x - cx, y - cy);
      if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
    }
  }
  return { d1, edge: d2 - d1 };
}

// ---- Reusable Painterly PS2 Horror Material Generators ----
function paintBasaltArmor(canvas, x0, y0, w, h, baseRGB, tintAccent, rustAmt = 0.22) {
  canvas.applyRegionFX(x0, y0, w, h, (u, v) => {
    const warp = pFbm(u + 0.11, v + 0.73, 5, 3) * 0.14;
    const n1 = pFbm(u + warp, v - warp * 0.7, 6, 4);
    const n2 = pFbm(u + 0.37, v + 0.61, 16, 4);
    const vor = pVoronoi(u + warp * 0.5, v + warp * 0.3, 5);
    const crack = smoothstep(0.015, 0.085, vor.edge + (n2 - 0.5) * 0.06);
    const scratch = smoothstep(0.75, 0.88, pFbm(u * 1.5, v * 0.35, 14, 3)) * 26;
    const pitting = smoothstep(0.72, 0.90, pFbm(u + 0.5, v + 0.2, 24, 2)) * -18;
    const k = lerp(0.68, 1.24, n1) * lerp(0.88, 1.12, n2) * lerp(0.56, 1.05, crack);
    let r = baseRGB[0] * k + scratch + pitting;
    let g = baseRGB[1] * k + scratch + pitting;
    let b = baseRGB[2] * k + scratch * 0.94 + pitting;
    if (rustAmt > 0) {
      const rm = smoothstep(0.56, 0.82, pFbm(u + 0.19, v + 0.43, 8, 4)) * rustAmt;
      r = lerp(r, tintAccent[0], rm); g = lerp(g, tintAccent[1], rm); b = lerp(b, tintAccent[2], rm);
    }
    return [r, g, b];
  });
}

function paintMuscleSinew(canvas, x0, y0, w, h, fleshRGB, darkRGB) {
  canvas.applyRegionFX(x0, y0, w, h, (u, v) => {
    const warp = pFbm(u, v, 6, 4) * 0.22;
    const fiber = Math.sin((u + warp) * Math.PI * 22) * 0.5 + 0.5;
    const fine = pFbm(u + 0.2, v + 0.4, 18, 3);
    const macro = pFbm(u, v, 5, 4);
    const tend = smoothstep(0.74, 0.94, fiber) * smoothstep(0.42, 0.82, macro);
    const bruise = smoothstep(0.58, 0.82, pFbm(u + 0.7, v + 0.3, 7, 3)) * 0.45;
    const m = fiber * 0.62 + macro * 0.24 + fine * 0.14;
    let r = lerp(darkRGB[0], fleshRGB[0], m);
    let g = lerp(darkRGB[1], fleshRGB[1], m);
    let b = lerp(darkRGB[2], fleshRGB[2], m);
    r = lerp(r, darkRGB[0] * 0.75, bruise);
    g = lerp(g, darkRGB[1] * 0.82, bruise);
    b = lerp(b, darkRGB[2] * 0.95, bruise);
    r = lerp(r, fleshRGB[0] * 1.38 + 20, tend * 0.42);
    g = lerp(g, fleshRGB[1] * 1.32 + 16, tend * 0.42);
    b = lerp(b, fleshRGB[2] * 1.28 + 15, tend * 0.42);
    return [r, g, b];
  });
}

function paintBoneClaw(canvas, x0, y0, w, h, bloodTip = true) {
  canvas.applyRegionFX(x0, y0, w, h, (u, v) => {
    const stria = pFbm(u * 2.5, v * 0.6, 8, 4);
    const k = lerp(0.74, 1.18, stria) * lerp(0.76, 1.06, 1 - v * 0.25);
    let r = 154 * k, g = 138 * k, b = 114 * k;
    if (bloodTip) {
      const bMask = smoothstep(0.42, 0.92, v + (stria - 0.5) * 0.32);
      r = lerp(r, 112, bMask * 0.92); g = lerp(g, 16, bMask * 0.92); b = lerp(b, 14, bMask * 0.92);
    } else {
      const dMask = smoothstep(0.55, 1.0, v);
      r *= lerp(1, 0.52, dMask); g *= lerp(1, 0.50, dMask); b *= lerp(1, 0.48, dMask);
    }
    return [r, g, b];
  });
}

// ---- 3D Interlocked Torus Chain Link ----
function addChainLink(model, matIdx, center, dir, normal, len, wid, tubeR, uvRect) {
  const yAx = vNorm(dir);
  const zAx = vNorm(vSub(normal, vScale(yAx, vDot(normal, yAx))));
  const xAx = vNorm(vCross(yAx, zAx));
  const toW = (lx, ly, lz) => vAdd(center, vAdd(vAdd(vScale(xAx, lx), vScale(yAx, ly)), vScale(zAx, lz)));
  const segs = 12, sides = 6;
  const rings = [];
  for (let i = 0; i <= segs; i++) {
    const a = (i / segs) * Math.PI * 2;
    const ca = Math.cos(a), sa = Math.sin(a);
    const lx = ca * wid * 0.5, ly = sa * len * 0.5;
    const tx = -sa * wid * 0.5, ty = ca * len * 0.5;
    const tLen = Math.hypot(tx, ty) || 1;
    const nx = ty / tLen, ny = -tx / tLen;
    const ring = [];
    for (let s = 0; s < sides; s++) {
      const b = (s / sides) * Math.PI * 2;
      ring.push(toW(lx + nx * Math.cos(b) * tubeR, ly + ny * Math.cos(b) * tubeR, Math.sin(b) * tubeR));
    }
    rings.push(ring);
  }
  model.addLoft(matIdx, rings, uvRect, { smooth: false, capStart: false, capEnd: false });
}

// ---- Sculpted Organic Muscular Limb Segment ----
function addMuscularSegment(model, matIdx, p0, p1, r0, rBelly, r1, uvRect, opts = {}) {
  const { sides = 10, smooth = true, bow = [0, 0, 0], rxMul = 1.0, rzMul = 1.0 } = opts;
  const nodes = [
    { p: p0, rx: r0 * rxMul, rz: r0 * rzMul },
    { p: vAdd(vLerp(p0, p1, 0.30), vScale(bow, 0.85)), rx: rBelly * rxMul, rz: rBelly * rzMul },
    { p: vAdd(vLerp(p0, p1, 0.68), vScale(bow, 0.70)), rx: lerp(rBelly, r1, 0.55) * rxMul, rz: lerp(rBelly, r1, 0.55) * rzMul },
    { p: p1, rx: r1 * rxMul, rz: r1 * rzMul },
  ];
  model.addTube(matIdx, nodes, sides, uvRect, { smooth });
}

// ---- DETAILED ARTICULATED BIO-MECHANICAL JOINT ASSEMBLY! ----
// Builds recessed ball-socket tendon core + dual overlapping beveled armor cuff collars
// + sculpted patella/olecranon/calcaneus outer cap + optional swept bone spur + inner flexor tendons!
function addArticulatedJoint(model, m, pos, prevPos, nextPos, radius, armorUV, fleshUV, boneUV, opts = {}) {
  const { spurLen = 0, capScale = 1.18, cuffDist = 1.35, hasTendons = true, sideAxis = null } = opts;
  const dPrev = vNorm(vSub(prevPos, pos));
  const dNext = vNorm(vSub(nextPos, pos));
  // Inner concave bend direction & outer convex armor cap direction!
  let inDir = vAdd(dPrev, dNext);
  const inLen = Math.hypot(inDir[0], inDir[1], inDir[2]);
  inDir = inLen > 0.08 ? vScale(inDir, 1 / inLen) : (sideAxis || [0, 0, 1]);
  const outDir = vScale(inDir, -1);

  // 1) Recessed muscular/cartilage pivot ball-socket core
  model.addEllipsoid(m, pos, [radius * 0.92, radius * 0.92, radius * 0.92], 10, 7, fleshUV, { smooth: true });

  // 2) Dual Overlapping Beveled Armor Cuff Collars gripping proximal & distal limb ends!
  const addCuff = (dir, rCuff) => {
    const c0 = vAdd(pos, vScale(dir, radius * 0.55));
    const c1 = vAdd(pos, vScale(dir, radius * cuffDist));
    const c2 = vAdd(pos, vScale(dir, radius * (cuffDist + 0.45)));
    model.addTube(m, [
      { p: c0, r: rCuff * 1.12 }, // Flared articulated cuff lip!
      { p: c1, r: rCuff * 1.18 },
      { p: c2, r: rCuff * 0.94 }, // Tapered cleanly into limb!
    ], 8, armorUV, { smooth: false });
  };
  addCuff(dPrev, radius * 0.96);
  addCuff(dNext, radius * 0.92);

  // 3) Sculpted Faceted Outer Joint Cap (Sleek Patella Knee-Cap / Olecranon Elbow Shield / Hock Cap!)
  const capCenter = vAdd(pos, vScale(outDir, radius * 0.62));
  model.addEllipsoid(m, capCenter, [radius * capScale * 0.72, radius * capScale * 0.78, radius * capScale * 0.72], 8, 6, armorUV, { smooth: false });
  // Tucked beveled side hinge condyle plates framing the articulated joint cleanly!
  const hingeAxis = vNorm(vCross(dPrev, dNext));
  if (Math.hypot(hingeAxis[0], hingeAxis[1], hingeAxis[2]) > 0.1) {
    for (const hs of [-1, 1]) {
      const hp = vAdd(pos, vScale(hingeAxis, hs * radius * 0.84));
      model.addEllipsoid(m, hp, [radius * 0.30, radius * 0.30, radius * 0.30], 6, 5, opts.useArmorCondyle ? armorUV : boneUV, { smooth: false });
    }
  }

  // 4) Optional Swept Olecranon / Knee / Heel Bone-Armor Spur!
  if (spurLen > 0) {
    const sTip = vAdd(capCenter, vAdd(vScale(outDir, spurLen), vScale(dPrev, spurLen * 0.32)));
    model.addBlade(m, capCenter, sTip, radius * 1.15, radius * 0.50, armorUV, { segs: 4 });
  }

  // 5) Exposed Sinew Tendon Flexor Cords spanning the inner bend crease!
  if (hasTendons && inLen > 0.18) {
    const tA = vAdd(vAdd(pos, vScale(dPrev, radius * 1.55)), vScale(inDir, radius * 0.55));
    const tB = vAdd(vAdd(pos, vScale(dNext, radius * 1.55)), vScale(inDir, radius * 0.55));
    const tMid = vAdd(pos, vScale(inDir, radius * 0.78));
    model.addTube(m, [
      { p: tA, r: radius * 0.24 },
      { p: tMid, r: radius * 0.20 },
      { p: tB, r: radius * 0.24 },
    ], 6, fleshUV);
  }
}

// ---- DETAILED 2-SEGMENT ARTICULATED CLAW / FINGER / TALON WITH KNUCKLE JOINTS! ----
function addArticulatedClaw(model, m, knucklePos, midPos, tipPos, rBase, armorUV, boneUV, fleshUV) {
  // 1) Armored metacarpal/carpal knuckle socket
  model.addEllipsoid(m, knucklePos, [rBase * 1.35, rBase * 1.25, rBase * 1.35], 7, 5, armorUV, { smooth: false });
  // 2) Proximal bony finger segment (knuckle -> middle joint)
  model.addTube(m, [
    { p: knucklePos, r: rBase * 1.05 },
    { p: vLerp(knucklePos, midPos, 0.5), r: rBase * 0.88 },
    { p: midPos, r: rBase * 1.02 },
  ], 7, fleshUV);
  // 3) Distinct articulated middle knuckle joint cap!
  model.addEllipsoid(m, midPos, [rBase * 1.18, rBase * 1.12, rBase * 1.18], 7, 5, armorUV, { smooth: false });
  // 4) Curved razor bone claw/sickle emerging from the middle joint sheath!
  const bend = vScale(vNorm(vSub(midPos, knucklePos)), rBase * 2.2);
  model.addBlade(m, midPos, tipPos, rBase * 2.1, rBase * 1.05, boneUV, { bend, segs: 5 });
}

// ============================================================================
// 1. RUNNER S-01 ("Tiller", ~0.94m crouched)
// ============================================================================
function createRunnerMaterial() {
  const atlas = new TexCanvas(1024, 1024, [48, 46, 48]);
  paintBasaltArmor(atlas, 0, 0, 512, 512, [64, 62, 66], [108, 62, 46], 0.16);
  paintMuscleSinew(atlas, 512, 0, 512, 512, [118, 72, 74], [46, 30, 34]);

  atlas.applyRegionFX(0, 512, 512, 188, (u, v) => {
    const stripe = Math.sin((u * 12 + v * 2.2) * Math.PI) > 0;
    const gr = pFbm(u, v, 10, 4);
    const chip = smoothstep(0.66, 0.84, gr);
    const br = stripe ? 204 : 26, bg = stripe ? 162 : 26, bb = stripe ? 32 : 28;
    const k = lerp(0.76, 1.08, gr);
    return [lerp(br * k, 84, chip * 0.52), lerp(bg * k, 76, chip * 0.52), lerp(bb * k, 68, chip * 0.52)];
  });
  paintBoneClaw(atlas, 0, 700, 512, 324, true);

  paintBasaltArmor(atlas, 512, 512, 256, 256, [68, 66, 70], [108, 62, 46], 0.12);
  atlas.paintStencilText('S-01', 540, 608, 8.8, [228, 224, 214], 0.92);

  atlas.applyRegionFX(768, 512, 256, 256, (u, v) => {
    const n = pFbm(u, v, 8, 3);
    return [lerp(42, 78, n), lerp(14, 26, n), lerp(16, 28, n)];
  });
  atlas.applyRegionFX(512, 768, 512, 256, (u, v) => {
    const d = Math.hypot((u - 0.5) * 2, (v - 0.5) * 2);
    const core = Math.pow(clamp(1 - d, 0, 1), 1.3);
    return [lerp(130, 255, core), lerp(14, 130, core * core), lerp(10, 38, core * core)];
  });

  return {
    name: 'Runner_S01_PBR',
    albedo: atlas,
    normal: atlas.deriveNormalMap(1.8),
    orm: atlas.deriveORM((u, v) => {
      if (u < 0.5 && v < 0.5) return [0.88, 0.62, 0.18];
      if (u >= 0.5 && v < 0.5) return [0.86, 0.54, 0.02];
      if (u < 0.5 && v >= 0.5 && v < 0.68) return [0.90, 0.48, 0.34];
      if (u < 0.5 && v >= 0.68) return [0.88, 0.32, 0.05];
      if (u >= 0.5 && v >= 0.75) return [1.0, 0.12, 0.0];
      return [0.88, 0.60, 0.18];
    }),
    emissive: atlas.deriveEmissive((u, v, r, g, b) => {
      if (u >= 0.505 && v >= 0.755) return [r, g * 0.85, b * 0.45];
      return [0, 0, 0];
    }),
    emissiveFactor: [2.2, 0.75, 0.30],
  };
}

export function buildRunnerS01() {
  const model = new PS2Model('Runner_S01');
  const m = model.addMaterial(createRunnerMaterial());

  const armorUV   = [0.02, 0.02, 0.48, 0.48];
  const fleshUV   = [0.52, 0.02, 0.98, 0.48];
  const collarUV  = [0.02, 0.51, 0.48, 0.67];
  const clawUV    = [0.02, 0.70, 0.48, 0.99];
  const mawUV     = [0.77, 0.52, 0.98, 0.73];
  const eyeUV     = [0.54, 0.78, 0.96, 0.97];

  // 1) Coiled Sleek Predatory Spine, Gaunt Ribcage & Sculpted Muscular Pelvis/Haunch!
  model.setPart('torso');
  // Helper curve of Runner's exact arched back spine so carapace plates hug the body 100% seamlessly!
  const spineAt = (t) => {
    // t=0: pelvis rear (z=-0.46), t=1: front thorax/neck (z=0.32)
    const z = lerp(-0.46, 0.32, t);
    const y = 0.51 + Math.sin(t * Math.PI * 0.86) * 0.19 + t * 0.08;
    const rx = lerp(0.092, 0.132, smoothstep(0.15, 0.78, t)) * lerp(1.0, 0.62, smoothstep(0.82, 1.0, t))
             - 0.026 * Math.exp(-Math.pow((t - 0.30) / 0.14, 2)); // predatory pinched waist!
    const ry = rx * 1.04;
    return { z, y, rx, ry };
  };
  const torsoNodes = [];
  for (let i = 0; i <= 10; i++) {
    const sp = spineAt(i / 10);
    torsoNodes.push({ p: [0, sp.y, sp.z], rx: sp.rx, rz: sp.ry });
  }
  torsoNodes.push({ p: [0, 0.67, 0.45], rx: 0.060, rz: 0.064 });
  model.addTube(m, torsoNodes, 14, fleshUV);

  // Sculpted Armored Pelvic Haunch / Glute Shell (smooth anatomical rear rounding — ZERO flat cut-off butt!)
  model.addEllipsoid(m, [0, 0.525, -0.445], [0.114, 0.106, 0.135], 12, 8, armorUV, { smooth: false, rot: [-0.24, 0, 0] });

  // Sculpted Protruding Rib Ridges hugging the gaunt flanks
  for (let i = 0; i < 6; i++) {
    const sp = spineAt(lerp(0.32, 0.76, i / 5));
    for (const s of [-1, 1]) {
      model.addTube(m, [
        { p: [s * 0.03, sp.y + sp.ry * 0.55, sp.z], r: 0.013 },
        { p: [s * (sp.rx * 1.06), sp.y + 0.01, sp.z + 0.02], r: 0.014 },
        { p: [s * (sp.rx * 0.72), sp.y - sp.ry * 0.76, sp.z + 0.04], r: 0.011 },
        { p: [s * 0.02, sp.y - sp.ry * 0.96, sp.z + 0.05], r: 0.009 },
      ], 6, fleshUV);
    }
  }

  // 2) FORM-FITTING OVERLAPPING DORSAL BASALT CARAPACE SHELLS (Hug the Spine Tightly — ZERO Floating Roof Panels!)
  // Built directly from spineAt(t) so every overlapping basalt armor plate wraps the arched thorax like a real armored beast!
  const segRanges = [
    { t0: 0.96, t1: 0.68, lift: 0.024, span: 1.06 }, // Sweeps seamlessly right up behind yellow-black hazard collar!
    { t0: 0.72, t1: 0.48, lift: 0.020, span: 0.98 },
    { t0: 0.52, t1: 0.30, lift: 0.018, span: 0.90 },
    { t0: 0.34, t1: 0.14, lift: 0.016, span: 0.82 },
    { t0: 0.19, t1: 0.00, lift: 0.014, span: 0.78 },
  ];
  for (let pIdx = 0; pIdx < segRanges.length; pIdx++) {
    const sr = segRanges[pIdx];
    const g = [], u = [];
    for (let r = 0; r <= 3; r++) {
      const tr = r / 3; // 0 = front tucked edge, 1 = rear swept-back overlapping lip!
      const sp = spineAt(lerp(sr.t0, sr.t1, tr));
      // Rear edge flares subtly outward/upward like organic pangolin/xenomorph chitin shingles!
      const shingleFlare = 1.0 + 0.11 * tr * tr;
      const row = [], uRow = [];
      for (let c = 0; c <= 8; c++) {
        const tc = c / 8;
        const ang = (tc - 0.5) * Math.PI * sr.span; // wraps smoothly around upper torso arc!
        const x = Math.sin(ang) * (sp.rx + 0.018) * shingleFlare;
        const ridge = Math.exp(-Math.pow((tc - 0.5) / 0.16, 2)) * (0.012 + 0.026 * tr); // sleek integrated dorsal keel!
        const y = sp.y + Math.cos(ang) * (sp.ry + sr.lift) * shingleFlare + ridge;
        const z = sp.z - Math.abs(Math.sin(ang)) * 0.032 - tr * 0.015;
        row.push([x, y, z]);
        uRow.push([lerp(armorUV[0], armorUV[2], tc), lerp(armorUV[1], armorUV[3], tr)]);
      }
      g.push(row); u.push(uRow);
    }
    const spMid = spineAt((sr.t0 + sr.t1) * 0.5);
    model.addSolidShell(m, g, u, 0.014, { smooth: false, refCenter: [0, spMid.y - 0.05, spMid.z] });
  }
  // Sleek Swept-Back Low-Profile Dorsal Spine Fins flowing seamlessly down the center keel
  for (let i = 0; i < 4; i++) {
    const sp = spineAt(lerp(0.74, 0.18, i / 3));
    model.addBlade(m, [0, sp.y + sp.ry + 0.02, sp.z], [0, sp.y + sp.ry + 0.068 - i * 0.008, sp.z - 0.115], 0.048, 0.014, armorUV);
  }
  // Crisp contoured "S-01" armor badge FUSED FLUSH directly into the front carapace shell (ZERO floating gap!)
  for (const s of [-1, 1]) {
    const spF = spineAt(0.84), spB = spineAt(0.70);
    // Exact carapace surface coordinates from segRanges[0] (lift=0.024, ang≈±0.28..0.68) with +0.002m proud outer face & 0.024m solid inward base!
    const idG = [
      [[s * (spF.rx * 0.44 + 0.010), spF.y + spF.ry * 0.90 + 0.022, spF.z], [s * (spB.rx * 0.44 + 0.010), spB.y + spB.ry * 0.90 + 0.026, spB.z]],
      [[s * (spF.rx * 0.92 + 0.016), spF.y + spF.ry * 0.56 + 0.010, spF.z - 0.01], [s * (spB.rx * 0.92 + 0.016), spB.y + spB.ry * 0.56 + 0.014, spB.z - 0.01]],
    ];
    const idU = s === 1
      ? [[[0.515, 0.545], [0.735, 0.545]], [[0.515, 0.705], [0.735, 0.705]]]
      : [[[0.735, 0.545], [0.515, 0.545]], [[0.735, 0.705], [0.515, 0.705]]];
    model.addSolidShell(m, idG, idU, 0.024, { smooth: false, refCenter: [0, spF.y - 0.04, spF.z] });
  }

  // 2B) LONG PREDATORY ARTICULATED SEGMENTED TAIL WITH DORSAL BASALT SCALES & RAZOR BLADE TIP!
  model.setPart('tail');
  const tailPts = [
    { p: [0, 0.515, -0.49], r: 0.068 },
    { p: [0, 0.485, -0.63], r: 0.052 },
    { p: [0, 0.445, -0.78], r: 0.040 },
    { p: [0, 0.435, -0.94], r: 0.030 },
    { p: [0, 0.468, -1.09], r: 0.022 },
    { p: [0, 0.535, -1.21], r: 0.015 },
    { p: [0, 0.605, -1.29], r: 0.009 },
  ];
  model.addTube(m, tailPts.map(tp => ({ p: tp.p, rx: tp.r, rz: tp.r * 1.05 })), 10, fleshUV);
  // 6 Overlapping Segmented Basalt Armor Tail Rings + Swept Tail Spine Finlets!
  for (let i = 0; i < tailPts.length - 1; i++) {
    const a = tailPts[i], b = tailPts[i + 1];
    const mid = vLerp(a.p, b.p, 0.5);
    const rSeg = lerp(a.r, b.r, 0.5);
    model.addTube(m, [
      { p: vLerp(a.p, b.p, 0.15), rx: rSeg * 1.12, rz: rSeg * 1.18 },
      { p: vLerp(a.p, b.p, 0.85), rx: rSeg * 1.24, rz: rSeg * 1.30 },
    ], 8, armorUV, { smooth: false });
    // Swept dorsal tail spine scale
    model.addBlade(m, vAdd(mid, [0, rSeg * 0.9, 0]), vAdd(mid, [0, rSeg * 2.2 + 0.015, -0.055]), rSeg * 1.35, rSeg * 0.45, armorUV);
  }
  // Razor Blood-Tipped Bone Tail Stinger / Scythe Blade!
  const tEnd = tailPts[tailPts.length - 1].p;
  model.addBlade(m, vAdd(tEnd, [0, 0, 0.02]), [0, 0.695, -1.42], 0.036, 0.012, clawUV, { bend: [0, 0.02, -0.02], segs: 5 });

  // 3) Weathered Yellow-Black Hazard Collar + Neck Tendon Straps
  model.setPart('neck');
  const colRings = [];
  for (let i = 0; i <= 3; i++) {
    const t = i / 3, z = lerp(0.29, 0.36, t), y = lerp(0.69, 0.68, t);
    const rMod = i === 1 || i === 2 ? 1.07 : 0.98;
    colRings.push(Array.from({ length: 14 }, (_, s) => {
      const a = (s / 14) * Math.PI * 2;
      return [Math.sin(a) * 0.084 * rMod, y + Math.cos(a) * 0.090 * rMod, z + Math.cos(a) * 0.022];
    }));
  }
  model.addLoft(m, colRings, collarUV, { smooth: false });
  model.addBevelBox(m, [0, 0.58, 0.33], [0.022, 0.036, 0.015], [0.2, 0, 0], 0.004, armorUV);

  // 4) Wedge Arthropod Skull + Jaw Hinge Condyles + 5 Glowing Crimson Eyes/Side + Split Fanged Jaws!
  model.setPart('head');
  model.addTube(m, [
    { p: [0, 0.69, 0.37], rx: 0.088, rz: 0.088 },
    { p: [0, 0.70, 0.49], rx: 0.086, rz: 0.080 },
    { p: [0, 0.67, 0.62], rx: 0.064, rz: 0.052 },
    { p: [0, 0.63, 0.72], rx: 0.036, rz: 0.028 },
  ], 8, armorUV, { smooth: false });

  const eyeLayout = [
    [0.075, 0.714, 0.500, 0.012], [0.078, 0.690, 0.535, 0.014],
    [0.072, 0.665, 0.566, 0.012], [0.064, 0.700, 0.580, 0.011], [0.055, 0.676, 0.618, 0.011],
  ];
  for (const s of [-1, 1]) {
    for (const [ex, ey, ez, er] of eyeLayout) {
      model.addEllipsoid(m, [s * ex, ey, ez], [er * 0.75, er, er * 1.15], 8, 6, eyeUV);
    }
    // Clear Articulated Mandible Jaw Hinge Joint!
    model.addEllipsoid(m, [s * 0.062, 0.615, 0.455], [0.024, 0.024, 0.026], 8, 6, armorUV, { smooth: false });
  }
  model.setPart('jaw');
  model.addTube(m, [
    { p: [0, 0.62, 0.44], rx: 0.052, rz: 0.038 },
    { p: [0, 0.58, 0.55], rx: 0.038, rz: 0.026 },
  ], 8, mawUV);
  for (const s of [-1, 1]) {
    model.addTube(m, [
      { p: [s * 0.048, 0.60, 0.45], r: 0.020 },
      { p: [s * 0.054, 0.54, 0.58], r: 0.016 },
      { p: [s * 0.030, 0.53, 0.69], r: 0.010 },
    ], 6, armorUV, { smooth: false });
    for (let f = 0; f < 4; f++) {
      const fz = 0.54 + f * 0.040, fx = s * (0.048 - f * 0.009);
      model.addBlade(m, [fx, 0.635 - f * 0.010, fz], [fx * 0.88, 0.585 - f * 0.008, fz + 0.012], 0.013, 0.007, clawUV);
      model.addBlade(m, [fx * 0.85, 0.538, fz - 0.008], [fx * 0.72, 0.578, fz + 0.012], 0.012, 0.007, clawUV);
    }
  }

  // 5) PREDATORY FORELIMBS WITH FULL ARTICULATED SHOULDER, ELBOW, WRIST & 2-SEGMENT SICKLE CLAW KNUCKLES!
  for (const s of [-1, 1]) {
    model.setPart(s > 0 ? 'arm_L' : 'arm_R');
    const sh = [s * 0.165, 0.66, 0.16];
    const el = [s * 0.215, 0.43, -0.02];
    const wr = [s * 0.240, 0.24, 0.29];

    // Armored Shoulder Ball-Socket + Deltoid Shield
    addArticulatedJoint(model, m, sh, [s * 0.08, 0.68, 0.16], el, 0.054, armorUV, fleshUV, clawUV, { capScale: 1.24, spurLen: 0.04, useArmorCondyle: true });
    addMuscularSegment(model, m, sh, el, 0.048, 0.042, 0.036, fleshUV, { bow: [s * 0.015, 0, -0.01] });

    // Detailed Articulated Elbow Joint (overlapping cuffs + swept olecranon blade + flexor tendon!)
    addArticulatedJoint(model, m, el, sh, wr, 0.042, armorUV, fleshUV, clawUV, { spurLen: 0.115, capScale: 1.24 });
    addMuscularSegment(model, m, el, wr, 0.038, 0.035, 0.028, fleshUV, { bow: [s * 0.01, -0.01, 0.01] });
    // Dorsal Armored Forearm Plate
    model.addTube(m, [
      { p: vLerp(el, wr, 0.20), rx: 0.038, rz: 0.044 },
      { p: vLerp(el, wr, 0.60), rx: 0.032, rz: 0.036 },
      { p: vLerp(el, wr, 0.88), rx: 0.025, rz: 0.028 },
    ], 6, armorUV, { smooth: false });

    // Detailed Articulated Carpal Wrist Joint!
    const palmP = [s * 0.246, 0.185, 0.345];
    addArticulatedJoint(model, m, wr, el, palmP, 0.032, armorUV, fleshUV, clawUV, { capScale: 1.15, cuffDist: 1.1 });
    model.addTube(m, [{ p: wr, rx: 0.030, rz: 0.028 }, { p: palmP, rx: 0.036, rz: 0.024 }], 8, fleshUV);

    // 2-Segment Articulated Blood-Drenched Bone Sickle Digging Claws + Inner Dewclaw!
    addArticulatedClaw(model, m,
      vAdd(palmP, [s * 0.020, -0.01, 0.01]), [s * 0.285, 0.135, 0.43], [s * 0.295, 0.00, 0.49], 0.016, armorUV, clawUV, fleshUV);
    addArticulatedClaw(model, m,
      vAdd(palmP, [-s * 0.018, -0.01, 0.01]), [s * 0.220, 0.140, 0.46], [s * 0.210, 0.00, 0.55], 0.015, armorUV, clawUV, fleshUV);
    addArticulatedClaw(model, m,
      vAdd(palmP, [-s * 0.026, -0.02, -0.02]), [s * 0.185, 0.115, 0.36], [s * 0.155, 0.04, 0.38], 0.011, armorUV, clawUV, fleshUV);
  }

  // 6) COILED DIGITIGRADE HIND LEGS WITH ARTICULATED HIP, PATELLA KNEE, CALCANEUS HOCK & TOE KNUCKLES!
  for (const s of [-1, 1]) {
    model.setPart(s > 0 ? 'leg_L' : 'leg_R');
    const hip = [s * 0.125, 0.51, -0.40];
    const knee = [s * 0.185, 0.35, -0.22];
    const hock = [s * 0.175, 0.20, -0.50];
    const foot = [s * 0.178, 0.038, -0.34];

    addArticulatedJoint(model, m, hip, [0, 0.52, -0.42], knee, 0.062, armorUV, fleshUV, clawUV, { capScale: 1.18, useArmorCondyle: true });
    addMuscularSegment(model, m, hip, knee, 0.068, 0.066, 0.050, armorUV, { sides: 8, smooth: false });
    addArticulatedJoint(model, m, knee, hip, hock, 0.048, armorUV, fleshUV, clawUV, { capScale: 1.25, spurLen: 0.055 });
    addMuscularSegment(model, m, knee, hock, 0.044, 0.040, 0.030, fleshUV, { sides: 8, smooth: true });
    addArticulatedJoint(model, m, hock, knee, foot, 0.036, armorUV, fleshUV, clawUV, { capScale: 1.20, spurLen: 0.070 });
    addMuscularSegment(model, m, hock, foot, 0.030, 0.028, 0.030, armorUV, { sides: 8, smooth: false });
    addArticulatedJoint(model, m, foot, hock, [foot[0], 0.02, foot[2] + 0.12], 0.028, armorUV, fleshUV, clawUV, { capScale: 1.1, hasTendons: false });
    for (const to of [-0.030, 0, 0.030]) {
      addArticulatedClaw(model, m,
        [foot[0] + to * 0.5, 0.034, foot[2] + 0.02],
        [foot[0] + to * 1.0, 0.028, foot[2] + 0.075],
        [foot[0] + to * 1.4, 0.00, foot[2] + 0.14], 0.011, armorUV, clawUV, fleshUV);
    }
  }

  model.ground(true);
  const stats = model.exportGLB(path.join(OUT_MODELS, 'runner_s01.glb'));
  const prevPath = path.join(OUT_PREV, 'runner_s01_ps2.png');
  renderTexturedTurnaroundPNG(model, prevPath, {
    views: [
      { yaw: 0.0,   pitch: 0.10, target: [0, 0.44, -0.05], dist: 2.05, fov: 38 },
      { yaw: 1.18,  pitch: 0.14, target: [0, 0.46, -0.28], dist: 2.35, fov: 38 }, // Full side-3/4 showing sculpted carapace, pelvis & tail!
      { yaw: 2.35,  pitch: 0.16, target: [0, 0.48, -0.60], dist: 1.65, fov: 38 }, // Rear-3/4 close-up verifying pelvis & segmented tail!
    ],
  });
  console.log(`Built runner_s01.glb: ${stats.tris} tris, ${stats.verts} verts, height=${stats.size[1].toFixed(3)}m`);
  return { stats, prevPath };
}

// ============================================================================
// 2. SPITTER S-02 ("Fermenter", ~1.62m) + ACID GLOB
// ============================================================================
function createSpitterMaterial() {
  const atlas = new TexCanvas(1024, 1024, [44, 48, 42]);

  // TL [0..512, 0..512]: Seamless Cellular Bubbling Luminous Chartreuse Acid Sac
  atlas.applyRegionFX(0, 0, 512, 512, (u, v) => {
    const v1 = pVoronoi(u, v, 8);
    const v2 = pVoronoi(u + 0.23, v + 0.47, 16);
    const n = pFbm(u, v, 6, 4);
    const bubble = Math.pow(clamp(1 - v1.d1 * 1.15, 0, 1), 1.35);
    const subBub = Math.pow(clamp(1 - v2.d1 * 1.2, 0, 1), 1.6) * 0.35;
    const vein = smoothstep(0.03, 0.16, v1.edge);
    const glow = clamp(bubble * 0.85 + subBub + n * 0.20, 0, 1) * lerp(0.58, 1.06, vein);
    return [lerp(52, 224, glow), lerp(88, 255, Math.pow(glow, 0.78)), lerp(18, 84, glow * glow)];
  });

  paintBasaltArmor(atlas, 512, 0, 512, 512, [68, 72, 58], [104, 114, 62], 0.28);
  paintMuscleSinew(atlas, 0, 512, 512, 512, [96, 86, 74], [38, 36, 32]);

  paintBasaltArmor(atlas, 512, 512, 256, 256, [72, 74, 62], [104, 114, 62], 0.18);
  atlas.paintStencilText('S-02', 540, 608, 8.8, [226, 228, 214], 0.92);

  atlas.applyRegionFX(768, 512, 128, 256, (u, v) => {
    const gr = pFbm(u, v, 10, 4);
    const patina = smoothstep(0.62, 0.85, pFbm(u + 0.4, v + 0.2, 8, 3));
    return [lerp(lerp(116, 174, gr), 76, patina * 0.45), lerp(lerp(78, 124, gr), 118, patina * 0.45), lerp(lerp(42, 68, gr), 88, patina * 0.45)];
  });
  atlas.applyRegionFX(896, 512, 128, 256, (u, v) => {
    const rib = Math.sin(v * Math.PI * 22) * 0.5 + 0.5;
    const k = lerp(0.70, 1.18, rib);
    return [34 * k, 38 * k, 40 * k];
  });
  atlas.applyRegionFX(512, 768, 256, 256, (u, v) => {
    const d = Math.hypot((u - 0.5) * 2, (v - 0.5) * 2);
    const core = Math.pow(clamp(1 - d, 0, 1), 1.15);
    return [lerp(130, 238, core), lerp(218, 255, core), lerp(22, 118, core)];
  });
  paintBoneClaw(atlas, 768, 768, 256, 256, false);

  return {
    name: 'Spitter_S02_PBR',
    albedo: atlas,
    normal: atlas.deriveNormalMap(1.7),
    orm: atlas.deriveORM((u, v) => {
      if (u < 0.5 && v < 0.5) return [0.98, 0.16, 0.0];
      if (u >= 0.5 && v < 0.5) return [0.88, 0.58, 0.14];
      if (u >= 0.75 && u < 0.875 && v >= 0.5 && v < 0.75) return [0.88, 0.42, 0.74];
      if (u >= 0.5 && u < 0.75 && v >= 0.75) return [1.0, 0.10, 0.0];
      return [0.88, 0.58, 0.05];
    }),
    emissive: atlas.deriveEmissive((u, v, r, g, b) => {
      if (u < 0.495 && v < 0.495) {
        const glow = clamp((g - 85) / 170, 0, 1);
        return [r * glow * 0.65, g * glow * 0.92, b * glow * 0.25];
      }
      if (u >= 0.505 && u < 0.745 && v >= 0.755) return [r, g, b * 0.55];
      return [0, 0, 0];
    }),
    emissiveFactor: [1.0, 1.38, 0.45],
  };
}

export function buildSpitterS02() {
  const model = new PS2Model('Spitter_S02');
  const mat = createSpitterMaterial();
  const m = model.addMaterial(mat);

  const sacUV   = [0.02, 0.02, 0.48, 0.48];
  const shellUV = [0.52, 0.02, 0.98, 0.48];
  const fleshUV = [0.02, 0.52, 0.48, 0.98];
  const valveUV = [0.76, 0.52, 0.87, 0.73];
  const hoseUV  = [0.88, 0.52, 0.99, 0.73];
  const eyeUV   = [0.53, 0.78, 0.73, 0.97];
  const boneUV  = [0.77, 0.78, 0.98, 0.98];

  // 1) Sleek Hunched Bipedal Spine & Natural Low-Profile Muscular Neck (ZERO tall bulging neck hump!)
  model.setPart('torso');
  const spSpineAt = (t) => {
    // t=0: lower pelvis (y=0.66, z=-0.10) -> t=1: sleek hunched shoulder/nape (y=1.26, z=0.05)
    const y = lerp(0.66, 1.26, t) + Math.sin(t * Math.PI) * 0.04;
    const z = lerp(-0.10, 0.05, t) - Math.sin(t * Math.PI) * 0.09;
    const rx = lerp(0.165, 0.212, smoothstep(0.05, 0.68, t)) * lerp(1.0, 0.64, smoothstep(0.76, 1.0, t));
    const rz = lerp(0.145, 0.190, smoothstep(0.05, 0.68, t)) * lerp(1.0, 0.62, smoothstep(0.76, 1.0, t));
    return { y, z, rx, rz };
  };
  const spTorsoNodes = [];
  for (let i = 0; i <= 10; i++) {
    const sp = spSpineAt(i / 10);
    spTorsoNodes.push({ p: [0, sp.y, sp.z], rx: sp.rx, rz: sp.rz });
  }
  // Smooth organic forward-curving muscular neck (stays LOW & sleek right into the skull base!)
  spTorsoNodes.push({ p: [0, 1.24, 0.14], rx: 0.098, rz: 0.092 });
  spTorsoNodes.push({ p: [0, 1.24, 0.22], rx: 0.088, rz: 0.084 });
  model.addTube(m, spTorsoNodes, 18, fleshUV, { smooth: true });
  // Twin sculpted sternocleidomastoid neck tendon cords curving cleanly under jaw into upper thorax!
  for (const s of [-1, 1]) {
    model.addTube(m, [
      { p: [s * 0.055, 1.22, 0.24], r: 0.020 },
      { p: [s * 0.075, 1.20, 0.14], r: 0.022 },
      { p: [s * 0.115, 1.16, 0.04], r: 0.018 },
    ], 8, fleshUV, { smooth: true });
  }

  // 2) HUGE HIGH-RISING GLOWING GREEN CELLULAR ACID SAC (Fills entire ribcage almost up to top rib!)
  model.setPart('acid_sac');
  const sacC = [0, 0.93, 0.145];
  const sacR = [0.222, 0.305, 0.215]; // Reaches y = 1.235 right up inside the upper ribcage!
  model.addEllipsoid(m, sacC, sacR, 26, 18, sacUV, {
    smooth: true,
    rot: [0, Math.PI, 0],
    deform: (x, y, z, tu, tv) => {
      // Pear-shaped organic acid bladder: slightly fuller below, softly tapered into upper chest ribs!
      const pearW = y > 0 ? lerp(1.0, 0.80, clamp(y / sacR[1], 0, 1)) : 1.05;
      const bub = 1.0 + 0.032 * Math.sin(tu * Math.PI * 10) * Math.sin(tv * Math.PI * 8);
      return [x * pearW * bub, y * bub, z * pearW * bub];
    },
  });

  // 5 Pairs of Tight Skeletal Cage Ribs — HUGGING RIGHT AGAINST THE GREEN ACID SAC SURFACE (ZERO CLIP, ZERO FLOAT GAP!)
  model.setPart('torso');
  // Computes exact deformed sac surface radius at each height so every rib wraps tightly like cage bars holding the sac in!
  const hugSac = (pt, offsetMeters = 0.014) => {
    const dyNorm = (pt[1] - sacC[1]) / sacR[1];
    const pearW = dyNorm > 0 ? lerp(1.0, 0.80, clamp(dyNorm, 0, 1)) : 1.05;
    // Account for max bubble ridge (+3.2%) + half rib radius so rib sits flush ON the sac without clipping inside!
    const effRx = sacR[0] * pearW * 1.035 + offsetMeters;
    const effRy = sacR[1] * 1.035 + offsetMeters;
    const effRz = sacR[2] * pearW * 1.035 + offsetMeters;
    const dx = (pt[0] - sacC[0]) / effRx;
    const dy = (pt[1] - sacC[1]) / effRy;
    const dz = (pt[2] - sacC[2]) / effRz;
    const d = Math.hypot(dx, dy, dz);
    if (d > 1e-4) {
      // Snap rib points hugging the front/side sac right onto d = 1.01 (tight protective skeletal cage!)
      const targetD = d < 1.01 ? 1.01 : lerp(d, 1.01, 0.72);
      const k = targetD / d;
      return [sacC[0] + dx * k * effRx, sacC[1] + dy * k * effRy, sacC[2] + dz * k * effRz];
    }
    return pt;
  };
  for (let i = 0; i < 5; i++) {
    const tRib = i / 4; // 0 = top rib (y=1.20) -> 4 = lower cage rib (y=0.86)
    const ry = lerp(1.20, 0.86, tRib);
    const rw = lerp(0.205, 0.250, Math.sin(tRib * Math.PI * 0.75));
    // Rib tips curve inward across the front of the glowing green sac to physically cage it in!
    const tipX = lerp(0.048, 0.135, tRib);
    for (const s of [-1, 1]) {
      const p0 = [s * 0.08, ry + 0.01, -0.09]; // Anchored cleanly in spine/carapace
      const p1 = hugSac([s * rw, ry, 0.05], 0.015);
      const p2 = hugSac([s * (rw * 0.90), ry - 0.02, 0.21], 0.015);
      const p3 = hugSac([s * tipX, ry - 0.04, 0.34], 0.014);
      const smoothPts = [
        p0,
        hugSac(vLerp(p0, p1, 0.58), 0.014),
        p1,
        hugSac(vLerp(p1, p2, 0.50), 0.015),
        p2,
        hugSac(vLerp(p2, p3, 0.50), 0.015),
        p3,
      ];
      model.addTube(m, smoothPts.map((p, idx) => ({
        p, r: lerp(0.017, 0.010, idx / (smoothPts.length - 1)),
      })), 8, fleshUV, { smooth: true });
    }
  }

  // 3) Rusted Brass Sampling Valve, 3D Wheel & Torn Rubber Hose (seated snugly on lower-front of raised sac!)
  model.setPart('acid_sac');
  const vBase = [0.095, 0.84, 0.352], vTip = [0.145, 0.81, 0.436];
  model.addEllipsoid(m, vAdd(vBase, [-0.01, 0, -0.02]), [0.052, 0.052, 0.032], 12, 8, fleshUV, { smooth: true });
  model.addTube(m, [
    { p: vAdd(vBase, [-0.01, 0, -0.03]), r: 0.040 }, { p: vBase, r: 0.034 }, { p: vTip, r: 0.024 },
  ], 12, valveUV, { smooth: true });
  const wheelC = [0.132, 0.868, 0.410];
  model.addTube(m, [{ p: vLerp(vBase, vTip, 0.65), r: 0.008 }, { p: wheelC, r: 0.008 }], 8, valveUV);
  addChainLink(model, m, wheelC, [0, 0, 1], [0, 1, 0], 0.076, 0.076, 0.008, valveUV);
  model.addTube(m, [
    { p: vTip, r: 0.017 }, { p: [0.165, 0.74, 0.456], r: 0.016 },
    { p: [0.168, 0.61, 0.444], r: 0.015 }, { p: [0.155, 0.47, 0.416], r: 0.014 },
  ], 10, hoseUV, { smooth: true });

  // 4) SINGLE-LAYER FORM-FITTING OVERLAPPING CARAPACE PLATES (Hug sleek low-profile nape & spine!)
  model.setPart('torso');
  const spSegs = [
    { t0: 1.00, t1: 0.76, lift: 0.024, span: 1.14 }, // Sleek nape carapace cowl (no tall pyramid hump!)
    { t0: 0.81, t1: 0.56, lift: 0.022, span: 1.08 },
    { t0: 0.62, t1: 0.37, lift: 0.020, span: 1.00 },
    { t0: 0.43, t1: 0.19, lift: 0.018, span: 0.92 },
    { t0: 0.24, t1: 0.00, lift: 0.016, span: 0.86 },
  ];
  for (let pi = 0; pi < spSegs.length; pi++) {
    const sr = spSegs[pi];
    const g = [], u = [];
    for (let r = 0; r <= 3; r++) {
      const tr = r / 3; // 0 = upper tucked seam, 1 = lower swept overlapping lip!
      const sp = spSpineAt(lerp(sr.t0, sr.t1, tr));
      const shingleFlare = 1.0 + 0.11 * tr * tr;
      const row = [], uRow = [];
      for (let c = 0; c <= 10; c++) {
        const tc = c / 10;
        const ang = (tc - 0.5) * Math.PI * sr.span;
        const keel = Math.exp(-Math.pow((tc - 0.5) / 0.14, 2)) * (0.014 + 0.028 * tr);
        const x = Math.sin(ang) * (sp.rx + 0.016) * shingleFlare;
        const z = sp.z - Math.cos(ang) * (sp.rz + sr.lift) * shingleFlare - keel;
        const y = sp.y + Math.cos(ang) * 0.028 * (1 - tr) - tr * 0.012;
        row.push([x, y, z]);
        uRow.push([lerp(shellUV[0], shellUV[2], tc), lerp(shellUV[1], shellUV[3], tr)]);
      }
      g.push(row); u.push(uRow);
    }
    const spMid = spSpineAt((sr.t0 + sr.t1) * 0.5);
    model.addSolidShell(m, g, u, 0.018, { smooth: true, refCenter: [0, spMid.y, spMid.z + 0.12] });

    // Clean Swept Dorsal Spine Finlet down center spine (just like Runner S-01!)
    const spEnd = spSpineAt(lerp(sr.t0, sr.t1, 0.72));
    model.addBlade(m,
      [0, spEnd.y + 0.01, spEnd.z - spEnd.rz - 0.02],
      [0, spEnd.y - 0.02, spEnd.z - spEnd.rz - 0.098 + pi * 0.008],
      0.044, 0.016, shellUV);
  }

  // 4B) SCULPTED ARMORED PELVIS / RUMP + SEGMENTED SPINED COCCYX TAIL (Single-layer Runner flow!)
  model.addEllipsoid(m, [0, 0.66, -0.115], [0.195, 0.135, 0.165], 16, 10, shellUV, { smooth: true, rot: [0.22, 0, 0] });
  model.setPart('tail');
  const spTail = [
    { p: [0, 0.66, -0.22], r: 0.084 },
    { p: [0, 0.60, -0.34], r: 0.062 },
    { p: [0, 0.54, -0.46], r: 0.044 },
    { p: [0, 0.51, -0.57], r: 0.029 },
    { p: [0, 0.51, -0.66], r: 0.016 },
  ];
  model.addTube(m, spTail.map(tp => ({ p: tp.p, rx: tp.r, rz: tp.r * 1.06 })), 12, fleshUV, { smooth: true });
  for (let i = 0; i < spTail.length - 1; i++) {
    const a = spTail[i], b = spTail[i + 1];
    const rSeg = lerp(a.r, b.r, 0.5), mid = vLerp(a.p, b.p, 0.5);
    model.addTube(m, [
      { p: vLerp(a.p, b.p, 0.15), rx: rSeg * 1.12, rz: rSeg * 1.16 },
      { p: vLerp(a.p, b.p, 0.85), rx: rSeg * 1.24, rz: rSeg * 1.28 },
    ], 10, shellUV, { smooth: true });
    model.addBlade(m, vAdd(mid, [0, rSeg * 0.85, 0]), vAdd(mid, [0, rSeg * 2.1 + 0.018, -0.055]), rSeg * 1.30, rSeg * 0.48, boneUV);
  }
  model.addBlade(m, [0, 0.51, -0.64], [0, 0.50, -0.77], 0.032, 0.014, boneUV);

  // 4C) 4 Smooth Gas-Vent Chimneys Rooted Cleanly Through the Single-Layer Upper Back Carapace!
  model.setPart('torso');
  const vents = [
    { b: [-0.11, 1.20, -0.06], m: [-0.16, 1.40, -0.10], t: [-0.21, 1.59, -0.10], r0: 0.066, r1: 0.044 },
    { b: [ 0.11, 1.20, -0.06], m: [ 0.16, 1.40, -0.10], t: [ 0.21, 1.59, -0.10], r0: 0.066, r1: 0.044 },
    { b: [-0.13, 1.08, -0.14], m: [-0.20, 1.24, -0.22], t: [-0.26, 1.37, -0.28], r0: 0.052, r1: 0.032 },
    { b: [ 0.13, 1.08, -0.14], m: [ 0.20, 1.24, -0.22], t: [ 0.26, 1.37, -0.28], r0: 0.052, r1: 0.032 },
  ];
  for (const vn of vents) {
    model.addTube(m, [
      { p: vn.b, r: vn.r0 },
      { p: vLerp(vn.b, vn.m, 0.45), r: vn.r0 * 1.04 },
      { p: vn.m, r: lerp(vn.r0, vn.r1, 0.65) },
      { p: vLerp(vn.m, vn.t, 0.80), r: vn.r1 * 0.96 },
      { p: vn.t, r: vn.r1 * 1.18 },
    ], 14, shellUV, { smooth: true });
    model.addTube(m, [
      { p: vLerp(vn.m, vn.t, 0.25), r: vn.r1 * 1.25 },
      { p: vLerp(vn.m, vn.t, 0.42), r: vn.r1 * 1.25 },
    ], 12, valveUV, { smooth: true });
    model.addEllipsoid(m, vn.t, [vn.r1 * 0.72, vn.r1 * 0.34, vn.r1 * 0.72], 12, 6, eyeUV, { smooth: true });
  }

  // 5) Smooth Organic 6-Eyed Arthropod Skull (aligned smoothly with sleek lowered neck!)
  model.setPart('head');
  model.addTube(m, [
    { p: [0, 1.24, 0.17], rx: 0.106, rz: 0.108 }, { p: [0, 1.25, 0.29], rx: 0.118, rz: 0.112 },
    { p: [0, 1.22, 0.39], rx: 0.092, rz: 0.084 }, { p: [0, 1.18, 0.44], rx: 0.060, rz: 0.050 },
  ], 14, shellUV, { smooth: true });
  for (const s of [-1, 1]) {
    model.addEllipsoid(m, [s * 0.042, 1.238, 0.432], [0.014, 0.014, 0.014], 10, 8, eyeUV, { smooth: true });
    model.addEllipsoid(m, [s * 0.076, 1.258, 0.405], [0.014, 0.014, 0.013], 10, 8, eyeUV, { smooth: true });
    model.addEllipsoid(m, [s * 0.104, 1.278, 0.365], [0.012, 0.012, 0.012], 10, 8, eyeUV, { smooth: true });
    model.addEllipsoid(m, [s * 0.090, 1.19, 0.33], [0.028, 0.026, 0.028], 10, 8, shellUV, { smooth: true });
    model.addBlade(m, [s * 0.082, 1.18, 0.35], [s * 0.098, 1.07, 0.45], 0.036, 0.018, boneUV, { bend: [s * 0.03, 0.02, 0.03], segs: 5 });
    model.addBlade(m, [s * 0.042, 1.17, 0.40], [s * 0.035, 1.10, 0.44], 0.022, 0.012, boneUV);
  }
  model.setPart('jaw');
  model.addTube(m, [
    { p: [0, 1.16, 0.32], rx: 0.062, rz: 0.052 }, { p: [0, 1.09, 0.39], rx: 0.044, rz: 0.036 },
  ], 12, fleshUV, { smooth: true });
  model.addTube(m, [
    { p: [0, 1.13, 0.41], r: 0.008 }, { p: [0.008, 1.03, 0.41], r: 0.005 }, { p: [0, 0.94, 0.40], r: 0.0025 },
  ], 8, eyeUV, { smooth: true });

  // 6) SMOOTH ORGANIC ARMS WITH ARTICULATED CHITIN JOINTS & 2-SEGMENT SPIDER CLAWS!
  for (const s of [-1, 1]) {
    model.setPart(s > 0 ? 'arm_L' : 'arm_R');
    const sh = [s * 0.27, 1.20, 0.01];
    const el = [s * 0.38, 0.93, -0.04];
    const wr = [s * 0.42, 0.62, 0.13];
    const palm = [s * 0.43, 0.56, 0.16];

    // Smoothly contoured organic shoulder pauldron + crisp contoured "S-02" armor stencil on left shoulder!
    model.addEllipsoid(m, sh, [0.105, 0.122, 0.112], 14, 10, shellUV, { smooth: true });
    if (s === 1) {
      // Deeply fused S-02 shoulder badge seated solidly into pauldron (ZERO floating gap!)
      model.addBevelBox(m, [0.354, 1.21, 0.026], [0.122, 0.070, 0.032], [0, 1.35, -0.12], 0.006, shellUV, {
        frontUV: [0.515, 0.545, 0.735, 0.705],
      });
    }
    addMuscularSegment(model, m, sh, el, 0.062, 0.052, 0.044, fleshUV, { sides: 12, smooth: true, bow: [s * 0.02, 0, 0] });
    addArticulatedJoint(model, m, el, sh, wr, 0.048, shellUV, fleshUV, boneUV, { spurLen: 0.090, capScale: 1.20 });
    addMuscularSegment(model, m, el, wr, 0.044, 0.040, 0.030, shellUV, { sides: 12, smooth: true });
    addArticulatedJoint(model, m, wr, el, palm, 0.034, shellUV, fleshUV, boneUV, { capScale: 1.12, cuffDist: 1.05 });
    model.addTube(m, [{ p: wr, rx: 0.032, rz: 0.028 }, { p: palm, rx: 0.038, rz: 0.024 }], 10, fleshUV, { smooth: true });

    for (const co of [-0.034, 0, 0.034]) {
      const kp = [palm[0] + co * 0.4, palm[1] - 0.01, palm[2] + co * 0.55];
      const mp = [kp[0] + co * 0.5 + s * 0.015, kp[1] - 0.085, kp[2] + 0.045];
      const tp = [kp[0] + co * 0.7 - s * 0.045, kp[1] - 0.195, kp[2] + 0.095];
      addArticulatedClaw(model, m, kp, mp, tp, 0.013, shellUV, boneUV, fleshUV);
    }
  }

  // 7) SMOOTH DIGITIGRADE LEGS WITH ARTICULATED HIP, KNEE, HOCK & 2-SEGMENT TALONS!
  for (const s of [-1, 1]) {
    model.setPart(s > 0 ? 'leg_L' : 'leg_R');
    const hip = [s * 0.19, 0.68, -0.05];
    const knee = [s * 0.26, 0.44, 0.12];
    const ankle = [s * 0.22, 0.21, -0.08];
    const foot = [s * 0.23, 0.048, 0.04];

    addArticulatedJoint(model, m, hip, [0, 0.70, -0.05], knee, 0.078, shellUV, fleshUV, boneUV, { capScale: 1.15, useArmorCondyle: true });
    addMuscularSegment(model, m, hip, knee, 0.090, 0.088, 0.064, shellUV, { sides: 14, smooth: true, bow: [s * 0.02, 0.02, 0.03] });
    addArticulatedJoint(model, m, knee, hip, ankle, 0.064, shellUV, fleshUV, boneUV, { capScale: 1.22, spurLen: 0.060 });
    addMuscularSegment(model, m, knee, ankle, 0.060, 0.054, 0.040, fleshUV, { sides: 12, smooth: true });
    addArticulatedJoint(model, m, ankle, knee, foot, 0.048, shellUV, fleshUV, boneUV, { capScale: 1.18, spurLen: 0.075 });
    addMuscularSegment(model, m, ankle, foot, 0.042, 0.040, 0.044, shellUV, { sides: 12, smooth: true });
    addArticulatedJoint(model, m, foot, ankle, [foot[0], 0.02, foot[2] + 0.15], 0.042, shellUV, fleshUV, boneUV, { capScale: 1.08, hasTendons: false });
    for (const to of [-0.048, 0, 0.048]) {
      addArticulatedClaw(model, m,
        [foot[0] + to * 0.5, 0.044, foot[2] + 0.02],
        [foot[0] + to * 1.0, 0.036, foot[2] + 0.095],
        [foot[0] + to * 1.45, 0.00, foot[2] + 0.175], 0.015, shellUV, boneUV, fleshUV);
    }
    model.addBlade(m, [foot[0], 0.048, foot[2] - 0.03], [foot[0], 0.01, foot[2] - 0.13], 0.026, 0.014, boneUV);
  }

  model.ground(true);
  const stats = model.exportGLB(path.join(OUT_MODELS, 'spitter_s02.glb'));
  const prevPath = path.join(OUT_PREV, 'spitter_s02_ps2.png');
  renderTexturedTurnaroundPNG(model, prevPath, {
    views: [
      { yaw: 0.0,   pitch: 0.06, target: [0, 0.80, 0.05], dist: 2.38, fov: 36 },
      { yaw: 1.25,  pitch: 0.14, target: [0, 0.84, -0.12], dist: 2.45, fov: 36 }, // Side-3/4 showing layered carapace + armored pelvis & tail!
      { yaw: 2.65,  pitch: 0.22, target: [0, 0.88, -0.18], dist: 1.95, fov: 38 }, // Rear-3/4 close-up showing sculpted carapace plates, clamps & pelvis/tail!
    ],
  });
  console.log(`Built spitter_s02.glb: ${stats.tris} tris, ${stats.verts} verts, height=${stats.size[1].toFixed(3)}m`);

  const glob = new PS2Model('Acid_Glob');
  const mg = glob.addMaterial(mat);
  glob.addEllipsoid(mg, [0, 0.18, 0], [0.16, 0.15, 0.20], 14, 10, sacUV, {
    rot: [0, Math.PI, 0],
    deform: (x, y, z, tu, tv) => {
      const k = 1 + 0.12 * Math.sin(tu * Math.PI * 6) * Math.sin(tv * Math.PI * 5);
      return [x * k, y * k, z * k];
    },
  });
  glob.addEllipsoid(mg, [0.08, 0.21, -0.22], [0.055, 0.05, 0.07], 8, 6, sacUV);
  glob.addEllipsoid(mg, [-0.07, 0.14, -0.26], [0.045, 0.04, 0.06], 8, 6, sacUV);
  glob.ground(true);
  const gStats = glob.exportGLB(path.join(OUT_MODELS, 'acid_glob.glb'));
  console.log(`Built acid_glob.glb: ${gStats.tris} tris, ${gStats.verts} verts`);
  return { stats, prevPath };
}

// ============================================================================
// 3. BRUTE S-03 ("Excavator", ~2.82m Towering Apex Bio-Horror Juggernaut!)
// ============================================================================
function createBruteMaterial() {
  const atlas = new TexCanvas(1024, 1024, [40, 38, 40]);
  paintBasaltArmor(atlas, 0, 0, 512, 512, [58, 56, 62], [116, 60, 36], 0.22);

  atlas.applyRegionFX(512, 0, 512, 512, (u, v) => {
    const warp = pFbm(u, v, 6, 3) * 0.14;
    const vor = pVoronoi(u + warp, v - warp, 6);
    const n = pFbm(u, v, 10, 4);
    const magmaCrack = Math.pow(clamp(1 - vor.edge * 4.2, 0, 1), 1.45);
    const innerGlow = Math.pow(clamp(1 - vor.d1 * 1.15, 0, 1), 1.6) * 0.65;
    const heat = clamp(0.18 + magmaCrack * 0.85 + innerGlow * 0.55 + (n - 0.5) * 0.20, 0, 1);
    return [lerp(72, 255, Math.pow(heat, 0.45)), lerp(18, 220, Math.pow(heat, 1.25)), lerp(8, 86, Math.pow(heat, 2.5))];
  });

  paintMuscleSinew(atlas, 0, 512, 512, 512, [96, 46, 48], [32, 20, 24]);
  paintBasaltArmor(atlas, 512, 512, 256, 256, [64, 62, 68], [116, 60, 36], 0.16);
  atlas.paintStencilText('S-03', 540, 608, 8.8, [228, 224, 214], 0.92);

  atlas.applyRegionFX(768, 512, 256, 256, (u, v) => {
    const gr = pFbm(u, v, 10, 4);
    const rust = smoothstep(0.46, 0.76, gr);
    return [lerp(66, 132, rust), lerp(62, 68, rust), lerp(60, 42, rust)];
  });
  paintBoneClaw(atlas, 512, 768, 256, 256, false);
  atlas.applyRegionFX(768, 768, 256, 256, (u, v) => {
    const d = Math.hypot((u - 0.5) * 2, (v - 0.5) * 2);
    const hot = Math.pow(clamp(1 - d, 0, 1), 1.2);
    return [255, lerp(78, 220, hot), lerp(14, 82, hot)];
  });

  return {
    name: 'Brute_S03_PBR',
    albedo: atlas,
    normal: atlas.deriveNormalMap(1.95),
    orm: atlas.deriveORM((u, v) => {
      if (u < 0.5 && v < 0.5) return [0.88, 0.58, 0.22];
      if (u >= 0.5 && v < 0.5) return [1.0, 0.22, 0.0];
      if (u < 0.5 && v >= 0.5) return [0.86, 0.62, 0.02];
      if (u >= 0.75 && v >= 0.5 && v < 0.75) return [0.88, 0.54, 0.76];
      return [0.92, 0.48, 0.06];
    }),
    emissive: atlas.deriveEmissive((u, v, r, g, b) => {
      if (u >= 0.505 && v < 0.495) return [r, g * 0.88, b * 0.45];
      if (u >= 0.755 && v >= 0.755) return [r, g * 0.90, b * 0.40];
      return [0, 0, 0];
    }),
    emissiveFactor: [1.85, 1.05, 0.30],
  };
}

export function buildBruteS03() {
  const model = new PS2Model('Brute_S03');
  const m = model.addMaterial(createBruteMaterial());

  const armorUV = [0.02, 0.02, 0.48, 0.48];
  const coreUV  = [0.52, 0.02, 0.98, 0.48];
  const fleshUV = [0.02, 0.52, 0.48, 0.98];
  const ironUV  = [0.77, 0.52, 0.98, 0.73];
  const boneUV  = [0.52, 0.77, 0.73, 0.98];
  const eyeUV   = [0.78, 0.78, 0.97, 0.97];

  // 1) Fierce Predatory V-Taper Muscular Torso
  model.setPart('torso');
  model.addTube(m, [
    { p: [0, 1.02, -0.06], rx: 0.25, rz: 0.20 },
    { p: [0, 1.28, -0.02], rx: 0.27, rz: 0.22 },
    { p: [0, 1.62,  0.08], rx: 0.45, rz: 0.31 },
    { p: [0, 1.94,  0.04], rx: 0.52, rz: 0.34 },
    { p: [0, 2.08, -0.08], rx: 0.34, rz: 0.28 },
  ], 14, fleshUV);

  // Armored Pelvic Girdle & Iliac Crests
  model.addTube(m, [
    { p: [0, 0.96, -0.07], rx: 0.22, rz: 0.22 },
    { p: [0, 1.14, -0.04], rx: 0.31, rz: 0.25 },
  ], 10, armorUV, { smooth: false });

  // 2) 3 RECESSED BLAZING MOLTEN-AMBER WEAK-POINT CORES INSIDE SPLIT RIBCAGE!
  model.setPart('core_center');
  model.addEllipsoid(m, [ 0.00, 1.56, 0.32], [0.140, 0.135, 0.105], 12, 10, coreUV, { rot: [0, Math.PI, 0] });
  model.setPart('core_right');
  model.addEllipsoid(m, [-0.19, 1.72, 0.29], [0.132, 0.112, 0.098], 12, 10, coreUV, { rot: [0, Math.PI, 0] });
  model.setPart('core_left');
  model.addEllipsoid(m, [ 0.19, 1.72, 0.29], [0.132, 0.112, 0.098], 12, 10, coreUV, { rot: [0, Math.PI, 0] });
  model.setPart('torso');

  for (let i = 0; i < 5; i++) {
    const ry = lerp(1.86, 1.38, i / 4), rw = lerp(0.47, 0.31, i / 4);
    for (const s of [-1, 1]) {
      model.addTube(m, [
        { p: [s * 0.12, ry + 0.04, -0.14], r: 0.034 },
        { p: [s * rw, ry, 0.14], r: 0.036 },
        { p: [s * (rw * 0.72), ry - 0.05, 0.37], r: 0.028 },
        { p: [s * (i === 1 || i === 2 ? 0.11 : 0.05), ry - 0.08, 0.42], r: 0.020 },
      ], 6, boneUV, { smooth: false });
    }
  }

  // 3) Massive Layered Obsidian Upper Carapace Cowl + 7-Blade Dorsal Crown
  const cowlLevels = [
    { y0: 2.34, y1: 2.00, z:  0.02, rx: 0.56, rz: 0.42 },
    { y0: 2.12, y1: 1.66, z: -0.06, rx: 0.52, rz: 0.38 },
    { y0: 1.72, y1: 1.24, z: -0.10, rx: 0.42, rz: 0.32 },
  ];
  for (const cl of cowlLevels) {
    const g = [], u = [];
    for (let r = 0; r <= 3; r++) {
      const tr = r / 3;
      const row = [], uRow = [];
      for (let c = 0; c <= 8; c++) {
        const tc = c / 8, ang = (tc - 0.5) * Math.PI * 1.24, flare = lerp(0.86, 1.12, tr);
        row.push([Math.sin(ang) * cl.rx * flare, lerp(cl.y0, cl.y1, tr) + Math.cos(ang) * 0.08, cl.z - Math.cos(ang) * cl.rz * flare * 0.76]);
        uRow.push([lerp(armorUV[0], armorUV[2], tc), lerp(armorUV[1], armorUV[3], tr)]);
      }
      g.push(row); u.push(uRow);
    }
    model.addSolidShell(m, g, u, 0.065, { smooth: false, refCenter: [0, (cl.y0 + cl.y1) * 0.5, 0.16] });
  }

  const crownSpikes = [
    { b: [ 0.00, 2.26, -0.06], t: [ 0.00, 2.80, -0.14], w: 0.18, th: 0.052 },
    { b: [-0.15, 2.24, -0.10], t: [-0.24, 2.68, -0.22], w: 0.15, th: 0.044 },
    { b: [ 0.15, 2.24, -0.10], t: [ 0.24, 2.68, -0.22], w: 0.15, th: 0.044 },
    { b: [-0.32, 2.18, -0.12], t: [-0.48, 2.50, -0.24], w: 0.13, th: 0.038 },
    { b: [ 0.32, 2.18, -0.12], t: [ 0.48, 2.50, -0.24], w: 0.13, th: 0.038 },
    { b: [ 0.00, 2.02, -0.34], t: [ 0.00, 2.34, -0.58], w: 0.15, th: 0.042 },
    { b: [ 0.00, 1.74, -0.36], t: [ 0.00, 1.98, -0.60], w: 0.13, th: 0.038 },
  ];
  for (const sp of crownSpikes) model.addBlade(m, sp.b, sp.t, sp.w, sp.th, armorUV, { bend: [0, 0.04, -0.05] });

  // 3B) SOLID ARMORED NAPE/TRAPEZIUS CROWN DOME & LAYERED CERVICAL HOOD (100% fills top-down gap behind head!)
  // Thick muscular trapezius bridge filling the collar core seamlessly from upper back into skull base
  model.addEllipsoid(m, [0.00, 2.13, 0.03], [0.38, 0.24, 0.29], 14, 10, fleshUV, { smooth: true });
  // Interlocking layered basalt nape hood plates sweeping smoothly over the top between pauldrons & skull!
  const napePlates = [
    { z0: -0.26, z1: 0.02, y0: 2.38, y1: 2.34, rx: 0.44 },
    { z0: -0.06, z1: 0.22, y0: 2.35, y1: 2.24, rx: 0.37 },
    { z0:  0.10, z1: 0.32, y0: 2.26, y1: 2.13, rx: 0.28 },
  ];
  for (const np of napePlates) {
    const ng = [], nu = [];
    for (let r = 0; r <= 3; r++) {
      const tr = r / 3;
      const row = [], uRow = [];
      for (let c = 0; c <= 8; c++) {
        const tc = c / 8;
        const ang = (tc - 0.5) * Math.PI * 0.96;
        const keel = Math.exp(-Math.pow((tc - 0.5) / 0.18, 2)) * 0.045;
        const x = Math.sin(ang) * np.rx * lerp(1.04, 0.88, tr);
        const y = lerp(np.y0, np.y1, tr) + Math.cos(ang) * 0.09 - (1 - Math.cos(ang)) * 0.14 + keel;
        const z = lerp(np.z0, np.z1, tr) - Math.abs(Math.sin(ang)) * 0.05;
        row.push([x, y, z]);
        uRow.push([lerp(armorUV[0], armorUV[2], tc), lerp(armorUV[1], armorUV[3], tr)]);
      }
      ng.push(row); nu.push(uRow);
    }
    model.addSolidShell(m, ng, nu, 0.055, { smooth: false, refCenter: [0, 1.88, 0.04] });
  }
  // Angled side-nape armor cheek bolsters locking pauldrons cleanly into the cervical hood!
  for (const s of [-1, 1]) {
    model.addBevelBox(m, [s * 0.28, 2.20, 0.06], [0.22, 0.16, 0.32], [0.18, s * 0.22, -s * 0.28], 0.018, armorUV);
  }

  // Heavy Pauldrons + Clavicle Armor + Upright "S-03" Plate + Containment Bolts
  for (const s of [-1, 1]) {
    const pG = [], pU = [];
    for (let r = 0; r <= 3; r++) {
      const tr = r / 3;
      const row = [], uRow = [];
      for (let c = 0; c <= 4; c++) {
        const tc = c / 4;
        row.push([s * lerp(0.28, 0.76, tr), lerp(2.26, 1.84, tr) - Math.abs(tc - 0.5) * 0.14, lerp(-0.28, 0.34, tc) * lerp(1.0, 0.85, tr) + 0.04]);
        uRow.push([lerp(armorUV[0], armorUV[2], tc), lerp(armorUV[1], armorUV[3], tr)]);
      }
      pG.push(row); pU.push(uRow);
    }
    model.addSolidShell(m, pG, pU, 0.062, { smooth: false, refCenter: [s * 0.42, 1.82, 0.04] });
    model.addBevelBox(m, [s * 0.30, 2.02, 0.24], [0.34, 0.24, 0.08], [0.35, s * 0.42, -s * 0.32], 0.015, armorUV);
    if (s === 1) {
      // Deeply seated S-03 armor badge fused into left pauldron (ZERO floating gap!)
      model.addBevelBox(m, [0.56, 2.04, 0.215], [0.28, 0.16, 0.055], [-0.28, 0.65, -0.35], 0.008, armorUV, {
        frontUV: [0.515, 0.545, 0.735, 0.705],
      });
    }
    const boltB = [s * 0.54, 2.12, 0.06], boltT = [s * 0.72, 2.32, 0.08];
    model.addTube(m, [{ p: boltB, r: 0.038 }, { p: boltT, r: 0.038 }], 8, ironUV, { smooth: false });
    model.addTube(m, [{ p: vLerp(boltB, boltT, 0.76), r: 0.068 }, { p: vAdd(boltT, [s * 0.02, 0.02, 0]), r: 0.068 }], 6, ironUV, { smooth: false });
  }

  // 4) Hooded Obsidian Skull-Visor + Jaw Hinge Joints + 6 Burning Molten-Orange Eyes!
  model.setPart('head');
  model.addTube(m, [
    { p: [0, 2.08, 0.16], rx: 0.190, rz: 0.210 }, { p: [0, 2.06, 0.32], rx: 0.195, rz: 0.215 },
    { p: [0, 2.00, 0.46], rx: 0.145, rz: 0.155 }, { p: [0, 1.94, 0.54], rx: 0.092, rz: 0.090 },
  ], 8, armorUV, { smooth: false });
  for (const s of [-1, 1]) {
    model.addBlade(m, [s * 0.15, 2.10, 0.32], [s * 0.24, 2.24, 0.20], 0.095, 0.032, armorUV);
    model.addEllipsoid(m, [s * 0.056, 2.01, 0.545], [0.020, 0.020, 0.018], 8, 6, eyeUV);
    model.addEllipsoid(m, [s * 0.108, 2.04, 0.512], [0.019, 0.019, 0.018], 8, 6, eyeUV);
    model.addEllipsoid(m, [s * 0.156, 2.08, 0.462], [0.017, 0.017, 0.016], 8, 6, eyeUV);
    model.addEllipsoid(m, [s * 0.155, 1.93, 0.40], [0.044, 0.042, 0.046], 7, 5, armorUV, { smooth: false }); // Jaw hinge!
    model.addBlade(m, [s * 0.145, 1.94, 0.42], [s * 0.175, 1.77, 0.51], 0.056, 0.026, boneUV, { bend: [s * 0.05, 0, 0.04] });
    for (let f = 0; f < 3; f++) {
      const fx = s * (0.028 + f * 0.034);
      model.addBlade(m, [fx, 1.94, 0.51 - f * 0.02], [fx * 0.9, 1.86, 0.52 - f * 0.02], 0.024, 0.014, boneUV);
      model.addBlade(m, [fx, 1.80, 0.49 - f * 0.02], [fx * 0.9, 1.87, 0.50 - f * 0.02], 0.022, 0.014, boneUV);
    }
  }
  model.setPart('jaw');
  model.addTube(m, [
    { p: [0, 1.87, 0.36], rx: 0.115, rz: 0.092 }, { p: [0, 1.78, 0.47], rx: 0.086, rz: 0.066 },
  ], 8, armorUV, { smooth: false });

  // 5) Twin Articulated Vestigial Sub-Arms with Clear Mini-Elbow & Wrist Joints!
  model.setPart('torso');
  for (const s of [-1, 1]) {
    const sb = [s * 0.33, 1.44, 0.18], se = [s * 0.47, 1.24, 0.24], sw = [s * 0.44, 1.02, 0.31];
    addMuscularSegment(model, m, sb, se, 0.038, 0.032, 0.026, fleshUV);
    addArticulatedJoint(model, m, se, sb, sw, 0.030, armorUV, fleshUV, boneUV, { capScale: 1.15, hasTendons: false });
    addMuscularSegment(model, m, se, sw, 0.026, 0.022, 0.018, fleshUV);
    for (const co of [-0.022, 0.022]) {
      addArticulatedClaw(model, m, sw, [sw[0] + co, sw[1] - 0.06, sw[2] + 0.03], [sw[0] + co - s * 0.03, sw[1] - 0.13, sw[2] + 0.06], 0.010, armorUV, boneUV, fleshUV);
    }
  }

  // 6) COLOSSAL RIGHT EXCAVATOR ARM (-X) WITH ARTICULATED SHOULDER, ELBOW, WRIST SHACKLE, 2-SEGMENT EXCAVATOR CLAWS & 3D CHAIN!
  model.setPart('arm_R');
  const rSh = [-0.62, 1.88, 0.04], rEl = [-0.90, 1.38, -0.04], rWr = [-0.90, 0.78, 0.18], rPalm = [-0.88, 0.62, 0.24];
  addArticulatedJoint(model, m, rSh, [-0.36, 1.92, 0.04], rEl, 0.165, armorUV, fleshUV, boneUV, { capScale: 1.20, useArmorCondyle: true });
  addMuscularSegment(model, m, rSh, rEl, 0.175, 0.205, 0.150, fleshUV, { sides: 10, bow: [-0.04, 0.02, 0.03] });
  // Massive Articulated Obsidian Elbow Joint + Dual Swept Elbow Blades + Flexor Tendon!
  addArticulatedJoint(model, m, rEl, rSh, rWr, 0.165, armorUV, fleshUV, boneUV, { spurLen: 0.34, capScale: 1.28 });
  addMuscularSegment(model, m, rEl, rWr, 0.170, 0.185, 0.138, armorUV, { sides: 8, smooth: false, bow: [-0.03, 0, 0.02] });
  model.addBlade(m, vLerp(rEl, rWr, 0.45), [-1.16, 1.26, -0.06], 0.100, 0.038, armorUV);

  // Heavy Rusted Iron Wrist Shackle + Articulated Wrist Cuff
  model.addTube(m, [
    { p: vAdd(rWr, [0, 0.07, 0]), rx: 0.168, rz: 0.174 }, { p: vAdd(rWr, [0, -0.07, 0]), rx: 0.168, rz: 0.174 },
  ], 10, ironUV, { smooth: false });
  addArticulatedJoint(model, m, rWr, rEl, rPalm, 0.135, armorUV, fleshUV, boneUV, { capScale: 1.15, cuffDist: 1.0 });
  model.addEllipsoid(m, rPalm, [0.155, 0.145, 0.140], 8, 6, armorUV, { smooth: false });

  // Colossal 2-Segment Articulated 4-Pronged Bone-Chitin Excavator Claws!
  const rClaws = [
    { k: [-0.97, 0.54, 0.28], mid: [-1.01, 0.38, 0.36], tip: [-0.94, 0.14, 0.42], r: 0.040 },
    { k: [-0.88, 0.52, 0.31], mid: [-0.88, 0.34, 0.40], tip: [-0.80, 0.12, 0.46], r: 0.042 },
    { k: [-0.79, 0.54, 0.27], mid: [-0.74, 0.38, 0.34], tip: [-0.66, 0.20, 0.36], r: 0.038 },
    { k: [-0.75, 0.62, 0.20], mid: [-0.66, 0.54, 0.28], tip: [-0.60, 0.40, 0.32], r: 0.034 },
  ];
  for (const cl of rClaws) addArticulatedClaw(model, m, cl.k, cl.mid, cl.tip, cl.r, armorUV, boneUV, fleshUV);

  // Solid Iron Shackle Anchor Eyelet bolted deeply into Right Wrist Cuff (outer bar sits EXACTLY at x=-1.075, y=0.780, z=0.165!)
  addChainLink(model, m, [-1.010, 0.780, 0.165], [1, 0, 0], [0, 0, 1], 0.155, 0.105, 0.022, ironUV);

  // 10 TIGHTLY INTERLOCKED 3D Forged Iron Torus Chain Links (spacing=0.095m, outer len=0.184m, tubeR=0.021m -> +5.2cm deep interlock!)
  // Link 0 wraps DIRECTLY AROUND the wrist eyelet outer bar [-1.075, 0.780, 0.165] (center shifted only 0.032m along CH_DIR)
  // so at ANY 360° physics rotation angle, Link 0 stays permanently hooked around the wrist eyelet with ZERO gap!
  const CHAIN_X = -1.075, CHAIN_Z = 0.165, CHAIN_TOP_Y = 0.780, CHAIN_STEP = 0.095;
  const CH_DIR = vNorm([0, -0.68, -0.733]); // Link 9 ends cleanly at y=+0.13m (strictly above feet y=0!)
  const CH_N0  = vNorm([0,  0.733, -0.68]); // perpendicular plane 0 (hooks right through horizontal wrist eyelet!)
  const CH_N1  = [1, 0, 0];                 // perpendicular plane 1 (90° twist!)
  for (let i = 0; i < 10; i++) {
    model.setPart(`chain_${i}`);
    const p0 = [CHAIN_X, CHAIN_TOP_Y + CH_DIR[1] * (i * CHAIN_STEP), CHAIN_Z + CH_DIR[2] * (i * CHAIN_STEP)];
    // Offset link center slightly closer to p0 (0.36 * step) so the upper loop always encircles the parent bone pivot!
    const center = vAdd(p0, vScale(CH_DIR, CHAIN_STEP * 0.36));
    addChainLink(
      model, m,
      center,
      CH_DIR,
      i % 2 === 0 ? CH_N0 : CH_N1,
      0.184, 0.102, 0.021,
      ironUV
    );
  }

  // 7) ARTICULATED LEFT HOOKED ARM (+X) WITH SHOULDER, ELBOW, WRIST & 2-SEGMENT HOOK CLAWS!
  model.setPart('arm_L');
  const lSh = [0.60, 1.86, 0.04], lEl = [0.86, 1.38, -0.05], lWr = [0.88, 0.86, 0.14], lPalm = [0.88, 0.75, 0.18];
  addArticulatedJoint(model, m, lSh, [0.36, 1.90, 0.04], lEl, 0.145, armorUV, fleshUV, boneUV, { capScale: 1.20, useArmorCondyle: true });
  addMuscularSegment(model, m, lSh, lEl, 0.148, 0.165, 0.122, fleshUV, { sides: 10, bow: [0.03, 0.02, 0.02] });
  addArticulatedJoint(model, m, lEl, lSh, lWr, 0.130, armorUV, fleshUV, boneUV, { spurLen: 0.24, capScale: 1.25 });
  addMuscularSegment(model, m, lEl, lWr, 0.132, 0.136, 0.096, armorUV, { sides: 8, smooth: false });
  addArticulatedJoint(model, m, lWr, lEl, lPalm, 0.095, armorUV, fleshUV, boneUV, { capScale: 1.15, cuffDist: 1.0 });
  model.addEllipsoid(m, lPalm, [0.098, 0.100, 0.095], 8, 6, fleshUV);
  for (const co of [-0.06, 0, 0.06]) {
    addArticulatedClaw(model, m,
      [lPalm[0] + co * 0.7, lPalm[1] - 0.04, lPalm[2] + 0.03],
      [lPalm[0] + co * 1.1 + 0.03, lPalm[1] - 0.18, lPalm[2] + 0.10],
      [lPalm[0] + co * 1.1 - 0.09, lPalm[1] - 0.34, lPalm[2] + 0.18], 0.026, armorUV, boneUV, fleshUV);
  }

  // 8) HEAVY ARMORED DIGITIGRADE LEGS WITH ARTICULATED HIP, PATELLA KNEE, HOCK ANKLE & 2-SEGMENT TALONS!
  for (const s of [-1, 1]) {
    model.setPart(s > 0 ? 'leg_L' : 'leg_R');
    const hip = [s * 0.28, 1.06, -0.06], knee = [s * 0.43, 0.66, 0.20], ankle = [s * 0.36, 0.29, -0.10], foot = [s * 0.38, 0.08, 0.06];
    addArticulatedJoint(model, m, hip, [0, 1.08, -0.06], knee, 0.170, armorUV, fleshUV, boneUV, { capScale: 1.18, useArmorCondyle: true });
    addMuscularSegment(model, m, hip, knee, 0.190, 0.205, 0.150, armorUV, { sides: 8, smooth: false, bow: [s * 0.03, 0.03, 0.04] });
    addArticulatedJoint(model, m, knee, hip, ankle, 0.145, armorUV, fleshUV, boneUV, { capScale: 1.28, spurLen: 0.22 });
    addMuscularSegment(model, m, knee, ankle, 0.136, 0.134, 0.098, fleshUV, { sides: 8, smooth: true });
    addArticulatedJoint(model, m, ankle, knee, foot, 0.112, armorUV, fleshUV, boneUV, { capScale: 1.22, spurLen: 0.18 });
    addMuscularSegment(model, m, ankle, foot, 0.102, 0.110, 0.116, armorUV, { sides: 8, smooth: false });
    addArticulatedJoint(model, m, foot, ankle, [foot[0], 0.04, foot[2] + 0.24], 0.105, armorUV, fleshUV, boneUV, { capScale: 1.10, hasTendons: false });
    for (const to of [-0.10, 0, 0.10]) {
      addArticulatedClaw(model, m,
        [foot[0] + to * 0.6, 0.078, foot[2] + 0.04],
        [foot[0] + to * 1.1, 0.068, foot[2] + 0.16],
        [foot[0] + to * 1.5, 0.00, foot[2] + 0.30], 0.032, armorUV, boneUV, fleshUV);
    }
    model.addBlade(m, [foot[0], 0.085, foot[2] - 0.06], [foot[0], 0.01, foot[2] - 0.24], 0.062, 0.032, armorUV);
  }

  model.ground(true);
  const stats = model.exportGLB(path.join(OUT_MODELS, 'brute_s03.glb'));
  const prevPath = path.join(OUT_PREV, 'brute_s03_ps2.png');
  renderTexturedTurnaroundPNG(model, prevPath, {
    views: [
      { yaw: 0.0,   pitch: 0.06, target: [0, 1.38, 0.0], dist: 4.15, fov: 38 },
      { yaw: 0.0,   pitch: 1.28, target: [0, 1.95, 0.08], dist: 2.35, fov: 40 }, // Top-down verification of filled nape hood!
      { yaw: -0.35, pitch: 0.42, target: [0.0, 2.00, 0.12], dist: 2.15, fov: 38 }, // High 3/4 collar/nape inspection!
    ],
  });
  console.log(`Built brute_s03.glb: ${stats.tris} tris, ${stats.verts} verts, height=${stats.size[1].toFixed(3)}m`);
  return { stats, prevPath };
}

if (process.argv[1] && import.meta.url === `file:///${process.argv[1].replace(/\\/g, '/')}`) {
  const only = process.argv[2];
  if (!only || only === 'runner') buildRunnerS01();
  if (!only || only === 'spitter') buildSpitterS02();
  if (!only || only === 'brute') buildBruteS03();
}
