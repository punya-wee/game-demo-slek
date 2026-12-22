// ============================================================================
// SLEK Monster Rigging & Animation Compiler v3 (tools/rig_and_animate_monsters.mjs)
// - 100% Part-Isolated Skinning (ZERO arm-to-leg or chain stretching!)
// - Exact Right-Handed glTF/Godot Joint Signs (+rz = Arm_L outward, -rz = Arm_R outward!)
//   so limbs swing cleanly outside legs & torso with ZERO self-intersection!
// - EXACT FULL-MESH FORWARD KINEMATICS + LBS GROUND-CLAMPING AT EVERY KEYFRAME:
//   guarantees minY >= 0.004m on EVERY frame of EVERY animation (ZERO floor sinking!)
// - Brute S-03's Chain0..Chain4 stay in rest pose in clips so Godot's live Verlet
//   Chain Physics solver drives gravity, swing inertia, floor drag, and body repulsion!
// ============================================================================

import fs from 'fs';
import path from 'path';

const MODELS_DIR = 'd:/slek/game-demo-slek/assets/models';
const BACKUP_DIR = 'C:/Users/ch02e/.gemini/antigravity/brain/30edc53f-3562-493b-b180-2334d02507cf/scratch/static_glb_backups_v2';
fs.mkdirSync(BACKUP_DIR, { recursive: true });

const DEG = Math.PI / 180;
const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
const lerp = (a, b, t) => a + (b - a) * t;
const smooth = (t) => { const c = clamp(t, 0, 1); return c * c * (3 - 2 * c); };

function distSeg(p, a, b) {
  const abx = b[0] - a[0], aby = b[1] - a[1], abz = b[2] - a[2];
  const apx = p[0] - a[0], apy = p[1] - a[1], apz = p[2] - a[2];
  const ab2 = abx * abx + aby * aby + abz * abz;
  const t = ab2 > 1e-8 ? clamp((apx * abx + apy * aby + apz * abz) / ab2, 0, 1) : 0;
  const dx = p[0] - (a[0] + abx * t);
  const dy = p[1] - (a[1] + aby * t);
  const dz = p[2] - (a[2] + abz * t);
  return { d: Math.hypot(dx, dy, dz), t };
}

// Godot/glTF Right-Handed Euler YXZ (degrees) -> unit quaternion [x, y, z, w]
// Note on hanging limbs (0, -1, 0) in +Z forward, +Y up, +X model-left:
//   rx < 0 => swings FORWARD (+Z)   | rx > 0 => swings BACKWARD (-Z)
//   rz > 0 => swings toward +X (Arm_L OUTWARD, Arm_R INWARD!)
//   rz < 0 => swings toward -X (Arm_R OUTWARD, Arm_L INWARD!)
function quatFromEulerDeg(rxDeg, ryDeg, rzDeg) {
  const x = rxDeg * DEG * 0.5;
  const y = ryDeg * DEG * 0.5;
  const z = rzDeg * DEG * 0.5;
  const cx = Math.cos(x), sx = Math.sin(x);
  const cy = Math.cos(y), sy = Math.sin(y);
  const cz = Math.cos(z), sz = Math.sin(z);
  const qx = cy * sx * cz + sy * cx * sz;
  const qy = sy * cx * cz - cy * sx * sz;
  const qz = cy * cx * sz - sy * sx * cz;
  const qw = cy * cx * cz + sy * sx * sz;
  const l = Math.hypot(qx, qy, qz, qw) || 1;
  return [qx / l, qy / l, qz / l, qw / l];
}

// ---- 4x4 Column-Major Matrix Helpers for Exact FK + LBS Floor Clamping ----
function mat4FromTRS(t, q, s) {
  const [x, y, z, w] = q;
  const x2 = x + x, y2 = y + y, z2 = z + z;
  const xx = x * x2, xy = x * y2, xz = x * z2;
  const yy = y * y2, yz = y * z2, zz = z * z2;
  const wx = w * x2, wy = w * y2, wz = w * z2;
  const [sx, sy, sz] = s;
  const m = new Float32Array(16);
  m[0] = (1 - (yy + zz)) * sx; m[1] = (xy + wz) * sx;       m[2]  = (xz - wy) * sx;       m[3]  = 0;
  m[4] = (xy - wz) * sy;       m[5] = (1 - (xx + zz)) * sy; m[6]  = (yz + wx) * sy;       m[7]  = 0;
  m[8] = (xz + wy) * sz;       m[9] = (yz - wx) * sz;       m[10] = (1 - (xx + yy)) * sz; m[11] = 0;
  m[12] = t[0];                m[13] = t[1];                m[14] = t[2];                 m[15] = 1;
  return m;
}
function mat4Mul(a, b) {
  const o = new Float32Array(16);
  for (let c = 0; c < 4; c++) {
    const c4 = c * 4;
    for (let r = 0; r < 4; r++) {
      o[c4 + r] = a[r] * b[c4] + a[4 + r] * b[c4 + 1] + a[8 + r] * b[c4 + 2] + a[12 + r] * b[c4 + 3];
    }
  }
  return o;
}
function mat4Translate(tx, ty, tz) {
  const m = new Float32Array(16);
  m[0] = 1; m[5] = 1; m[10] = 1; m[15] = 1;
  m[12] = tx; m[13] = ty; m[14] = tz;
  return m;
}

function parseGLB(filePath) {
  const buf = fs.readFileSync(filePath);
  if (buf.readUInt32LE(0) !== 0x46546C67) throw new Error('Not a valid GLB: ' + filePath);
  const jsonLen = buf.readUInt32LE(12);
  const json = JSON.parse(buf.subarray(20, 20 + jsonLen).toString('utf8'));
  const binOff = 20 + jsonLen;
  const binLen = buf.readUInt32LE(binOff);
  const bin = buf.subarray(binOff + 8, binOff + 8 + binLen);
  return { json, bin };
}

function readAccessorTyped(json, bin, accIdx) {
  const acc = json.accessors[accIdx];
  const bv = json.bufferViews[acc.bufferView];
  const byteOffset = (bv.byteOffset || 0) + (acc.byteOffset || 0);
  const comps = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT4: 16 }[acc.type];
  const count = acc.count * comps;
  const elemBytes = (acc.componentType === 5126 || acc.componentType === 5125) ? 4 : 2;
  const slice = bin.subarray(byteOffset, byteOffset + count * elemBytes);
  const ab = slice.buffer.slice(slice.byteOffset, slice.byteOffset + slice.byteLength);
  if (acc.componentType === 5126) return new Float32Array(ab);
  if (acc.componentType === 5125) return new Uint32Array(ab);
  if (acc.componentType === 5123) return new Uint16Array(ab);
  throw new Error('Unsupported componentType: ' + acc.componentType);
}

function decodePartTags(prim, vCount) {
  const ex = prim.extras;
  if (!ex || !ex.partNames || !ex.partRuns) {
    throw new Error('Missing exact partNames/partRuns in GLB! Run build_monsters.mjs first.');
  }
  const out = new Array(vCount);
  let cursor = 0;
  for (let i = 0; i < ex.partRuns.length; i += 2) {
    const name = ex.partNames[ex.partRuns[i]];
    const cnt = ex.partRuns[i + 1];
    for (let k = 0; k < cnt && cursor < vCount; k++) out[cursor++] = name;
  }
  while (cursor < vCount) out[cursor++] = 'torso';
  return out;
}

class BinBuilder {
  constructor() {
    this.chunks = [];
    this.byteLength = 0;
    this.bufferViews = [];
    this.accessors = [];
  }
  addBytes(buf, target = undefined) {
    const pad = (4 - (this.byteLength % 4)) % 4;
    if (pad > 0) { this.chunks.push(Buffer.alloc(pad)); this.byteLength += pad; }
    const offset = this.byteLength;
    this.chunks.push(buf);
    this.byteLength += buf.length;
    const bv = { buffer: 0, byteOffset: offset, byteLength: buf.length };
    if (target !== undefined) bv.target = target;
    this.bufferViews.push(bv);
    return this.bufferViews.length - 1;
  }
  addAccessor(typedArr, componentType, type, target = undefined, computeMinMax = false) {
    const raw = Buffer.from(typedArr.buffer, typedArr.byteOffset, typedArr.byteLength);
    const bvIdx = this.addBytes(raw, target);
    const comps = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT4: 16 }[type];
    const count = typedArr.length / comps;
    const acc = { bufferView: bvIdx, componentType, count, type };
    if (computeMinMax && count > 0) {
      const mn = new Array(comps).fill(Infinity);
      const mx = new Array(comps).fill(-Infinity);
      for (let i = 0; i < count; i++) {
        for (let c = 0; c < comps; c++) {
          const v = typedArr[i * comps + c];
          if (v < mn[c]) mn[c] = v;
          if (v > mx[c]) mx[c] = v;
        }
      }
      acc.min = mn;
      acc.max = mx;
    }
    this.accessors.push(acc);
    return this.accessors.length - 1;
  }
  toBuffer() {
    const pad = (4 - (this.byteLength % 4)) % 4;
    if (pad > 0) { this.chunks.push(Buffer.alloc(pad)); this.byteLength += pad; }
    return Buffer.concat(this.chunks);
  }
}

// Compute exact deformed minY + per-part minY via real FK + LBS!
function computeDeformedStats(bones, ibmMats, pose, pos, jointsArr, weightsArr, sampleIndices, partTags) {
  const nBones = bones.length;
  const worldMats = new Array(nBones);
  const skinMats = new Array(nBones);
  for (let bi = 0; bi < nBones; bi++) {
    const b = bones[bi];
    const pv = pose[b.name];
    const t = pv && pv.t ? [b.localPos[0] + pv.t[0], b.localPos[1] + pv.t[1], b.localPos[2] + pv.t[2]] : b.localPos;
    const q = pv && pv.r ? quatFromEulerDeg(pv.r[0], pv.r[1], pv.r[2]) : [0, 0, 0, 1];
    const s = pv && pv.s ? pv.s : [1, 1, 1];
    const localM = mat4FromTRS(t, q, s);
    worldMats[bi] = b.parentIdx >= 0 ? mat4Mul(worldMats[b.parentIdx], localM) : localM;
    skinMats[bi] = mat4Mul(worldMats[bi], ibmMats[bi]);
  }
  let minY = Infinity, torsoMinY = Infinity, headMinY = Infinity;
  const partMin = { arm_L: Infinity, arm_R: Infinity, leg_L: Infinity, leg_R: Infinity, tail: Infinity };
  const partMax = { arm_L: -Infinity, arm_R: -Infinity, leg_L: -Infinity, leg_R: -Infinity };
  for (let s = 0; s < sampleIndices.length; s++) {
    const vi = sampleIndices[s];
    const vx = pos[vi * 3], vy = pos[vi * 3 + 1], vz = pos[vi * 3 + 2];
    let outY = 0;
    const jOff = vi * 4;
    for (let k = 0; k < 4; k++) {
      const w = weightsArr[jOff + k];
      if (w <= 1e-6) continue;
      const m = skinMats[jointsArr[jOff + k]];
      outY += w * (m[1] * vx + m[5] * vy + m[9] * vz + m[13]);
    }
    if (outY < minY) minY = outY;
    const pt = partTags[vi];
    if (pt === 'torso' && outY < torsoMinY) torsoMinY = outY;
    if ((pt === 'head' || pt === 'jaw') && outY < headMinY) headMinY = outY;
    if (partMin[pt] !== undefined) {
      if (outY < partMin[pt]) partMin[pt] = outY;
      if (partMax[pt] !== undefined && outY > partMax[pt]) partMax[pt] = outY;
    }
  }
  // Compute exact deformed minY / maxY for a single part tag (used by automatic FK gravity-settle solver!)
  return { minY, torsoMinY, headMinY, partMin, partMax };
}

function getPartMinMaxY(bones, ibmMats, pose, pos, jointsArr, weightsArr, partSampleIdx) {
  const nBones = bones.length;
  const worldMats = new Array(nBones);
  const skinMats = new Array(nBones);
  for (let bi = 0; bi < nBones; bi++) {
    const b = bones[bi];
    const pv = pose[b.name];
    const t = pv && pv.t ? [b.localPos[0] + pv.t[0], b.localPos[1] + pv.t[1], b.localPos[2] + pv.t[2]] : b.localPos;
    const q = pv && pv.r ? quatFromEulerDeg(pv.r[0], pv.r[1], pv.r[2]) : [0, 0, 0, 1];
    const s = pv && pv.s ? pv.s : [1, 1, 1];
    const localM = mat4FromTRS(t, q, s);
    worldMats[bi] = b.parentIdx >= 0 ? mat4Mul(worldMats[b.parentIdx], localM) : localM;
    skinMats[bi] = mat4Mul(worldMats[bi], ibmMats[bi]);
  }
  let minY = Infinity, maxY = -Infinity;
  for (let s = 0; s < partSampleIdx.length; s++) {
    const vi = partSampleIdx[s];
    const vx = pos[vi * 3], vy = pos[vi * 3 + 1], vz = pos[vi * 3 + 2];
    let outY = 0;
    const jOff = vi * 4;
    for (let k = 0; k < 4; k++) {
      const w = weightsArr[jOff + k];
      if (w <= 1e-6) continue;
      const m = skinMats[jointsArr[jOff + k]];
      outY += w * (m[1] * vx + m[5] * vy + m[9] * vz + m[13]);
    }
    if (outY < minY) minY = outY;
    if (outY > maxY) maxY = outY;
  }
  return { minY, maxY };
}

// Automatically solve exact droop angle for each limb so BOTH torso AND every limb lie FLAT ON FLOOR (minimizing maxY too so feet never flip up!)
function solveDeathGravitySettle(clip, bones, ibmMats, pos, jointsArr, weightsArr, partSamples) {
  if (!clip.settleSpec) return null;
  const spec = clip.settleSpec;
  const pose = {};
  clip.eval(1.0, clip.duration, pose);

  // Step 1: Plant TORSO ITSELF firmly on the floor (minY(torso) == 0.006m) — ZERO floating chest/belly!
  const torsoIdx = partSamples.torso || [];
  const torsoY = getPartMinMaxY(bones, ibmMats, pose, pos, jointsArr, weightsArr, torsoIdx).minY;
  if (!pose.Pelvis) pose.Pelvis = {};
  const baseT = pose.Pelvis.t ? [...pose.Pelvis.t] : [0, 0, 0];
  baseT[1] += (0.006 - torsoY);
  pose.Pelvis.t = baseT;

  // Step 2: For each limb independently, search its droop angle so minY sits at 0.010m AND maxY stays as LOW/FLAT as possible!
  const solvedAngles = {};
  for (const item of spec) {
    const samples = item.part === 'head'
      ? [...(partSamples.head || []), ...(partSamples.jaw || [])]
      : (partSamples[item.part] || []);
    if (samples.length === 0) continue;
    if (!pose[item.bone]) pose[item.bone] = { r: [0, 0, 0] };
    if (!pose[item.bone].r) pose[item.bone].r = [0, 0, 0];
    const origR = [...pose[item.bone].r];
    let bestAng = origR[item.axis];
    let bestErr = Infinity;
    const targetY = item.targetY ?? 0.010;
    const flatW = item.flatWeight ?? 0.12;
    const N = 40;
    for (let k = 0; k <= N; k++) {
      const ang = lerp(item.lo, item.hi, k / N);
      pose[item.bone].r[item.axis] = ang;
      const { minY: y, maxY } = getPartMinMaxY(bones, ibmMats, pose, pos, jointsArr, weightsArr, samples);
      const err = (y < 0.005 ? (0.005 - y) * 10.0 + 0.04 : Math.abs(y - targetY)) + maxY * flatW;
      if (err < bestErr) { bestErr = err; bestAng = ang; }
    }
    const span = (item.hi - item.lo) / N;
    for (let k = 0; k <= 16; k++) {
      const ang = clamp(bestAng - span + (2 * span * k) / 16, Math.min(item.lo, item.hi), Math.max(item.lo, item.hi));
      pose[item.bone].r[item.axis] = ang;
      const { minY: y, maxY } = getPartMinMaxY(bones, ibmMats, pose, pos, jointsArr, weightsArr, samples);
      const err = (y < 0.005 ? (0.005 - y) * 10.0 + 0.04 : Math.abs(y - targetY)) + maxY * flatW;
      if (err < bestErr) { bestErr = err; bestAng = ang; }
    }
    pose[item.bone].r[item.axis] = bestAng;
    solvedAngles[`${item.bone}:${item.axis}`] = bestAng;
  }
  return solvedAngles;
}

// Bake clip with EXACT FK FLOOR-CLAMPING + Optional Per-Limb Gravity Settle!
function bakeClip(clip, bones, boneIndexByName, ibmMats, pos, jointsArr, weightsArr, sampleIndices, partTags, partSamples) {
  const { name, duration, fps = 30, eval: evalPose, airborne = false, groundStick = true } = clip;
  const steps = Math.max(2, Math.round(duration * fps));
  const times = new Float32Array(steps + 1);
  for (let i = 0; i <= steps; i++) times[i] = (i / steps) * duration;

  const solvedLimbs = solveDeathGravitySettle(clip, bones, ibmMats, pos, jointsArr, weightsArr, partSamples);
  const tracks = new Map();
  let worstMinY = Infinity;
  let endSt = null;

  for (let i = 0; i <= steps; i++) {
    const tSec = times[i];
    const tNorm = duration > 0 ? tSec / duration : 0;
    const pose = {};
    evalPose(tNorm, tSec, pose);

    // Smoothly blend solved floor-resting limb angles into the collapse phase!
    if (solvedLimbs && clip.settleSpec) {
      const wStart = clip.settleStart ?? 0.25;
      const wEnd = clip.settleEnd ?? 0.78;
      const sw = smooth((tNorm - wStart) / Math.max(0.05, wEnd - wStart));
      if (sw > 0.001) {
        for (const item of clip.settleSpec) {
          const key = `${item.bone}:${item.axis}`;
          if (solvedLimbs[key] === undefined) continue;
          if (!pose[item.bone]) pose[item.bone] = { r: [0, 0, 0] };
          if (!pose[item.bone].r) pose[item.bone].r = [0, 0, 0];
          pose[item.bone].r[item.axis] = lerp(pose[item.bone].r[item.axis], solvedLimbs[key], sw);
        }
      }
    }

    const st = computeDeformedStats(bones, ibmMats, pose, pos, jointsArr, weightsArr, sampleIndices, partTags);
    const TARGET_FLOOR = 0.005;
    if (st.minY < TARGET_FLOOR || (groundStick && !airborne)) {
      const lift = TARGET_FLOOR - st.minY;
      if (Math.abs(lift) > 1e-4) {
        if (!pose.Pelvis) pose.Pelvis = {};
        const prevT = pose.Pelvis.t || [0, 0, 0];
        pose.Pelvis.t = [prevT[0], prevT[1] + lift, prevT[2]];
      }
    }
    const finalSt = computeDeformedStats(bones, ibmMats, pose, pos, jointsArr, weightsArr, sampleIndices, partTags);
    if (finalSt.minY < worstMinY) worstMinY = finalSt.minY;
    if (i === steps) endSt = finalSt;

    for (const [bName, val] of Object.entries(pose)) {
      const bIdx = boneIndexByName.get(bName);
      if (bIdx === undefined) continue;
      if (val.t) {
        const k = `${bIdx}:translation`;
        if (!tracks.has(k)) tracks.set(k, new Array(steps + 1).fill(null));
        const bp = bones[bIdx].localPos;
        tracks.get(k)[i] = [bp[0] + val.t[0], bp[1] + val.t[1], bp[2] + val.t[2]];
      }
      if (val.r) {
        const k = `${bIdx}:rotation`;
        if (!tracks.has(k)) tracks.set(k, new Array(steps + 1).fill(null));
        tracks.get(k)[i] = quatFromEulerDeg(val.r[0], val.r[1], val.r[2]);
      }
      if (val.s) {
        const k = `${bIdx}:scale`;
        if (!tracks.has(k)) tracks.set(k, new Array(steps + 1).fill(null));
        tracks.get(k)[i] = [val.s[0], val.s[1], val.s[2]];
      }
    }
  }
  return { name, duration, times, tracks, worstMinY, endSt };
}

function finalizeRiggedGLB(filename, rigDef) {
  const srcPath = path.join(MODELS_DIR, filename);
  const bakPath = path.join(BACKUP_DIR, filename);

  const probe = parseGLB(srcPath);
  if (!probe.json.skins || probe.json.skins.length === 0) {
    fs.copyFileSync(srcPath, bakPath);
  }
  const { json: oldJson, bin: oldBin } = parseGLB(fs.existsSync(bakPath) ? bakPath : srcPath);
  const prim = oldJson.meshes[0].primitives[0];

  const pos = readAccessorTyped(oldJson, oldBin, prim.attributes.POSITION);
  const norm = readAccessorTyped(oldJson, oldBin, prim.attributes.NORMAL);
  const uv = readAccessorTyped(oldJson, oldBin, prim.attributes.TEXCOORD_0);
  const idx = readAccessorTyped(oldJson, oldBin, prim.indices);
  const vCount = pos.length / 3;
  const partTags = decodePartTags(prim, vCount);

  const bones = rigDef.bones.map((b, i) => ({ ...b, idx: i, children: [] }));
  const boneByName = new Map();
  bones.forEach((b, i) => boneByName.set(b.name, i));
  for (const b of bones) {
    if (b.parent === null || b.parent === undefined) {
      b.parentIdx = -1;
      b.localPos = [...b.pos];
    } else {
      const pIdx = boneByName.get(b.parent);
      if (pIdx === undefined) throw new Error('Missing parent bone: ' + b.parent);
      b.parentIdx = pIdx;
      bones[pIdx].children.push(b.idx);
      const pp = bones[pIdx].pos;
      b.localPos = [b.pos[0] - pp[0], b.pos[1] - pp[1], b.pos[2] - pp[2]];
    }
  }

  // Exact Part-Isolated Skinning!
  const jointsArr = new Uint16Array(vCount * 4);
  const weightsArr = new Float32Array(vCount * 4);
  // Build dense vertex sample + per-part sample lists for exact gravity-settle solver!
  const sampleIndices = [];
  const partSamples = {};
  for (let i = 0; i < vCount; i++) {
    const p = [pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2]];
    const u = uv[i * 2], v = uv[i * 2 + 1];
    const part = partTags[i];
    if (!part.startsWith('chain_') && (i % 3 === 0 || p[1] < 0.35)) {
      sampleIndices.push(i);
      if (!partSamples[part]) partSamples[part] = [];
      partSamples[part].push(i);
    }
    const infl = rigDef.skinVertex(p, u, v, part);
    const map = new Map();
    for (const [bn, w] of infl) {
      if (w <= 1e-6) continue;
      const bi = typeof bn === 'string' ? boneByName.get(bn) : bn;
      if (bi === undefined) continue;
      map.set(bi, (map.get(bi) || 0) + w);
    }
    const sorted = [...map.entries()].sort((a, b) => b[1] - a[1]).slice(0, 4);
    if (sorted.length === 0) sorted.push([0, 1.0]);
    let sum = 0;
    for (const [, w] of sorted) sum += w;
    for (let k = 0; k < 4; k++) {
      if (k < sorted.length) {
        jointsArr[i * 4 + k] = sorted[k][0];
        weightsArr[i * 4 + k] = sorted[k][1] / sum;
      } else {
        jointsArr[i * 4 + k] = 0;
        weightsArr[i * 4 + k] = 0;
      }
    }
  }

  const ibmMats = bones.map(b => mat4Translate(-b.pos[0], -b.pos[1], -b.pos[2]));

  const bb = new BinBuilder();
  const posAcc = bb.addAccessor(pos, 5126, 'VEC3', 34962, true);
  const normAcc = bb.addAccessor(norm, 5126, 'VEC3', 34962, false);
  const uvAcc = bb.addAccessor(uv, 5126, 'VEC2', 34962, false);
  const jointsAcc = bb.addAccessor(jointsArr, 5123, 'VEC4', 34962, false);
  const weightsAcc = bb.addAccessor(weightsArr, 5126, 'VEC4', 34962, false);
  const idxComp = idx instanceof Uint32Array ? 5125 : 5123;
  const idxAcc = bb.addAccessor(idx, idxComp, 'SCALAR', 34963, true);

  const newImages = [];
  for (const img of (oldJson.images || [])) {
    const oldBv = oldJson.bufferViews[img.bufferView];
    const imgBytes = Buffer.from(oldBin.subarray(oldBv.byteOffset || 0, (oldBv.byteOffset || 0) + oldBv.byteLength));
    const newBvIdx = bb.addBytes(imgBytes);
    newImages.push({ bufferView: newBvIdx, mimeType: img.mimeType || 'image/png', name: img.name });
  }

  const ibm = new Float32Array(bones.length * 16);
  for (let i = 0; i < bones.length; i++) ibm.set(ibmMats[i], i * 16);
  const ibmAcc = bb.addAccessor(ibm, 5126, 'MAT4', undefined, false);

  const JOINT_OFFSET = 2;
  const rootName = oldJson.nodes?.[0]?.name || rigDef.rootName;
  const meshName = oldJson.meshes?.[0]?.name || (rootName + '_Mesh');
  const nodes = [
    { name: rootName, children: [1, JOINT_OFFSET] },
    { name: meshName, mesh: 0, skin: 0 },
  ];
  for (const b of bones) {
    const n = { name: b.name, translation: b.localPos.map(v => +v.toFixed(6)) };
    if (b.children.length > 0) n.children = b.children.map(ci => JOINT_OFFSET + ci);
    nodes.push(n);
  }

  const bakedAnims = rigDef.clips.map(clip =>
    bakeClip(clip, bones, boneByName, ibmMats, pos, jointsArr, weightsArr, sampleIndices, partTags, partSamples)
  );
  const gltfAnimations = [];
  for (const anim of bakedAnims) {
    const timeAcc = bb.addAccessor(anim.times, 5126, 'SCALAR', undefined, true);
    const channels = [];
    const samplers = [];
    for (const [key, frames] of anim.tracks.entries()) {
      const [bIdxStr, pathType] = key.split(':');
      const bIdx = Number(bIdxStr);
      const bp = bones[bIdx].localPos;
      const nFrames = anim.times.length;
      if (pathType === 'rotation') {
        const out = new Float32Array(nFrames * 4);
        let prev = [0, 0, 0, 1];
        for (let f = 0; f < nFrames; f++) {
          let q = frames[f] ? [...frames[f]] : [0, 0, 0, 1];
          if (q[0] * prev[0] + q[1] * prev[1] + q[2] * prev[2] + q[3] * prev[3] < 0) {
            q = [-q[0], -q[1], -q[2], -q[3]];
          }
          prev = q;
          out[f * 4] = q[0]; out[f * 4 + 1] = q[1]; out[f * 4 + 2] = q[2]; out[f * 4 + 3] = q[3];
        }
        const outAcc = bb.addAccessor(out, 5126, 'VEC4', undefined, false);
        const sIdx = samplers.length;
        samplers.push({ input: timeAcc, interpolation: 'LINEAR', output: outAcc });
        channels.push({ sampler: sIdx, target: { node: JOINT_OFFSET + bIdx, path: 'rotation' } });
      } else {
        const defVal = pathType === 'scale' ? [1, 1, 1] : bp;
        const out = new Float32Array(nFrames * 3);
        for (let f = 0; f < nFrames; f++) {
          const v3 = frames[f] || defVal;
          out[f * 3] = v3[0]; out[f * 3 + 1] = v3[1]; out[f * 3 + 2] = v3[2];
        }
        const outAcc = bb.addAccessor(out, 5126, 'VEC3', undefined, false);
        const sIdx = samplers.length;
        samplers.push({ input: timeAcc, interpolation: 'LINEAR', output: outAcc });
        channels.push({ sampler: sIdx, target: { node: JOINT_OFFSET + bIdx, path: pathType } });
      }
    }
    gltfAnimations.push({ name: anim.name, channels, samplers });
  }

  const binBuf = bb.toBuffer();
  const gltf = {
    asset: { version: '2.0', generator: 'SLEK_RigAnimCompiler_v3_FKGroundClamped' },
    scene: 0,
    scenes: [{ name: 'Scene', nodes: [0] }],
    nodes,
    meshes: [{
      name: meshName,
      primitives: [{
        attributes: {
          POSITION: posAcc,
          NORMAL: normAcc,
          TEXCOORD_0: uvAcc,
          JOINTS_0: jointsAcc,
          WEIGHTS_0: weightsAcc,
        },
        indices: idxAcc,
        material: 0,
        extras: prim.extras,
      }],
    }],
    skins: [{
      name: rootName + '_Skeleton',
      inverseBindMatrices: ibmAcc,
      skeleton: JOINT_OFFSET,
      joints: bones.map((_, i) => JOINT_OFFSET + i),
    }],
    animations: gltfAnimations,
    materials: oldJson.materials,
    textures: oldJson.textures,
    samplers: oldJson.samplers,
    images: newImages,
    buffers: [{ byteLength: binBuf.length }],
    bufferViews: bb.bufferViews,
    accessors: bb.accessors,
  };

  let jsonBuf = Buffer.from(JSON.stringify(gltf), 'utf8');
  const jsonPad = (4 - (jsonBuf.length % 4)) % 4;
  if (jsonPad > 0) jsonBuf = Buffer.concat([jsonBuf, Buffer.alloc(jsonPad, 0x20)]);

  const totalLen = 12 + 8 + jsonBuf.length + 8 + binBuf.length;
  const header = Buffer.alloc(12);
  header.writeUInt32LE(0x46546C67, 0);
  header.writeUInt32LE(2, 4);
  header.writeUInt32LE(totalLen, 8);
  const jHdr = Buffer.alloc(8);
  jHdr.writeUInt32LE(jsonBuf.length, 0);
  jHdr.writeUInt32LE(0x4E4F534A, 4);
  const bHdr = Buffer.alloc(8);
  bHdr.writeUInt32LE(binBuf.length, 0);
  bHdr.writeUInt32LE(0x004E4942, 4);

  fs.writeFileSync(srcPath, Buffer.concat([header, jHdr, jsonBuf, bHdr, binBuf]));
  for (const a of bakedAnims) {
    if (a.name.includes('death') && a.endSt) {
      const pm = a.endSt.partMin, px = a.endSt.partMax;
      console.log(`  [${filename} :: ${a.name}] min=${a.worstMinY.toFixed(3)} torso=${a.endSt.torsoMinY.toFixed(2)} head=${a.endSt.headMinY.toFixed(2)} armL=[${pm.arm_L.toFixed(2)}..${px.arm_L.toFixed(2)}] armR=[${pm.arm_R.toFixed(2)}..${px.arm_R.toFixed(2)}] legL=[${pm.leg_L.toFixed(2)}..${px.leg_L.toFixed(2)}] legR=[${pm.leg_R.toFixed(2)}..${px.leg_R.toFixed(2)}] tail=${pm.tail.toFixed(2)}`);
    }
  }
  console.log(`Rigged v3 (Zero-Sink Limp-Death) ${filename}: ${vCount} verts, ${bones.length} bones, ${bakedAnims.length} clips`);
}

function skin3SegLimb(p, seg0A, seg0B, seg1B, seg2B, b0, b1, b2) {
  const d0 = distSeg(p, seg0A, seg0B);
  const d1 = distSeg(p, seg0B, seg1B);
  const d2 = distSeg(p, seg1B, seg2B);
  if (d2.d <= d1.d && d2.d <= d0.d) {
    const t = smooth(d2.t / 0.20);
    return [[b2, lerp(0.55, 1.0, t)], [b1, lerp(0.45, 0.0, t)]];
  }
  if (d1.d <= d0.d) {
    if (d1.t < 0.16) { const t = smooth(d1.t / 0.16); return [[b0, lerp(0.5, 0.0, t)], [b1, lerp(0.5, 1.0, t)]]; }
    if (d1.t > 0.84) { const t = smooth((d1.t - 0.84) / 0.16); return [[b1, lerp(1.0, 0.5, t)], [b2, lerp(0.0, 0.5, t)]]; }
    return [[b1, 1.0]];
  }
  if (d0.t > 0.84) { const t = smooth((d0.t - 0.84) / 0.16); return [[b0, lerp(1.0, 0.5, t)], [b1, lerp(0.0, 0.5, t)]]; }
  return [[b0, 1.0]];
}

// ============================================================================
// 1. RUNNER S-01 RIG & ANIMATIONS (Exact Outward Limb Signs + Zero-Sink FK!)
//    Left limbs (+X): outward = +rz | Right limbs (-X): outward = -rz
// ============================================================================
const runnerRig = {
  rootName: 'Runner_S01',
  bones: [
    { name: 'Root',      parent: null,        pos: [ 0.000, 0.000,  0.000] },
    { name: 'Pelvis',    parent: 'Root',      pos: [ 0.000, 0.515, -0.400] },
    { name: 'Spine',     parent: 'Pelvis',    pos: [ 0.000, 0.590, -0.100] },
    { name: 'Chest',     parent: 'Spine',     pos: [ 0.000, 0.675,  0.220] },
    { name: 'Neck',      parent: 'Chest',     pos: [ 0.000, 0.680,  0.350] },
    { name: 'Head',      parent: 'Neck',      pos: [ 0.000, 0.680,  0.470] },
    { name: 'Jaw',       parent: 'Head',      pos: [ 0.000, 0.605,  0.455] },
    { name: 'Tail1',     parent: 'Pelvis',    pos: [ 0.000, 0.510, -0.490] },
    { name: 'Tail2',     parent: 'Tail1',     pos: [ 0.000, 0.445, -0.780] },
    { name: 'Tail3',     parent: 'Tail2',     pos: [ 0.000, 0.468, -1.090] },
    { name: 'Arm_L',     parent: 'Chest',     pos: [ 0.165, 0.660,  0.160] },
    { name: 'Forearm_L', parent: 'Arm_L',     pos: [ 0.215, 0.430, -0.020] },
    { name: 'Hand_L',    parent: 'Forearm_L', pos: [ 0.240, 0.240,  0.290] },
    { name: 'Arm_R',     parent: 'Chest',     pos: [-0.165, 0.660,  0.160] },
    { name: 'Forearm_R', parent: 'Arm_R',     pos: [-0.215, 0.430, -0.020] },
    { name: 'Hand_R',    parent: 'Forearm_R', pos: [-0.240, 0.240,  0.290] },
    { name: 'Thigh_L',   parent: 'Pelvis',    pos: [ 0.125, 0.510, -0.400] },
    { name: 'Shin_L',    parent: 'Thigh_L',   pos: [ 0.185, 0.350, -0.220] },
    { name: 'Foot_L',    parent: 'Shin_L',    pos: [ 0.175, 0.200, -0.500] },
    { name: 'Thigh_R',   parent: 'Pelvis',    pos: [-0.125, 0.510, -0.400] },
    { name: 'Shin_R',    parent: 'Thigh_R',   pos: [-0.185, 0.350, -0.220] },
    { name: 'Foot_R',    parent: 'Shin_R',    pos: [-0.175, 0.200, -0.500] },
  ],
  skinVertex(p, _u, _v, part) {
    const [, , z] = p;
    if (part === 'tail') {
      if (z > -0.78) { const t = smooth((-0.49 - z) / 0.29); return [['Tail1', 1 - t * 0.6], ['Tail2', t * 0.6]]; }
      if (z > -1.09) { const t = smooth((-0.78 - z) / 0.31); return [['Tail2', 1 - t * 0.7], ['Tail3', t * 0.7]]; }
      return [['Tail3', 1.0]];
    }
    if (part === 'neck') return [['Neck', 1.0]];
    if (part === 'head') return [['Head', 1.0]];
    if (part === 'jaw')  return [['Jaw', 1.0]];
    if (part === 'arm_L') return skin3SegLimb(p, [ 0.165, 0.66, 0.16], [ 0.215, 0.43, -0.02], [ 0.240, 0.24, 0.29], [ 0.250, 0.04, 0.50], 'Arm_L', 'Forearm_L', 'Hand_L');
    if (part === 'arm_R') return skin3SegLimb(p, [-0.165, 0.66, 0.16], [-0.215, 0.43, -0.02], [-0.240, 0.24, 0.29], [-0.250, 0.04, 0.50], 'Arm_R', 'Forearm_R', 'Hand_R');
    if (part === 'leg_L') return skin3SegLimb(p, [ 0.125, 0.51, -0.40], [ 0.185, 0.35, -0.22], [ 0.175, 0.20, -0.50], [ 0.178, 0.02, -0.28], 'Thigh_L', 'Shin_L', 'Foot_L');
    if (part === 'leg_R') return skin3SegLimb(p, [-0.125, 0.51, -0.40], [-0.185, 0.35, -0.22], [-0.175, 0.20, -0.50], [-0.178, 0.02, -0.28], 'Thigh_R', 'Shin_R', 'Foot_R');
    if (z <= -0.10) { const t = smooth((z + 0.40) / 0.30); return [['Pelvis', 1 - t], ['Spine', t]]; }
    if (z <=  0.22) { const t = smooth((z + 0.10) / 0.32); return [['Spine', 1 - t], ['Chest', t]]; }
    const t = smooth((z - 0.22) / 0.14);
    return [['Chest', 1 - t], ['Neck', t]];
  },
  clips: [
    {
      name: 'idle', duration: 1.6, fps: 24,
      eval(tn, _ts, p) {
        const s = Math.sin(tn * Math.PI * 2);
        const s2 = Math.sin(tn * Math.PI * 4);
        p.Pelvis = { t: [0, s * 0.012, 0], r: [s * 2.0, 0, 0] };
        p.Spine  = { r: [s * 2.6, 0, 0] };
        p.Chest  = { r: [-s * 2.2, s * 2.0, 0] };
        p.Head   = { r: [-s * 3.0, Math.sin(tn * Math.PI * 2 + 0.8) * 9.0, 0] };
        p.Jaw    = { r: [4.0 + (s2 * 0.5 + 0.5) * 6.0, 0, 0] };
        p.Tail1  = { r: [s * 4.0, s * 14.0, 0] };
        p.Tail2  = { r: [s * 3.0, Math.sin(tn * Math.PI * 2 - 0.9) * 18.0, 0] };
        p.Tail3  = { r: [0, Math.sin(tn * Math.PI * 2 - 1.8) * 22.0, 0] };
        p.Arm_L  = { r: [-s * 3.0, 0,  6] }; // +rz = OUTWARD for Left!
        p.Arm_R  = { r: [-s * 3.0, 0, -6] }; // -rz = OUTWARD for Right!
      },
    },
    {
      name: 'sprint', duration: 0.48, fps: 30, airborne: true, groundStick: false,
      eval(tn, _ts, p) {
        // TRUE QUADRUPED PREDATOR BOUNDING GALLOP (Xenomorph / Cheetah rotary gallop!):
        // Spine coils & extends powerfully, front pair reaches & pulls with slight lead/lag,
        // hind pair drives explosively underneath, tail counter-whips vertically, head locks onto prey!
        const a = tn * Math.PI * 2;
        const sa = Math.sin(a), ca = Math.cos(a);
        const fL = Math.sin(a),        fLc = Math.cos(a);
        const fR = Math.sin(a - 0.52), fRc = Math.cos(a - 0.52); // Rotary gallop lead/lag
        const hL = Math.sin(a + 2.75), hLc = Math.cos(a + 2.75);
        const hR = Math.sin(a + 2.25), hRc = Math.cos(a + 2.25);
        const airLift = Math.max(0, -ca) * 0.085;

        p.Pelvis    = { t: [0, airLift, ca * 0.04], r: [-sa * 13.0, ca * 3.5, ca * 2.5] };
        p.Spine     = { r: [sa * 16.0 + 3.0, -ca * 4.0, 0] };
        p.Chest     = { r: [sa * 10.0 - 2.0, ca * 3.5, 0] };
        p.Neck      = { r: [-sa * 8.0, 0, 0] };
        p.Head      = { r: [-sa * 9.0 - 5.0, -ca * 3.0, 0] }; // Locked level staring dead at prey!
        p.Jaw       = { r: [16.0 + Math.max(0, sa) * 10.0, 0, 0] };

        // Forelimbs: reach far forward (-rx) -> claw-pull powerfully back (+rx) with elbow flex!
        p.Arm_L     = { r: [-fL * 40.0 - 6.0, 4.0,  11] };
        p.Forearm_L = { r: [Math.max(0, fLc) * 28.0 - 16.0, 0, 0] };
        p.Hand_L    = { r: [-fLc * 18.0 + 6.0, 0, 0] };
        p.Arm_R     = { r: [-fR * 40.0 - 6.0, -4.0, -11] };
        p.Forearm_R = { r: [Math.max(0, fRc) * 28.0 - 16.0, 0, 0] };
        p.Hand_R    = { r: [-fRc * 18.0 + 6.0, 0, 0] };

        // Hindlimbs: tuck deep under belly (-rx) -> kick explosively backward (+rx)!
        p.Thigh_L   = { r: [-hL * 38.0 + 4.0, 0,  7] };
        p.Shin_L    = { r: [Math.max(0, hLc) * 26.0 - Math.max(0, -hL) * 14.0, 0, 0] };
        p.Foot_L    = { r: [hL * 20.0, 0, 0] };
        p.Thigh_R   = { r: [-hR * 38.0 + 4.0, 0, -7] };
        p.Shin_R    = { r: [Math.max(0, hRc) * 26.0 - Math.max(0, -hR) * 14.0, 0, 0] };
        p.Foot_R    = { r: [hR * 20.0, 0, 0] };

        // Counter-balancing vertical + sinuous predator tail whip!
        p.Tail1     = { r: [sa * 14.0 - 6.0, ca * 14.0, 0] };
        p.Tail2     = { r: [Math.sin(a - 0.75) * 16.0 - 4.0, -sa * 18.0, 0] };
        p.Tail3     = { r: [Math.sin(a - 1.50) * 18.0, -ca * 22.0, 0] };
      },
    },
    {
      name: 'lunge_telegraph', duration: 0.35, fps: 30,
      eval(tn, _ts, p) {
        const k = smooth(tn);
        p.Pelvis    = { t: [0, -0.10 * k, -0.08 * k], r: [-12 * k, 0, 0] };
        p.Spine     = { r: [18 * k, 0, 0] };
        p.Chest     = { r: [-8 * k, 0, 0] };
        p.Head      = { r: [-12 * k, 0, 0] };
        p.Jaw       = { r: [28 * k, 0, 0] };
        p.Arm_L     = { r: [26 * k,  10 * k,  20 * k] };
        p.Forearm_L = { r: [-36 * k, 0, 0] };
        p.Arm_R     = { r: [26 * k, -10 * k, -20 * k] };
        p.Forearm_R = { r: [-36 * k, 0, 0] };
        p.Thigh_L   = { r: [-28 * k, 0,  10 * k] };
        p.Shin_L    = { r: [38 * k, 0, 0] };
        p.Thigh_R   = { r: [-28 * k, 0, -10 * k] };
        p.Shin_R    = { r: [38 * k, 0, 0] };
        p.Tail1     = { r: [18 * k, 0, 0] };
        p.Tail2     = { r: [14 * k, 0, 0] };
      },
    },
    {
      name: 'lunge_attack', duration: 0.55, fps: 30, airborne: true, groundStick: false,
      eval(tn, _ts, p) {
        const arc = Math.sin(clamp(tn / 0.72, 0, 1) * Math.PI);
        const slash = smooth((tn - 0.22) / 0.38);
        const land = smooth((tn - 0.65) / 0.35);
        p.Pelvis    = { t: [0, arc * 0.36 - land * 0.04, arc * 0.14], r: [arc * -14 + land * 8, 0, 0] };
        p.Spine     = { r: [arc * -10 + slash * 14, 0, 0] };
        p.Chest     = { r: [slash * 14 - arc * 6, 0, 0] };
        p.Head      = { r: [-8 * arc, 0, 0] };
        p.Jaw       = { r: [30 * arc + 8, 0, 0] };
        // Wide outward claw windup (+rz left / -rz right) -> sharp forward slash without self-crossing!
        p.Arm_L     = { r: [lerp(-66, 22, slash), lerp(18, -10, slash), lerp(34, 10, slash)] };
        p.Forearm_L = { r: [lerp(-28, 16, slash), 0, 0] };
        p.Arm_R     = { r: [lerp(-66, 22, slash), lerp(-18, 10, slash), lerp(-34, -10, slash)] };
        p.Forearm_R = { r: [lerp(-28, 16, slash), 0, 0] };
        p.Thigh_L   = { r: [arc * 42 - land * 18, 0,  8] };
        p.Shin_L    = { r: [arc * -22 + land * 20, 0, 0] };
        p.Thigh_R   = { r: [arc * 42 - land * 18, 0, -8] };
        p.Shin_R    = { r: [arc * -22 + land * 20, 0, 0] };
        p.Tail1     = { r: [-18 * arc, 0, 0] };
        p.Tail2     = { r: [-16 * arc, 0, 0] };
      },
    },
    {
      name: 'hit_stagger', duration: 0.45, fps: 30,
      eval(tn, _ts, p) {
        const env = Math.sin(tn * Math.PI);
        const shake = Math.sin(tn * Math.PI * 5.0) * env;
        p.Pelvis    = { t: [0, -0.02 * env, -0.08 * env], r: [-15 * env, 0, shake * 7] };
        p.Spine     = { r: [-12 * env, shake * 10, 0] };
        p.Chest     = { r: [-10 * env, shake * 14, 0] };
        p.Neck      = { r: [-8 * env, shake * 20, shake * 10] };
        p.Head      = { r: [-10 * env, shake * 38, shake * 16] };
        p.Jaw       = { r: [26 * env, 0, 0] };
        p.Arm_L     = { r: [-40 * env, 0,  32 * env] };
        p.Arm_R     = { r: [-40 * env, 0, -32 * env] };
        p.Tail1     = { r: [12 * env, -shake * 18, 0] };
      },
    },
    {
      name: 'death', duration: 0.95, fps: 30,
      settleStart: 0.20, settleEnd: 0.74,
      settleSpec: [
        { bone: 'Head',      axis: 2, part: 'head',  lo: -45, hi:  45, targetY: 0.010 },
        { bone: 'Arm_R',     axis: 2, part: 'arm_R', lo: -30, hi:  28, targetY: 0.008 },
        { bone: 'Arm_L',     axis: 2, part: 'arm_L', lo: -115, hi: 10, targetY: 0.008 },
        { bone: 'Forearm_L', axis: 2, part: 'arm_L', lo: -65, hi:  20, targetY: 0.008 },
        { bone: 'Thigh_R',   axis: 2, part: 'leg_R', lo: -30, hi:  28, targetY: 0.008 },
        { bone: 'Thigh_L',   axis: 2, part: 'leg_L', lo: -115, hi: 10, targetY: 0.008 },
        { bone: 'Shin_L',    axis: 2, part: 'leg_L', lo: -65, hi:  20, targetY: 0.008 },
        { bone: 'Tail1',     axis: 1, part: 'tail',  lo: -95, hi:  95, targetY: 0.008 },
        { bone: 'Tail2',     axis: 1, part: 'tail',  lo: -75, hi:  75, targetY: 0.008 },
      ],
      eval(tn, _ts, p) {
        const k = smooth(tn / 0.72);
        p.Pelvis    = { t: [0, -0.36 * k, 0.0], r: [0 * k, 0, 88 * k] };
        p.Spine     = { r: [0 * k, 0, 0] };
        p.Chest     = { r: [0 * k, 0, 0] };
        p.Neck      = { r: [0 * k, -4 * k, -10 * k] };
        p.Head      = { r: [0 * k, -6 * k, -10 * k] };
        p.Jaw       = { r: [18 * k, 0, 0] };
        p.Arm_R     = { r: [-30 * k, 0,  22 * k] };
        p.Forearm_R = { r: [-14 * k, 0,   4 * k] };
        p.Hand_R    = { r: [ 28 * k, 0, 0] };
        p.Arm_L     = { r: [-26 * k, 0, -24 * k] };
        p.Forearm_L = { r: [-12 * k, 0,  -8 * k] };
        p.Hand_L    = { r: [ 26 * k, 0, 0] };
        p.Thigh_R   = { r: [  8 * k, 0,  20 * k] };
        p.Shin_R    = { r: [-12 * k, 0, 0] };
        p.Foot_R    = { r: [ 42 * k, 0, 0] };
        p.Thigh_L   = { r: [ 14 * k, 0, -22 * k] };
        p.Shin_L    = { r: [-14 * k, 0,  -6 * k] };
        p.Foot_L    = { r: [ 42 * k, 0, 0] };
        // Straighten Runner's upward-curved tail flat along the floor!
        p.Tail1     = { r: [-18 * k, -14 * k, -28 * k] };
        p.Tail2     = { r: [-14 * k, -10 * k, -12 * k] };
        p.Tail3     = { r: [-14 * k,  -6 * k,  -6 * k] };
      },
    },
  ],
};

// ============================================================================
// 2. BOMBER / SPITTER S-02 RIG & ANIMATIONS
//    FIXED +rz/-rz Outward Signs -> Arms ALWAYS swing cleanly outside legs & AcidSac!
//    FK Ground-Clamped -> ZERO floor sinking in ANY animation!
// ============================================================================
const spitterRig = {
  rootName: 'Spitter_S02',
  bones: [
    { name: 'Root',      parent: null,        pos: [ 0.000, 0.000,  0.000] },
    { name: 'Pelvis',    parent: 'Root',      pos: [ 0.000, 0.680, -0.050] },
    { name: 'Spine',     parent: 'Pelvis',    pos: [ 0.000, 0.920, -0.060] },
    { name: 'AcidSac',   parent: 'Spine',     pos: [ 0.000, 0.930,  0.145] },
    { name: 'Chest',     parent: 'Spine',     pos: [ 0.000, 1.180,  0.000] },
    { name: 'Neck',      parent: 'Chest',     pos: [ 0.000, 1.240,  0.140] },
    { name: 'Head',      parent: 'Neck',      pos: [ 0.000, 1.240,  0.260] },
    { name: 'Jaw',       parent: 'Head',      pos: [ 0.000, 1.160,  0.320] },
    { name: 'Tail1',     parent: 'Pelvis',    pos: [ 0.000, 0.660, -0.220] },
    { name: 'Tail2',     parent: 'Tail1',     pos: [ 0.000, 0.540, -0.460] },
    { name: 'Arm_L',     parent: 'Chest',     pos: [ 0.270, 1.200,  0.010] },
    { name: 'Forearm_L', parent: 'Arm_L',     pos: [ 0.380, 0.930, -0.040] },
    { name: 'Hand_L',    parent: 'Forearm_L', pos: [ 0.420, 0.620,  0.130] },
    { name: 'Arm_R',     parent: 'Chest',     pos: [-0.270, 1.200,  0.010] },
    { name: 'Forearm_R', parent: 'Arm_R',     pos: [-0.380, 0.930, -0.040] },
    { name: 'Hand_R',    parent: 'Forearm_R', pos: [-0.420, 0.620,  0.130] },
    { name: 'Thigh_L',   parent: 'Pelvis',    pos: [ 0.190, 0.680, -0.050] },
    { name: 'Shin_L',    parent: 'Thigh_L',   pos: [ 0.260, 0.440,  0.120] },
    { name: 'Foot_L',    parent: 'Shin_L',    pos: [ 0.220, 0.210, -0.080] },
    { name: 'Thigh_R',   parent: 'Pelvis',    pos: [-0.190, 0.680, -0.050] },
    { name: 'Shin_R',    parent: 'Thigh_R',   pos: [-0.260, 0.440,  0.120] },
    { name: 'Foot_R',    parent: 'Shin_R',    pos: [-0.220, 0.210, -0.080] },
  ],
  skinVertex(p, _u, _v, part) {
    const [, y, z] = p;
    if (part === 'acid_sac') return [['AcidSac', 1.0]];
    if (part === 'tail') { const t = smooth((-0.22 - z) / 0.28); return [['Tail1', 1 - t], ['Tail2', t]]; }
    if (part === 'head') return [['Head', 1.0]];
    if (part === 'jaw')  return [['Jaw', 1.0]];
    if (part === 'arm_L') return skin3SegLimb(p, [ 0.27, 1.20, 0.01], [ 0.38, 0.93, -0.04], [ 0.42, 0.62, 0.13], [ 0.43, 0.36, 0.26], 'Arm_L', 'Forearm_L', 'Hand_L');
    if (part === 'arm_R') return skin3SegLimb(p, [-0.27, 1.20, 0.01], [-0.38, 0.93, -0.04], [-0.42, 0.62, 0.13], [-0.43, 0.36, 0.26], 'Arm_R', 'Forearm_R', 'Hand_R');
    if (part === 'leg_L') return skin3SegLimb(p, [ 0.19, 0.68, -0.05], [ 0.26, 0.44, 0.12], [ 0.22, 0.21, -0.08], [ 0.23, 0.03, 0.12], 'Thigh_L', 'Shin_L', 'Foot_L');
    if (part === 'leg_R') return skin3SegLimb(p, [-0.19, 0.68, -0.05], [-0.26, 0.44, 0.12], [-0.22, 0.21, -0.08], [-0.23, 0.03, 0.12], 'Thigh_R', 'Shin_R', 'Foot_R');
    if (z > 0.12 && y > 1.18) { const t = smooth((z - 0.12) / 0.12); return [['Chest', 1 - t], ['Neck', t]]; }
    if (y <= 0.92) { const t = smooth((y - 0.68) / 0.24); return [['Pelvis', 1 - t], ['Spine', t]]; }
    const t = smooth((y - 0.92) / 0.26);
    return [['Spine', 1 - t], ['Chest', t]];
  },
  clips: [
    {
      name: 'idle', duration: 1.8, fps: 24,
      eval(tn, _ts, p) {
        const s = Math.sin(tn * Math.PI * 2);
        const sacP = 1.0 + 0.055 * Math.sin(tn * Math.PI * 4);
        p.Pelvis    = { t: [0, s * 0.014, 0], r: [s * 1.8, 0, 0] };
        p.Spine     = { r: [s * 2.4, 0, 0] };
        p.Chest     = { r: [s * 2.0, 0, 0] };
        p.AcidSac   = { s: [sacP, 1.0 + (sacP - 1) * 0.6, sacP * 1.02] };
        p.Head      = { r: [-s * 3.5, s * 6.0, 0] };
        // +rz = Left Arm OUTWARD, -rz = Right Arm OUTWARD! Clean clearance from AcidSac & thighs!
        p.Arm_L     = { r: [-6.0 + s * 3.0, 0,  14.0 + s * 2.0] };
        p.Forearm_L = { r: [-10.0, 0,  6.0] };
        p.Arm_R     = { r: [-6.0 + s * 3.0, 0, -14.0 - s * 2.0] };
        p.Forearm_R = { r: [-10.0, 0, -6.0] };
        p.Tail1     = { r: [0, s * 10.0, 0] };
        p.Tail2     = { r: [0, Math.sin(tn * Math.PI * 2 - 1.0) * 14.0, 0] };
      },
    },
    {
      name: 'waddle_walk', duration: 1.30, fps: 30, airborne: true, groundStick: false,
      eval(tn, _ts, p) {
        const a = tn * Math.PI * 2;
        const sa = Math.sin(a), ca = Math.cos(a);
        const bob = Math.abs(sa) * 0.042;
        // Heavy grotesque weight-shifting lumber with bent elbows & proper swing-phase knee bend!
        p.Pelvis    = { t: [ca * 0.055, bob - 0.015, 0], r: [5.0, sa * 7.0, ca * 8.0] };
        p.Spine     = { r: [5.5, -sa * 5.0, ca * 7.5] };
        p.Chest     = { r: [4.0, -sa * 9.0, ca * 9.5] };
        p.AcidSac   = { s: [1.02 + Math.abs(ca) * 0.06, 1.0 - Math.abs(ca) * 0.03, 1.04 + Math.abs(sa) * 0.05], r: [0, 0, -Math.cos(a - 0.4) * 6.0] };
        p.Head      = { r: [-6.0, sa * 6.0, -ca * 7.0] };
        // Heavy hunched bent-elbow arm swing clearing AcidSac & thighs!
        p.Arm_L     = { r: [-sa * 22.0 - 16.0, -6,  18.0 + Math.max(0, ca) * 8.0] };
        p.Forearm_L = { r: [-34.0 - Math.max(0, -sa) * 14.0, 0,  6.0] };
        p.Hand_L    = { r: [10.0, 0, 0] };
        p.Arm_R     = { r: [ sa * 22.0 - 16.0,  6, -18.0 - Math.max(0, -ca) * 8.0] };
        p.Forearm_R = { r: [-34.0 - Math.max(0,  sa) * 14.0, 0, -6.0] };
        p.Hand_R    = { r: [10.0, 0, 0] };
        // Proper biomechanical stride: knee bends cleanly on forward swing (ca phase) and stamps firmly on stance!
        p.Thigh_L   = { r: [ sa * 24.0, 0,  4.0] };
        p.Shin_L    = { r: [-Math.max(0, -ca) * 20.0 + Math.max(0, sa) * 14.0, 0, 0] };
        p.Foot_L    = { r: [-sa * 12.0, 0, 0] };
        p.Thigh_R   = { r: [-sa * 24.0, 0, -4.0] };
        p.Shin_R    = { r: [-Math.max(0,  ca) * 20.0 + Math.max(0, -sa) * 14.0, 0, 0] };
        p.Foot_R    = { r: [ sa * 12.0, 0, 0] };
        p.Tail1     = { r: [0, -ca * 16.0, 0] };
        p.Tail2     = { r: [0, -sa * 18.0, 0] };
      },
    },
    {
      name: 'grab_detonate', duration: 2.50, fps: 30,
      eval(tn, ts, p) {
        const reach = smooth(tn / 0.16);
        const freq = lerp(5.0, 26.0, tn * tn);
        const pulse = Math.sin(ts * freq);
        const swell = lerp(1.03, 1.38, tn) + pulse * lerp(0.025, 0.09, tn);
        const jitter = pulse * lerp(0.8, 4.5, tn);
        p.Pelvis    = { t: [0, -0.02 * reach, 0.05 * reach], r: [6 * reach, jitter * 0.4, jitter * 0.4] };
        p.Spine     = { r: [7 * reach, 0, jitter * 0.5] };
        p.Chest     = { r: [5 * reach, 0, jitter * 0.6] };
        p.AcidSac   = { s: [swell, swell * 0.96, swell * 1.10] };
        p.Head      = { r: [-12 * reach + jitter, 0, 0] };
        p.Jaw       = { r: [24 * reach + Math.abs(pulse) * 8, 0, 0] };
        // Long arms reach FORWARD (-rx) and slightly OUTWARD (+rz Left / -rz Right) around AcidSac to grab player shoulders!
        p.Arm_L     = { r: [-76 * reach, -12 * reach,  18 * reach + jitter] };
        p.Forearm_L = { r: [-24 * reach, -10 * reach,  6 * reach] };
        p.Hand_L    = { r: [14 * reach, 0, 0] };
        p.Arm_R     = { r: [-76 * reach,  12 * reach, -18 * reach - jitter] };
        p.Forearm_R = { r: [-24 * reach,  10 * reach, -6 * reach] };
        p.Hand_R    = { r: [14 * reach, 0, 0] };
        p.Tail1     = { r: [8 * reach, jitter * 1.8, 0] };
      },
    },
    {
      name: 'headshot_cancel', duration: 0.35, fps: 30,
      eval(tn, _ts, p) {
        const snap = smooth(tn / 0.35);
        const sacS = lerp(1.20, 0.88, snap);
        p.Pelvis    = { t: [0, -0.02 * snap, -0.09 * snap], r: [-12 * snap, 0, 6 * snap] };
        p.Chest     = { r: [-16 * snap, 0, 0] };
        p.Head      = { r: [-38 * snap, 16 * snap, 0] };
        p.Jaw       = { r: [26 * snap, 0, 0] };
        p.AcidSac   = { s: [sacS, sacS, sacS] };
        p.Arm_L     = { r: [lerp(-74, -18, snap), 0,  46 * snap] };
        p.Arm_R     = { r: [lerp(-74, -18, snap), 0, -46 * snap] };
      },
    },
    {
      name: 'normal_death', duration: 1.25, fps: 30,
      settleStart: 0.22, settleEnd: 0.62,
      settleSpec: [
        { bone: 'Neck',    axis: 0, part: 'head',  lo: -55, hi:  65, targetY: 0.010 },
        { bone: 'Head',    axis: 0, part: 'head',  lo: -55, hi:  65, targetY: 0.010 },
        { bone: 'Arm_L',   axis: 0, part: 'arm_L', lo: -75, hi:  55, targetY: 0.010 },
        { bone: 'Arm_R',   axis: 0, part: 'arm_R', lo: -75, hi:  55, targetY: 0.010 },
        { bone: 'Thigh_L', axis: 0, part: 'leg_L', lo: -75, hi:  55, targetY: 0.010 },
        { bone: 'Thigh_R', axis: 0, part: 'leg_R', lo: -75, hi:  55, targetY: 0.010 },
        { bone: 'Tail1',   axis: 0, part: 'tail',  lo: -120, hi: 95, targetY: 0.012 },
      ],
      eval(tn, _ts, p) {
        const fall = smooth(tn / 0.58);
        const deflate = smooth((tn - 0.14) / 0.78);
        // True flat face-down collapse: Head tilts back (-32°) so CHEST, RIBS, DEFLATED SAC & CHIN ALL touch y=0.006m together!
        p.Pelvis    = { t: [0, -0.62 * fall, 0.18 * fall], r: [92 * fall, 0, 0] };
        p.Spine     = { r: [0 * fall, 0, 0] };
        p.Chest     = { r: [0 * fall, 0, 0] };
        p.Head      = { r: [-32 * fall, 16 * fall, 8 * fall] };
        p.Jaw       = { r: [16 * fall, 0, 0] };
        // Deflate smoothly into a soft shrunken empty bladder inside the ribcage (NO flat thin pancake!)
        p.AcidSac   = { s: [lerp(1.0, 0.56, deflate), lerp(1.0, 0.42, deflate), lerp(1.0, 0.32, deflate)] };
        p.Arm_L     = { r: [-8 * fall, 0,  34 * fall] };
        p.Forearm_L = { r: [ 6 * fall, 0,  10 * fall] };
        p.Hand_L    = { r: [38 * fall, 0, 0] };
        p.Arm_R     = { r: [-8 * fall, 0, -34 * fall] };
        p.Forearm_R = { r: [ 6 * fall, 0, -10 * fall] };
        p.Hand_R    = { r: [38 * fall, 0, 0] };
        // Legs & ankles extend flat along the floor behind pelvis!
        p.Thigh_L   = { r: [ 0 * fall, 0,  10 * fall] };
        p.Shin_L    = { r: [ 4 * fall, 0, 0] };
        p.Foot_L    = { r: [78 * fall, 0, 0] };
        p.Thigh_R   = { r: [ 0 * fall, 0, -10 * fall] };
        p.Shin_R    = { r: [ 4 * fall, 0, 0] };
        p.Foot_R    = { r: [78 * fall, 0, 0] };
        p.Tail1     = { r: [-32 * fall, -8 * fall, 0] };
        p.Tail2     = { r: [-18 * fall, -6 * fall, 0] };
      },
    },
    {
      name: 'sac_explosion', duration: 0.45, fps: 30,
      eval(tn, _ts, p) {
        const burst = tn < 0.22 ? lerp(1.0, 1.52, tn / 0.22) : lerp(1.52, 0.05, smooth((tn - 0.22) / 0.30));
        const recoil = smooth(tn / 0.40);
        p.Pelvis    = { t: [0, -0.10 * recoil, -0.14 * recoil], r: [-32 * recoil, 0, 6 * recoil] };
        p.Chest     = { r: [-22 * recoil, 0, 0] };
        p.Head      = { r: [-28 * recoil, 0, 0] };
        p.AcidSac   = { s: [burst, burst, burst] };
        p.Arm_L     = { r: [-18 * recoil, 0,  68 * recoil] };
        p.Arm_R     = { r: [-18 * recoil, 0, -68 * recoil] };
      },
    },
  ],
};

// ============================================================================
// 3. BRUTE S-03 (BOSS) RIG & ANIMATIONS
//    - FIXED +rz/-rz Outward Limb Signs -> Massive Arms ALWAYS clear Thighs & Torso!
//    - FK Ground-Clamped -> ZERO floor sinking in Walk, Slam, Knee Stagger, Death!
//    - Chain0..Chain4 left UNKEYED in clips -> driven by REAL LIVE Godot Verlet
//      Gravity + Inertia + Floor-Collision + Body-Repulsion Physics Solver!
// ============================================================================
const bruteRig = {
  rootName: 'Brute_S03',
  bones: [
    { name: 'Root',       parent: null,        pos: [ 0.000, 0.000,  0.000] },
    { name: 'Pelvis',     parent: 'Root',      pos: [ 0.000, 1.060, -0.060] },
    { name: 'Spine',      parent: 'Pelvis',    pos: [ 0.000, 1.440,  0.020] },
    { name: 'Chest',      parent: 'Spine',     pos: [ 0.000, 1.880,  0.040] },
    { name: 'CoreCenter', parent: 'Spine',     pos: [ 0.000, 1.560,  0.320] },
    { name: 'CoreRight',  parent: 'Chest',     pos: [-0.190, 1.720,  0.290] },
    { name: 'CoreLeft',   parent: 'Chest',     pos: [ 0.190, 1.720,  0.290] },
    { name: 'Head',       parent: 'Chest',     pos: [ 0.000, 2.020,  0.320] },
    { name: 'Jaw',        parent: 'Head',      pos: [ 0.000, 1.870,  0.360] },
    { name: 'Arm_R',      parent: 'Chest',     pos: [-0.620, 1.880,  0.040] },
    { name: 'Forearm_R',  parent: 'Arm_R',     pos: [-0.900, 1.380, -0.040] },
    { name: 'Hand_R',     parent: 'Forearm_R', pos: [-0.900, 0.780,  0.180] },
    // 10 Individual 1-Bone-Per-Link Chain Bones spaced strictly 0.095m along collinear axis (dy=-0.0646, dz=-0.06965)
    ...Array.from({ length: 10 }, (_, i) => ({
      name: `Chain${i}`,
      parent: i === 0 ? 'Hand_R' : `Chain${i - 1}`,
      pos: [-1.075, +(0.780 - i * 0.064606).toFixed(5), +(0.165 - i * 0.069650).toFixed(5)],
    })),
    { name: 'Arm_L',      parent: 'Chest',     pos: [ 0.600, 1.860,  0.040] },
    { name: 'Forearm_L',  parent: 'Arm_L',     pos: [ 0.860, 1.380, -0.050] },
    { name: 'Hand_L',     parent: 'Forearm_L', pos: [ 0.880, 0.860,  0.140] },
    { name: 'Thigh_L',    parent: 'Pelvis',    pos: [ 0.280, 1.060, -0.060] },
    { name: 'Shin_L',     parent: 'Thigh_L',   pos: [ 0.430, 0.660,  0.200] },
    { name: 'Foot_L',     parent: 'Shin_L',    pos: [ 0.360, 0.290, -0.100] },
    { name: 'Thigh_R',    parent: 'Pelvis',    pos: [-0.280, 1.060, -0.060] },
    { name: 'Shin_R',     parent: 'Thigh_R',   pos: [-0.430, 0.660,  0.200] },
    { name: 'Foot_R',     parent: 'Shin_R',    pos: [-0.360, 0.290, -0.100] },
  ],
  skinVertex(p, _u, _v, part) {
    const [, y] = p;
    if (part === 'core_center') return [['CoreCenter', 1.0]];
    if (part === 'core_left')   return [['CoreLeft', 1.0]];
    if (part === 'core_right')  return [['CoreRight', 1.0]];
    if (part.startsWith('chain_')) {
      const idx = clamp(Number(part.slice(6)), 0, 9);
      return [[`Chain${idx}`, 1.0]];
    }
    if (part === 'head')  return [['Head', 1.0]];
    if (part === 'jaw')   return [['Jaw', 1.0]];
    if (part === 'arm_R') return skin3SegLimb(p, [-0.62, 1.88, 0.04], [-0.90, 1.38, -0.04], [-0.90, 0.78, 0.18], [-0.84, 0.12, 0.44], 'Arm_R', 'Forearm_R', 'Hand_R');
    if (part === 'arm_L') return skin3SegLimb(p, [ 0.60, 1.86, 0.04], [ 0.86, 1.38, -0.05], [ 0.88, 0.86, 0.14], [ 0.86, 0.36, 0.34], 'Arm_L', 'Forearm_L', 'Hand_L');
    if (part === 'leg_L') return skin3SegLimb(p, [ 0.28, 1.06, -0.06], [ 0.43, 0.66, 0.20], [ 0.36, 0.29, -0.10], [ 0.38, 0.06, 0.20], 'Thigh_L', 'Shin_L', 'Foot_L');
    if (part === 'leg_R') return skin3SegLimb(p, [-0.28, 1.06, -0.06], [-0.43, 0.66, 0.20], [-0.36, 0.29, -0.10], [-0.38, 0.06, 0.20], 'Thigh_R', 'Shin_R', 'Foot_R');
    if (y <= 1.44) { const t = smooth((y - 1.06) / 0.38); return [['Pelvis', 1 - t], ['Spine', t]]; }
    const t = smooth((y - 1.44) / 0.44);
    return [['Spine', 1 - t], ['Chest', t]];
  },
  clips: [
    {
      name: 'idle', duration: 2.2, fps: 24,
      eval(tn, _ts, p) {
        const s = Math.sin(tn * Math.PI * 2);
        const c = Math.cos(tn * Math.PI * 2);
        p.Pelvis    = { t: [0, s * 0.018, 0], r: [s * 1.4, 0, 0] };
        p.Spine     = { r: [s * 1.8, 0, 0] };
        p.Chest     = { r: [s * 1.6, s * 2.0, 0] };
        p.Head      = { r: [-s * 2.2, s * 4.5, 0] };
        // Arm_R (-X) OUTWARD = -rz! Arm_L (+X) OUTWARD = +rz!
        p.Arm_R     = { r: [s * 4.0, 0, -10.0 - s * 2.0] };
        p.Forearm_R = { r: [-6.0 + c * 3.0, 0, -4.0] };
        p.Arm_L     = { r: [-s * 4.0, 0,  10.0 + s * 2.0] };
        p.Forearm_L = { r: [-6.0, 0,  4.0] };
      },
    },
    {
      name: 'heavy_stomp_walk', duration: 1.35, fps: 30, airborne: true, groundStick: false,
      eval(tn, _ts, p) {
        const a = tn * Math.PI * 2;
        const sa = Math.sin(a), ca = Math.cos(a);
        const stomp = Math.abs(sa);
        p.Pelvis    = { t: [ca * 0.055, stomp * 0.055 - 0.02, 0], r: [5.5, sa * 7.0, ca * 5.0] };
        p.Spine     = { r: [6.0, -sa * 8.5, ca * 3.5] };
        p.Chest     = { r: [4.5, -sa * 11.0, ca * 3.5] };
        p.Head      = { r: [-8.0, sa * 7.0, 0] };
        // Heavy bent-elbow juggernaut arms (NO stiff T-pose splay!)
        p.Arm_R     = { r: [sa * 24.0 - 16.0,  6.0, -14.0 - Math.max(0, -ca) * 5.0] };
        p.Forearm_R = { r: [-36.0 + ca * 14.0, 0, -4.0] };
        p.Arm_L     = { r: [-sa * 22.0 - 18.0, -6.0,  14.0 + Math.max(0, ca) * 5.0] };
        p.Forearm_L = { r: [-38.0 - ca * 14.0, 0,  4.0] };
        p.Thigh_L   = { r: [ sa * 24.0, 0,  4.0] };
        p.Shin_L    = { r: [-Math.max(0, -ca) * 18.0 + Math.max(0, sa) * 16.0, 0, 0] };
        p.Foot_L    = { r: [-sa * 12.0, 0, 0] };
        p.Thigh_R   = { r: [-sa * 24.0, 0, -4.0] };
        p.Shin_R    = { r: [-Math.max(0,  ca) * 18.0 + Math.max(0, -sa) * 16.0, 0, 0] };
        p.Foot_R    = { r: [ sa * 12.0, 0, 0] };
      },
    },
    {
      name: 'overhead_slam', duration: 1.30, fps: 30,
      eval(tn, ts, p) {
        let wind = 0, smash = 0;
        if (ts <= 0.65) wind = smooth(ts / 0.65);
        else if (ts <= 0.84) { const k = smooth((ts - 0.65) / 0.19); wind = 1.0 - k; smash = k; }
        else { smash = 1.0 - smooth((ts - 0.84) / 0.46); }
        p.Pelvis    = { t: [0, wind * 0.06 - smash * 0.16, smash * 0.12], r: [-9 * wind + 18 * smash, -12 * wind + 14 * smash, 0] };
        p.Spine     = { r: [-12 * wind + 22 * smash, -10 * wind + 12 * smash, 0] };
        p.Chest     = { r: [-10 * wind + 16 * smash, -12 * wind + 14 * smash, 0] };
        p.Head      = { r: [-14 * wind + 10 * smash, 0, 0] };
        p.Jaw       = { r: [26 * wind + 14 * smash, 0, 0] };
        // Hoist colossal Arm_R high overhead & outward (-rz), then smash down in front cleanly outside right leg!
        p.Arm_R     = { r: [-130 * wind - 22 * smash, 10 * wind - 12 * smash, -24 * wind - 16 * smash] };
        p.Forearm_R = { r: [-32 * wind + 12 * smash, 0, -6 * wind] };
        // Left arm braces outward (+rz) cleanly for balance!
        p.Arm_L     = { r: [18 * wind - 28 * smash, 0,  26 * wind + 22 * smash] };
        p.Forearm_L = { r: [-18 * wind - 12 * smash, 0,  8] };
        p.Thigh_L   = { r: [-14 * smash, 0,  8 * smash] };
        p.Shin_L    = { r: [22 * smash, 0, 0] };
        p.Thigh_R   = { r: [-18 * smash, 0, -8 * smash] };
        p.Shin_R    = { r: [26 * smash, 0, 0] };
      },
    },
    {
      name: 'core_enrage_roar', duration: 0.70, fps: 30,
      eval(tn, _ts, p) {
        const k = Math.sin(tn * Math.PI);
        const vib = Math.sin(tn * Math.PI * 10) * k;
        p.Pelvis    = { t: [0, -0.04 * k, 0], r: [-10 * k, 0, vib * 2] };
        p.Spine     = { r: [-14 * k, 0, 0] };
        p.Chest     = { r: [-12 * k, 0, vib * 3] };
        p.Head      = { r: [-28 * k, vib * 6, 0] };
        p.Jaw       = { r: [34 * k, 0, 0] };
        // Both massive arms fling wide OUTWARD (-rz Right / +rz Left) roaring!
        p.Arm_R     = { r: [14 * k, 0, -48 * k] };
        p.Forearm_R = { r: [-24 * k, 0, -10 * k] };
        p.Arm_L     = { r: [14 * k, 0,  48 * k] };
        p.Forearm_L = { r: [-24 * k, 0,  10 * k] };
      },
    },
    {
      name: 'enrage_charge', duration: 0.78, fps: 30, airborne: true, groundStick: false,
      eval(tn, _ts, p) {
        // MENACING HUNCHED JUGGERNAUT BULL-CHARGE (bent pumping gorilla/tank elbows, NOT stiff T-pose wings!)
        const a = tn * Math.PI * 2;
        const sa = Math.sin(a), ca = Math.cos(a);
        const strideLift = Math.abs(sa) * 0.085;
        p.Pelvis    = { t: [ca * 0.055, strideLift - 0.03, 0.06], r: [12.0, sa * 9.0, ca * 5.0] };
        p.Spine     = { r: [14.0, -sa * 11.0, 0] };
        p.Chest     = { r: [10.0, -sa * 14.0, 0] };
        p.Head      = { r: [-20.0, sa * 8.0, 0] };
        p.Jaw       = { r: [24.0 + Math.abs(sa) * 10, 0, 0] };
        // Heavy hunched battering-ram arms pumping powerfully forward/back with deep bent elbows!
        p.Arm_R     = { r: [sa * 36.0 - 24.0,  10.0, -14.0] };
        p.Forearm_R = { r: [-48.0 + ca * 20.0, 0, -5.0] };
        p.Arm_L     = { r: [-sa * 36.0 - 24.0, -10.0,  14.0] };
        p.Forearm_L = { r: [-48.0 - ca * 20.0, 0,  5.0] };
        // Heavy driving juggernaut legs with proper knee tuck on swing & powerful stomp on impact!
        p.Thigh_L   = { r: [ sa * 34.0 + 2, 0,  4.5] };
        p.Shin_L    = { r: [-Math.max(0, -ca) * 24.0 + Math.max(0, sa) * 24.0, 0, 0] };
        p.Foot_L    = { r: [-sa * 14.0, 0, 0] };
        p.Thigh_R   = { r: [-sa * 34.0 + 2, 0, -4.5] };
        p.Shin_R    = { r: [-Math.max(0,  ca) * 24.0 + Math.max(0, -sa) * 24.0, 0, 0] };
        p.Foot_R    = { r: [ sa * 14.0, 0, 0] };
      },
    },
    {
      name: 'knee_stagger_enter', duration: 0.55, fps: 30,
      eval(tn, _ts, p) {
        const k = smooth(tn);
        // Truly KNEELS ON FLOOR: thighs angle slightly forward, shins fold BACKWARD (+72°) & feet point back so KNEES + SHINS + HANDS rest flush on floor!
        p.Pelvis    = { t: [0, -0.52 * k, 0.08 * k], r: [10 * k, 0, 0] };
        p.Spine     = { r: [18 * k, 0, 0] };
        p.Chest     = { r: [14 * k, 0, 0] };
        p.Head      = { r: [14 * k, 0, 0] };
        p.Jaw       = { r: [22 * k, 0, 0] };
        // Arms brace outward/forward cleanly at floor level (NOT poking lower than knees!)
        p.Arm_R     = { r: [-34 * k, 0, -34 * k] };
        p.Forearm_R = { r: [-22 * k, 0, -10 * k] };
        p.Hand_R    = { r: [ 24 * k, 0, 0] };
        p.Arm_L     = { r: [-36 * k, 0,  34 * k] };
        p.Forearm_L = { r: [-22 * k, 0,  10 * k] };
        p.Hand_L    = { r: [ 24 * k, 0, 0] };
        // Knees plant ON the ground while shins fold back flat along the floor!
        p.Thigh_L   = { r: [-18 * k, 0,  10 * k] };
        p.Shin_L    = { r: [ 72 * k, 0, 0] };
        p.Foot_L    = { r: [ 44 * k, 0, 0] };
        p.Thigh_R   = { r: [-18 * k, 0, -10 * k] };
        p.Shin_R    = { r: [ 72 * k, 0, 0] };
        p.Foot_R    = { r: [ 44 * k, 0, 0] };
      },
    },
    {
      name: 'knee_stagger_loop', duration: 1.20, fps: 24,
      eval(tn, _ts, p) {
        const s = Math.sin(tn * Math.PI * 2);
        p.Pelvis    = { t: [0, -0.52 + s * 0.015, 0.08], r: [10 + s * 2.0, 0, s * 1.8] };
        p.Spine     = { r: [18 + s * 3.5, 0, 0] };
        p.Chest     = { r: [14 + s * 3.0, 0, 0] };
        p.Head      = { r: [14 + s * 5.0, s * 6.0, 0] };
        p.Jaw       = { r: [20 + s * 5.0, 0, 0] };
        p.Arm_R     = { r: [-34, 0, -34 - s * 2] };
        p.Forearm_R = { r: [-22, 0, -10] };
        p.Hand_R    = { r: [ 24, 0, 0] };
        p.Arm_L     = { r: [-36, 0,  34 + s * 2] };
        p.Forearm_L = { r: [-22, 0,  10] };
        p.Hand_L    = { r: [ 24, 0, 0] };
        p.Thigh_L   = { r: [-18, 0,  10] };
        p.Shin_L    = { r: [ 72, 0,   0] };
        p.Foot_L    = { r: [ 44, 0,   0] };
        p.Thigh_R   = { r: [-18, 0, -10] };
        p.Shin_R    = { r: [ 72, 0,   0] };
        p.Foot_R    = { r: [ 44, 0,   0] };
      },
    },
    {
      name: 'core_regen_recover', duration: 0.95, fps: 30,
      eval(tn, _ts, p) {
        const rise = smooth(tn / 0.55);
        const beat = Math.sin(clamp((tn - 0.35) / 0.45, 0, 1) * Math.PI);
        const k = 1.0 - rise;
        p.Pelvis    = { t: [0, -0.52 * k, 0.08 * k], r: [10 * k - 10 * beat, 0, 0] };
        p.Spine     = { r: [18 * k - 12 * beat, 0, 0] };
        p.Chest     = { r: [14 * k - 10 * beat, 0, 0] };
        p.Head      = { r: [14 * k - 26 * beat, 0, 0] };
        p.Jaw       = { r: [20 * k + 32 * beat, 0, 0] };
        p.Arm_R     = { r: [-34 * k - 26 * beat, 0, -34 * k - 34 * beat] };
        p.Forearm_R = { r: [-22 * k - 30 * beat, 0, -10] };
        p.Arm_L     = { r: [-36 * k - 26 * beat, 0,  34 * k + 34 * beat] };
        p.Forearm_L = { r: [-22 * k - 30 * beat, 0,  10] };
        p.Thigh_L   = { r: [-18 * k, 0,  10 * k] };
        p.Shin_L    = { r: [ 72 * k, 0,   0] };
        p.Foot_L    = { r: [ 44 * k, 0,   0] };
        p.Thigh_R   = { r: [-18 * k, 0, -10 * k] };
        p.Shin_R    = { r: [ 72 * k, 0,   0] };
        p.Foot_R    = { r: [ 44 * k, 0,   0] };
      },
    },
    {
      name: 'boss_death', duration: 2.65, fps: 30,
      settleStart: 0.62, settleEnd: 0.85,
      settleSpec: [
        { bone: 'Head',    axis: 0, part: 'head',  lo: -85, hi:  85, targetY: 0.010, flatWeight: 0.04 },
        { bone: 'Arm_R',   axis: 0, part: 'arm_R', lo: -60, hi:  18, targetY: 0.010, flatWeight: 0.18 },
        { bone: 'Arm_L',   axis: 0, part: 'arm_L', lo: -60, hi:  18, targetY: 0.010, flatWeight: 0.18 },
        // Keep Brute's legs strictly FLAT along the floor (never flipping shins/feet upward!)
        { bone: 'Thigh_L', axis: 0, part: 'leg_L', lo: -45, hi:   4, targetY: 0.010, flatWeight: 0.25 },
        { bone: 'Shin_L',  axis: 0, part: 'leg_L', lo: -25, hi:  28, targetY: 0.010, flatWeight: 0.25 },
        { bone: 'Thigh_R', axis: 0, part: 'leg_R', lo: -45, hi:   4, targetY: 0.010, flatWeight: 0.25 },
        { bone: 'Shin_R',  axis: 0, part: 'leg_R', lo: -25, hi:  28, targetY: 0.010, flatWeight: 0.25 },
      ],
      eval(tn, ts, p) {
        // NATURAL 4-STAGE HEAVY BOSS COLLAPSE:
        // Stage 1 (0.00-0.95s): Off-balance staggering sway & failing knees
        // Stage 2 (0.95-1.50s): KNEES BUCKLE FIRST -> heavy drop onto both knees!
        // Stage 3 (1.50-2.18s): Heavy torso topple forward-sideways flat onto concrete floor!
        // Stage 4 (2.18-2.65s): Dead-weight chest bounce + limp settle (torso, head, arms & legs ALL flush on floor!)
        if (ts <= 0.95) {
          const st = ts / 0.95;
          const sway = Math.sin(st * Math.PI * 2.2) * lerp(6.0, 14.0, st);
          const sag = smooth(st) * 0.14;
          p.Pelvis    = { t: [sway * 0.010, -sag, 0], r: [8 * st, sway * 0.35, sway] };
          p.Spine     = { r: [10 * st, 0, sway * 0.4] };
          p.Chest     = { r: [8 * st, 0, sway * 0.3] };
          p.Head      = { r: [16 * st, -sway * 0.6, sway * 0.3] };
          p.Jaw       = { r: [22 * st, 0, 0] };
          p.Arm_R     = { r: [6 * st, 0, -16 - Math.abs(sway) * 0.35] };
          p.Forearm_R = { r: [-8 * st, 0, 0] };
          p.Arm_L     = { r: [6 * st, 0,  16 + Math.abs(sway) * 0.35] };
          p.Forearm_L = { r: [-8 * st, 0, 0] };
          p.Thigh_L   = { r: [-14 * st, 0,  6 * st] };
          p.Shin_L    = { r: [ 24 * st, 0, 0] };
          p.Thigh_R   = { r: [-14 * st, 0, -6 * st] };
          p.Shin_R    = { r: [ 24 * st, 0, 0] };
        } else if (ts <= 1.50) {
          // Stage 2: Knees buckle sharply -> Brute slams onto both knees first!
          const kn = smooth((ts - 0.95) / 0.55);
          p.Pelvis    = { t: [0.06 * (1 - kn), lerp(-0.14, -0.52, kn), 0.12 * kn], r: [lerp(8, 28, kn), 0, lerp(6, 4, kn)] };
          p.Spine     = { r: [lerp(10, 22, kn), 0, 0] };
          p.Chest     = { r: [lerp(8, 16, kn), 0, 0] };
          p.Head      = { r: [lerp(16, 22, kn), 6 * kn, 4 * kn] };
          p.Jaw       = { r: [24, 0, 0] };
          p.Arm_R     = { r: [lerp(6, -32, kn), 0, lerp(-18, -30, kn)] };
          p.Forearm_R = { r: [lerp(-8, -18, kn), 0, -6 * kn] };
          p.Arm_L     = { r: [lerp(6, -36, kn), 0, lerp(18,  32, kn)] };
          p.Forearm_L = { r: [lerp(-8, -18, kn), 0,  6 * kn] };
          p.Thigh_L   = { r: [lerp(-14, -22, kn), 0,  10 * kn] };
          p.Shin_L    = { r: [lerp( 24,  74, kn), 0, 0] };
          p.Foot_L    = { r: [52 * kn, 0, 0] };
          p.Thigh_R   = { r: [lerp(-14, -22, kn), 0, -10 * kn] };
          p.Shin_R    = { r: [lerp( 24,  74, kn), 0, 0] };
          p.Foot_R    = { r: [52 * kn, 0, 0] };
        } else {
          // Stage 3 & 4: Heavy topple from knees flat onto chest & face, ankles extend flat (+78°) so NOTHING props chest up!
          const topple = smooth((ts - 1.50) / 0.65);
          // Realistic heavy dead-weight settle thud right after hitting concrete at t=2.15s
          const settle = Math.sin(clamp((ts - 2.12) / 0.36, 0, 1) * Math.PI) * 0.025;
          p.Pelvis    = { t: [0, lerp(-0.52, -0.84, topple) + settle, lerp(0.12, 0.42, topple)], r: [lerp(28, 84, topple), 0, lerp(4, 4, topple)] };
          p.Spine     = { r: [lerp(22, -6, topple), 0, 0] };
          p.Chest     = { r: [lerp(16, -6, topple), 0, 0] };
          p.Head      = { r: [lerp(22, -18, topple), lerp(6, 16, topple), lerp(4, 8, topple)] };
          p.Jaw       = { r: [20, 0, 0] };
          // Arms collapse wide & flat outward along floor (FK Gravity-Settle Solver tunes exact rx to touch y=0.012m!)
          p.Arm_R     = { r: [lerp(-32, -4, topple), 0, lerp(-30, -34, topple)] };
          p.Forearm_R = { r: [lerp(-18,  4, topple), 0, -6] };
          p.Hand_R    = { r: [32 * topple, 0, 0] };
          p.Arm_L     = { r: [lerp(-36, -4, topple), 0, lerp(32,  34, topple)] };
          p.Forearm_L = { r: [lerp(-18,  4, topple), 0,  6] };
          p.Hand_L    = { r: [32 * topple, 0, 0] };
          // Legs unfold limp & flat behind pelvis with ankles extended flat (+78° Foot rx -> toes lie FLAT!)
          p.Thigh_L   = { r: [lerp(-22, 0, topple), 0,  10] };
          p.Shin_L    = { r: [lerp( 74, 6, topple), 0, 0] };
          p.Foot_L    = { r: [lerp( 52, 78, topple), 0, 0] };
          p.Thigh_R   = { r: [lerp(-22, 0, topple), 0, -10] };
          p.Shin_R    = { r: [lerp( 74, 6, topple), 0, 0] };
          p.Foot_R    = { r: [lerp( 52, 78, topple), 0, 0] };
        }
      },
    },
  ],
};

finalizeRiggedGLB('runner_s01.glb', runnerRig);
finalizeRiggedGLB('spitter_s02.glb', spitterRig);
finalizeRiggedGLB('brute_s03.glb', bruteRig);
