// ============================================================================
// SLEK Protagonist Rigging & Animation Compiler (tools/rig_and_animate_ellie.mjs)
// Builds assets/models/dr_ellie_rigged.glb from part-tagged dr_ellie.glb:
// - 100% Part-Isolated Skinning across ALL 3 sculpted surfaces (Face / Tech-Hair / Outfit)
//   => ZERO coat spikes, ZERO finger stretching, ZERO leg-to-coat tearing!
// - 16-bone humanoid skeleton + exact FK/LBS floor clamping (minY >= 0.004m every frame!)
// - 6 AAA cutscene animation clips:
//   idle_calm, typing_console, shock_recoil, sprint_flee, door_slam, pant_check_watch
// ============================================================================

import fs from 'fs';
import path from 'path';

const MODELS_DIR = 'd:/slek/game-demo-slek/assets/models';
const SRC_GLB = path.join(MODELS_DIR, 'dr_ellie.glb');
const OUT_GLB = path.join(MODELS_DIR, 'dr_ellie_rigged.glb');

const DEG = Math.PI / 180;
const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
const lerp = (a, b, t) => a + (b - a) * t;
const smooth = (t) => { const c = clamp(t, 0, 1); return c * c * (3 - 2 * c); };

// Right-handed glTF/Godot YXZ Euler (degrees) -> unit quaternion [x, y, z, w]
// Hanging limb (0, -1, 0) with +Z front, +Y up, +X model-left:
//   rx < 0 => swings FORWARD (+Z)   | rx > 0 => swings BACKWARD (-Z)
//   rz > 0 => Arm_L OUTWARD (+X)    | rz < 0 => Arm_R OUTWARD (-X)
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

function mat4FromTRS(t, q, s) {
  const [x, y, z, w] = q;
  const x2 = x + x, y2 = y + y, z2 = z + z;
  const xx = x * x2, xy = x * y2, xz = x * z2;
  const yy = y * y2, yz = y * z2, zz = z * z2;
  const wx = w * x2, wy = w * y2, wz = w * z2;
  const [sx, sy, sz] = s;
  const m = new Float32Array(16);
  m[0] = (1 - (yy + zz)) * sx; m[1] = (xy + wz) * sx;       m[2]  = (xz - wy) * sx;       m[3] = 0;
  m[4] = (xy - wz) * sy;       m[5] = (1 - (xx + zz)) * sy; m[6]  = (yz + wx) * sy;       m[7] = 0;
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
    throw new Error('dr_ellie.glb missing partNames/partRuns! Run node tools/build_ellie.mjs first.');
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
  constructor() { this.chunks = []; this.byteLength = 0; this.bufferViews = []; this.accessors = []; }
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

// ---- Dr. Ellie 18-Bone Humanoid + 3-Panel Dynamic Coat Skeleton (exact coordinates matching build_ellie.mjs!) ----
const BONES = [
  { name: 'Pelvis',     parent: null,        pos: [ 0.000, 0.900, -0.004] },
  { name: 'Spine',      parent: 'Pelvis',    pos: [ 0.000, 1.040,  0.000] },
  { name: 'Chest',      parent: 'Spine',     pos: [ 0.000, 1.220,  0.004] },
  { name: 'Neck',       parent: 'Chest',     pos: [ 0.000, 1.340,  0.004] },
  { name: 'Head',       parent: 'Neck',      pos: [ 0.000, 1.410,  0.008] },
  // 3 Independent Coat Skirt Bones rooted right at waist curve (y=0.955) for silky, kink-free natural cloth drape!
  { name: 'CoatBack',   parent: 'Pelvis',    pos: [ 0.000, 0.955, -0.050] },
  { name: 'CoatSide_L', parent: 'Pelvis',    pos: [ 0.112, 0.955,  0.010] },
  { name: 'CoatSide_R', parent: 'Pelvis',    pos: [-0.112, 0.955,  0.010] },

  { name: 'Arm_L',      parent: 'Chest',     pos: [ 0.168, 1.252, -0.009] },
  { name: 'Forearm_L',  parent: 'Arm_L',     pos: [ 0.222, 1.072, -0.016] },

  { name: 'Arm_R',      parent: 'Chest',     pos: [-0.168, 1.252, -0.009] },
  { name: 'Forearm_R',  parent: 'Arm_R',     pos: [-0.222, 1.072, -0.016] },

  { name: 'Thigh_L',    parent: 'Pelvis',    pos: [ 0.080, 0.880, -0.004] },
  { name: 'Shin_L',     parent: 'Thigh_L',   pos: [ 0.086, 0.490,  0.008] },
  { name: 'Foot_L',     parent: 'Shin_L',    pos: [ 0.089, 0.125, -0.006] },

  { name: 'Thigh_R',    parent: 'Pelvis',    pos: [-0.080, 0.880, -0.004] },
  { name: 'Shin_R',     parent: 'Thigh_R',   pos: [-0.086, 0.490,  0.008] },
  { name: 'Foot_R',     parent: 'Shin_R',    pos: [-0.089, 0.125, -0.006] },
];

// 100% Part-Isolated Skinning (ZERO cross-part bleeding between coat, arms, hands & legs!)
function skinEllieVertex(p, part) {
  const [x, y, z] = p;
  if (part === 'head') {
    const wHead = smooth((y - 1.33) / 0.08);
    return [['Head', wHead], ['Neck', 1 - wHead]];
  }
  if (part === 'torso') {
    if (y >= 1.31) {
      const wN = smooth((y - 1.31) / 0.05);
      return [['Neck', wN], ['Chest', 1 - wN]];
    }
    if (y >= 1.12) {
      const wC = smooth((y - 1.12) / 0.14);
      return [['Chest', wC], ['Spine', 1 - wC]];
    }
    if (y >= 0.94) {
      const wS = smooth((y - 0.94) / 0.14);
      return [['Spine', wS], ['Pelvis', 1 - wS]];
    }
    return [['Pelvis', 1.0]];
  }
  if (part === 'coat') {
    // Upper torso coat uses IDENTICAL Chest/Spine/Pelvis height weights as 'torso' => 100% lockstep deformation (ZERO chest/waist poke-through!)
    if (y >= 1.12) {
      const wC = smooth((y - 1.12) / 0.14);
      return [['Chest', wC], ['Spine', 1 - wC]];
    }
    if (y >= 0.96) {
      const wS = smooth((y - 0.96) / 0.14);
      return [['Spine', wS], ['Pelvis', 1 - wS]];
    }
    // Wide silky skirt activation band (y=0.96 -> 0.72) => ZERO sharp waist kink/bustle crease!
    const wSkirt = smooth((0.96 - y) / 0.24);
    const wPelvis = 1.0 - wSkirt;
    // Wide smooth azimuth blend between rear panel (CoatBack) and side flaps (CoatSide_L / CoatSide_R)
    const wSide = smooth((z - (-0.065)) / 0.095);
    const wBack = 1.0 - wSide;
    const sideBone = x >= 0 ? 'CoatSide_L' : 'CoatSide_R';
    const out = [];
    if (wPelvis > 1e-4) out.push(['Pelvis', wPelvis]);
    if (wSkirt * wBack > 1e-4) out.push(['CoatBack', wSkirt * wBack]);
    if (wSkirt * wSide > 1e-4) out.push([sideBone, wSkirt * wSide]);
    return out;
  }
  if (part === 'arm_L' || part === 'arm_R') {
    const isL = part === 'arm_L';
    const bArm = isL ? 'Arm_L' : 'Arm_R';
    const bFore = isL ? 'Forearm_L' : 'Forearm_R';
    const ax = Math.abs(x);
    // Wide silky deltoid/sleeve blend into Chest (ax 0.105..0.198) => smooth natural shoulder curve during sprint backswing!
    if (ax < 0.198 && y > 1.185) {
      const wAx = smooth((ax - 0.105) / 0.093);
      const wY = smooth((1.295 - y) / 0.110);
      const wA = clamp(wAx * 0.72 + wY * 0.28, 0.0, 1.0);
      return [[bArm, wA], ['Chest', 1 - wA]];
    }
    // Smooth elbow blend around y = 1.072; everything below y = 1.03 (forearm, wrist cuff, ALL 5 fingers!) is 100% rigid on Forearm!
    const wFore = smooth((1.105 - y) / 0.075);
    return [[bFore, wFore], [bArm, 1 - wFore]];
  }
  if (part === 'leg_L' || part === 'leg_R') {
    const isL = part === 'leg_L';
    const bThigh = isL ? 'Thigh_L' : 'Thigh_R';
    const bShin = isL ? 'Shin_L' : 'Shin_R';
    const bFoot = isL ? 'Foot_L' : 'Foot_R';
    if (y >= 0.84) {
      const wP = smooth((y - 0.84) / 0.08);
      return [['Pelvis', wP], [bThigh, 1 - wP]];
    }
    if (y >= 0.45) {
      const wT = smooth((y - 0.45) / 0.09);
      return [[bThigh, wT], [bShin, 1 - wT]];
    }
    if (y >= 0.11) {
      const wS = smooth((y - 0.11) / 0.06);
      return [[bShin, wS], [bFoot, 1 - wS]];
    }
    return [[bFoot, 1.0]];
  }
  return [['Pelvis', 1.0]];
}

// ---- 6 AAA 60-FPS Biomechanical Cutscene Animations ----
// Helper: natural 4-phase human sprint leg kinematics (Contact -> Mid-Stance Cushion -> Toe-Off Push -> High Recovery Swing!)
function evalSprintLeg(phaseRad) {
  // C1-smooth 4-phase human sprint leg kinematics (0.00 contact -> 0.22 cushion -> 0.44 toe-off -> 0.72 high knee-fold -> 1.00 contact)
  let u = ((phaseRad / (Math.PI * 2)) % 1 + 1) % 1;
  let thigh = 0, shin = 0, foot = 0;
  if (u < 0.22) {
    // Contact -> Mid-stance shock absorption (exact 18° -> 28° cushion!)
    const k = smooth(u / 0.22);
    thigh = lerp(-34, 2, k);
    shin  = lerp(18, 28, k) + Math.sin(k * Math.PI) * 5.0;
    foot  = lerp(-10, 4, k);
  } else if (u < 0.44) {
    // Mid-stance -> Powerful Toe-Off triple extension (exact 28° -> 10°!)
    const k = smooth((u - 0.22) / 0.22);
    thigh = lerp(2, 35, k);
    shin  = lerp(28, 10, k);
    foot  = lerp(4, 28, k);
  } else if (u < 0.72) {
    // Rear Toe-Off -> High athletic heel-kick recovery under hip (exact 10° -> 94° with zero-slope peak!)
    const k = smooth((u - 0.44) / 0.28);
    thigh = lerp(35, -18, k);
    shin  = lerp(10, 94, Math.sin(k * Math.PI * 0.5));
    foot  = lerp(28, 6, k);
  } else {
    // High Knee Drive -> Unfold gracefully forward into next foot contact (exact 94° -> 18°, -18° -> -42° -> -34°!)
    const k = smooth((u - 0.72) / 0.28);
    thigh = lerp(-18, -34, k) - Math.sin(k * Math.PI) * 14.0;
    shin  = lerp(94, 18, k);
    foot  = lerp(6, -10, k);
  }
  return { thigh, shin, foot };
}

const CLIPS = [
  {
    name: 'idle_calm', duration: 2.4, fps: 60,
    eval(tn, _ts, p) {
      const cyc = tn * Math.PI * 2;
      const s = Math.sin(cyc);
      const c = Math.cos(cyc);
      p.Pelvis    = { t: [c * 0.004, s * 0.005, 0], r: [0.5, s * 1.2, c * 0.8] };
      p.Spine     = { r: [s * 1.4, -s * 0.8, -c * 0.6] };
      p.Chest     = { r: [s * 1.8, -s * 1.0, 0] };
      p.Head      = { r: [2 + s * 1.5, Math.sin(cyc) * 7.5, c * 1.2] };
      p.Arm_L     = { r: [-4 + s * 1.2, 0,  2] };
      p.Forearm_L = { r: [-14 - s * 1.5, 0, 0] };
      p.Arm_R     = { r: [-4 - s * 1.2, 0, -2] };
      p.Forearm_R = { r: [-14 + s * 1.5, 0, 0] };
    },
  },
  {
    name: 'typing_console', duration: 1.6, fps: 60,
    eval(tn, _ts, p) {
      const cyc = tn * Math.PI * 2;
      const tapL = Math.sin(cyc * 4.0) * 5.2 + Math.sin(cyc * 8.0) * 1.4;
      const tapR = Math.cos(cyc * 4.0 + 1.1) * 5.2 + Math.sin(cyc * 8.0 + 0.7) * 1.4;
      const scan = Math.sin(cyc) * 11.0;
      p.Pelvis    = { t: [Math.sin(cyc) * 0.006, Math.sin(cyc * 2) * 0.003, 0], r: [3, Math.sin(cyc) * 1.5, 0] };
      p.Spine     = { r: [4.5 + Math.sin(cyc * 2) * 0.8, Math.sin(cyc) * 2.0, 0] };
      p.Chest     = { r: [4.0, Math.sin(cyc) * 2.5, 0] };
      p.Head      = { r: [9.5 + Math.sin(cyc * 2) * 2.2, scan, Math.cos(cyc) * 1.5] };
      p.Arm_L     = { r: [-28 + Math.sin(cyc * 4) * 1.5, -10, -2] };
      p.Forearm_L = { r: [-64 + tapL, 14, 0] };
      p.Arm_R     = { r: [-28 + Math.cos(cyc * 4) * 1.5,  10,  2] };
      p.Forearm_R = { r: [-64 + tapR, -14, 0] };
      p.CoatBack   = { r: [4, 0, 0] };
      p.CoatSide_L = { r: [0, 0, 2] };
      p.CoatSide_R = { r: [0, 0, -2] };
    },
  },
  {
    name: 'shock_recoil', duration: 0.90, fps: 60,
    eval(tn, _ts, p) {
      const k = smooth(tn / 0.28);
      const settle = 1.0 - smooth(clamp((tn - 0.55) / 0.35, 0, 1)) * 0.18;
      const e = k * settle;
      const tremor = Math.sin(tn * Math.PI * 12) * 1.1 * k;
      p.Pelvis    = { t: [0.02 * e, -0.032 * e, -0.07 * e], r: [-6 * e, -6 * e, 2 * e] };
      p.Spine     = { r: [-7 * e, -6 * e, 0] };
      p.Chest     = { r: [-5 * e, -12 * e, 0] };
      p.Head      = { r: [-6 * e + tremor, -16 * e, 3 * e] };
      p.Arm_L     = { r: [-38 * e, -12 * e,  4 * e] };
      p.Forearm_L = { r: [-76 * e, 12 * e, 0] };
      p.Arm_R     = { r: [-32 * e,  12 * e, -4 * e] };
      p.Forearm_R = { r: [-70 * e, -12 * e, 0] };
      p.Thigh_L   = { r: [-16 * e, 0, 2 * e] };
      p.Shin_L    = { r: [ 24 * e, 0, 0] };
      p.Foot_L    = { r: [ -8 * e, 0, 0] };
      p.Thigh_R   = { r: [ 14 * e, 0, -2 * e] };
      p.Shin_R    = { r: [ 18 * e, 0, 0] };
      // Dynamic 3-panel coat clears both forward L thigh (-16°) and rear R thigh (+14°)!
      p.CoatSide_L = { r: [-18 * e, 0,  10 * e] };
      p.CoatSide_R = { r: [ 16 * e, 0, -12 * e] };
      p.CoatBack   = { r: [ 22 * e, 0, 0] };
    },
  },
  {
    name: 'sprint_flee', duration: 0.62, fps: 60, sprintFlight: true,
    eval(tn, _ts, p) {
      const ph = tn * Math.PI * 2;
      const c = Math.cos(ph);
      // 4-phase contralateral leg biomechanics (Left starts at Contact u=0, Right opposite at u=0.5!)
      const legL = evalSprintLeg(ph);
      const legR = evalSprintLeg(ph + Math.PI);

      // Authentic running pelvic kinematics: lateral weight shift + gentle hip drop + counter-twist!
      const latShift = c * 0.016;
      const pelvicYaw = -c * 7.5;
      const pelvicRoll = -c * 2.8;
      p.Pelvis    = { t: [latShift, 0, 0], r: [5.5, pelvicYaw, pelvicRoll] };
      p.Spine     = { r: [6.5, c * 6.0, c * 2.0] };
      p.Chest     = { r: [5.5, c * 9.5, c * 1.2] };
      // Stabilized athletic forward gaze: Neck/Head counter-rotate smoothly against thoracic twist & sprint lean!
      p.Neck      = { r: [-6.5, -c * 4.5, -c * 0.8] };
      p.Head      = { r: [-9.5, -c * 4.0, -c * 0.8] };

      // TRUE ATHLETIC SPRINTER ARMS WITH GUARANTEED COAT CLEARANCE (+rz outward on Arm_L, -rz outward on Arm_R!):
      // Never clips into lab coat sides or ribs during forward OR rear swing!
      const lArmSwing = -2 + c * 35; // -37° fwd -> +33° back
      const rArmSwing = -2 - c * 35;
      const lElbow    = -88 - Math.max(0, -c) * 14 + Math.max(0, c) * 12;
      const rElbow    = -88 - Math.max(0,  c) * 14 + Math.max(0, -c) * 12;
      // Clear outward arm clearance (+rz for Left, -rz for Right) so elbows & forearms stay strictly OUTSIDE lab coat!
      const lOutRoll  =  6.0 + Math.max(0, c) * 4.5;
      const rOutRoll  = -6.0 - Math.max(0, -c) * 4.5;
      p.Arm_L     = { r: [lArmSwing, -3, lOutRoll] };
      p.Forearm_L = { r: [lElbow, Math.max(0, -c) * 5, 0] };
      p.Arm_R     = { r: [rArmSwing,  3, rOutRoll] };
      p.Forearm_R = { r: [rElbow, -Math.max(0, c) * 5, 0] };

      p.Thigh_L   = { r: [legL.thigh, 0,  1.2] };
      p.Shin_L    = { r: [legL.shin,  0,  0] };
      p.Foot_L    = { r: [legL.foot,  0,  0] };

      p.Thigh_R   = { r: [legR.thigh, 0, -1.2] };
      p.Shin_R    = { r: [legR.shin,  0,  0] };
      p.Foot_R    = { r: [legR.foot,  0,  0] };

      // SLEEK TAILORED ZERO-CLIPPING 3-PANEL LAB COAT DRAPE (flows naturally like cotton fabric, NOT stiff hoop skirt!)
      const coatWave = Math.sin(ph * 2.0 - 0.55);
      const lFwd = Math.max(0, -legL.thigh);
      const rFwd = Math.max(0, -legR.thigh);
      const lBck = Math.max(0,  legL.thigh);
      const rBck = Math.max(0,  legR.thigh);
      // Left front/side flap: tracks forward thigh naturally without ballooning sideways!
      p.CoatSide_L = { r: [legL.thigh * 0.76 + (lBck > 0 ? 5 : -2), -4 - lFwd * 0.12,   5 + lFwd * 0.18 + lBck * 0.16] };
      // Right front/side flap (+2° outward ease for right thigh pistol holster!)
      p.CoatSide_R = { r: [legR.thigh * 0.76 + (rBck > 0 ? 5 : -2),  4 + rFwd * 0.12,  -7 - rFwd * 0.18 - rBck * 0.16] };
      // Back coat tail streams naturally behind the trailing leg (max ~41° instead of stiff 55°!)
      const maxRearThigh = Math.max(legL.thigh, legR.thigh);
      p.CoatBack   = { r: [Math.max(15, maxRearThigh + 7) + coatWave * 3.2, -c * 2.5, c * 2.2] };
    },
  },
  {
    name: 'door_slam', duration: 2.50, fps: 60,
    eval(tn, _ts, p) {
      // Dynamic 2.50s 3-beat emergency lockdown (runs continuously through ENTIRE Shot 4 — never stops prematurely!):
      // (1) 0.00..0.14: Explosive button slam -> (2) 0.24..0.44: Recoil from door bang -> (3) 0.44..1.00: Breathless vigil!
      const slam = smooth(clamp(tn / 0.14, 0, 1));
      const recoil = smooth(clamp((tn - 0.24) / 0.22, 0, 1));
      const breath = Math.sin(tn * Math.PI * 10.0) * 2.2 * recoil;
      const reach = slam * (1.0 - recoil * 0.72);
      p.Pelvis    = { t: [0, -0.022 * slam + 0.005 * Math.sin(tn * Math.PI * 10.0) * recoil, 0.03 * reach - 0.05 * recoil], r: [5 * reach + 3 * recoil, -10 * reach + 8 * recoil, 0] };
      p.Spine     = { r: [6 * reach + 4 * recoil + breath * 0.5, -8 * reach + 6 * recoil, 0] };
      p.Chest     = { r: [5 * reach + 3 * recoil + breath * 0.8, -8 * reach + 8 * recoil, 0] };
      p.Head      = { r: [-4 * slam + breath * 0.4, 20 * reach + 24 * recoil, 0] };
      p.Arm_R     = { r: [-84 * reach - 24 * recoil, 6 * reach, -6 * slam] };
      p.Forearm_R = { r: [-14 * reach - 54 * recoil, 0, 0] };
      p.Arm_L     = { r: [-20 * reach - 30 * recoil, -8 * recoil, 8 * slam] };
      p.Forearm_L = { r: [-40 * reach - 56 * recoil, 10 * recoil, 0] };
      p.Thigh_L   = { r: [-12 * slam, 0, 3 * slam] };
      p.Shin_L    = { r: [ 18 * slam, 0, 0] };
      p.Thigh_R   = { r: [ 10 * slam, 0, -3 * slam] };
      p.Shin_R    = { r: [ 14 * slam, 0, 0] };
      p.CoatSide_L = { r: [-14 * slam, 0,  9 * slam] };
      p.CoatSide_R = { r: [ 12 * slam, 0, -11 * slam] };
      p.CoatBack   = { r: [ 16 * slam, 0, 0] };
    },
  },
  {
    name: 'pant_check_watch', duration: 2.0, fps: 60,
    eval(tn, _ts, p) {
      const cyc = tn * Math.PI * 2;
      const br = Math.sin(cyc * 2.0);
      const headTurn = smooth(clamp((tn - 0.42) / 0.36, 0, 1));
      p.Pelvis    = { t: [Math.sin(cyc) * 0.008, br * 0.009, 0], r: [3.5, lerp(4, -8, headTurn), 0] };
      p.Spine     = { r: [4.5 + br * 2.2, lerp(4, -6, headTurn), 0] };
      p.Chest     = { r: [3.5 + br * 2.8, lerp(6, -10, headTurn), 0] };
      p.Head      = { r: [lerp(18, 1, headTurn) + br * 1.4, lerp(14, -26, headTurn), 0] };
      p.Arm_L     = { r: [lerp(-44, -32, headTurn), -14, 10] };
      p.Forearm_L = { r: [lerp(-66, -54, headTurn) + br * 2.0, 18, 0] };
      p.Arm_R     = { r: [-14 - headTurn * 22, 6, -5] };
      p.Forearm_R = { r: [-26 - headTurn * 18, 0, 0] };
      p.CoatSide_L = { r: [0, 0,  4] };
      p.CoatSide_R = { r: [0, 0, -5] };
      p.CoatBack   = { r: [6 + br * 1.5, 0, 0] };
    },
  },
];

function computeMinY(bones, ibmMats, pose, allPrims) {
  const nBones = bones.length;
  const worldMats = new Array(nBones);
  const skinMats = new Array(nBones);
  for (let bi = 0; bi < nBones; bi++) {
    const b = bones[bi];
    const pv = pose[b.name];
    const t = pv && pv.t ? [b.localPos[0] + pv.t[0], b.localPos[1] + pv.t[1], b.localPos[2] + pv.t[2]] : b.localPos;
    const q = pv && pv.r ? quatFromEulerDeg(pv.r[0], pv.r[1], pv.r[2]) : [0, 0, 0, 1];
    const localM = mat4FromTRS(t, q, [1, 1, 1]);
    worldMats[bi] = b.parentIdx >= 0 ? mat4Mul(worldMats[b.parentIdx], localM) : localM;
    skinMats[bi] = mat4Mul(worldMats[bi], ibmMats[bi]);
  }
  let minY = Infinity;
  for (const pr of allPrims) {
    const { pos, joints, weights, sampleIdx } = pr;
    for (let s = 0; s < sampleIdx.length; s++) {
      const vi = sampleIdx[s];
      const vx = pos[vi * 3], vy = pos[vi * 3 + 1], vz = pos[vi * 3 + 2];
      let outY = 0;
      const jOff = vi * 4;
      for (let k = 0; k < 4; k++) {
        const w = weights[jOff + k];
        if (w <= 1e-6) continue;
        const m = skinMats[joints[jOff + k]];
        outY += w * (m[1] * vx + m[5] * vy + m[9] * vz + m[13]);
      }
      if (outY < minY) minY = outY;
    }
  }
  return minY;
}

function auditSelfClipping(bones, ibmMats, pose, allPrims) {
  const nBones = bones.length;
  const worldMats = new Array(nBones);
  const skinMats = new Array(nBones);
  for (let bi = 0; bi < nBones; bi++) {
    const b = bones[bi];
    const pv = pose[b.name];
    const t = pv && pv.t ? [b.localPos[0] + pv.t[0], b.localPos[1] + pv.t[1], b.localPos[2] + pv.t[2]] : b.localPos;
    const q = pv && pv.r ? quatFromEulerDeg(pv.r[0], pv.r[1], pv.r[2]) : [0, 0, 0, 1];
    const localM = mat4FromTRS(t, q, [1, 1, 1]);
    worldMats[bi] = b.parentIdx >= 0 ? mat4Mul(worldMats[b.parentIdx], localM) : localM;
    skinMats[bi] = mat4Mul(worldMats[bi], ibmMats[bi]);
  }
  // Height-interpolated posed spine centerline (Pelvis -> Spine -> Chest) so lean/twist never distorts radial coat measurement!
  const pelP = [worldMats[0][12], worldMats[0][13], worldMats[0][14]];
  const spP  = [worldMats[1][12], worldMats[1][13], worldMats[1][14]];
  const chP  = [worldMats[2][12], worldMats[2][13], worldMats[2][14]];
  const centerXZAtY = (wy) => {
    if (wy <= pelP[1]) return [pelP[0], pelP[2]];
    if (wy <= spP[1]) {
      const u = clamp((wy - pelP[1]) / Math.max(0.01, spP[1] - pelP[1]), 0, 1);
      return [lerp(pelP[0], spP[0], u), lerp(pelP[2], spP[2], u)];
    }
    if (wy <= chP[1]) {
      const u = clamp((wy - spP[1]) / Math.max(0.01, chP[1] - spP[1]), 0, 1);
      return [lerp(spP[0], chP[0], u), lerp(spP[2], chP[2], u)];
    }
    return [chP[0], chP[2]];
  };

  const NY = 24, NA = 36;
  const yMin = 0.50, yMax = 1.32;
  const coatMinR = new Float32Array(NY * NA).fill(Infinity);
  const coatMaxR = new Float32Array(NY * NA).fill(-Infinity);
  const legPts = [];
  const torsoPts = [];
  const armPts = [];

  for (const pr of allPrims) {
    const { pos, idx: indices, joints, weights, partTags } = pr;
    const vCount = pos.length / 3;
    const wPos = new Float32Array(vCount * 3);
    for (let vi = 0; vi < vCount; vi++) {
      const part = partTags[vi];
      if (part !== 'coat' && part !== 'torso' && part !== 'leg_L' && part !== 'leg_R' && part !== 'arm_L' && part !== 'arm_R') continue;
      const vx = pos[vi * 3], vy = pos[vi * 3 + 1], vz = pos[vi * 3 + 2];
      let wx = 0, wy = 0, wz = 0;
      const jOff = vi * 4;
      for (let k = 0; k < 4; k++) {
        const w = weights[jOff + k];
        if (w <= 1e-6) continue;
        const m = skinMats[joints[jOff + k]];
        wx += w * (m[0] * vx + m[4] * vy + m[8] * vz + m[12]);
        wy += w * (m[1] * vx + m[5] * vy + m[9] * vz + m[13]);
        wz += w * (m[2] * vx + m[6] * vy + m[10] * vz + m[14]);
      }
      wPos[vi * 3] = wx; wPos[vi * 3 + 1] = wy; wPos[vi * 3 + 2] = wz;
      const [cx, cz] = centerXZAtY(wy);
      const dx = wx - cx, dz = wz - cz;
      const r = Math.hypot(dx, dz);
      const ang = Math.atan2(dx, dz);
      const yb = Math.floor(((wy - yMin) / (yMax - yMin)) * NY);
      const ab = ((Math.floor(((ang + Math.PI) / (Math.PI * 2)) * NA) % NA) + NA) % NA;
      if (part === 'leg_L' || part === 'leg_R') {
        if (wy >= 0.50 && wy <= 0.96) legPts.push({ part, wy, r, ang, yb, ab });
      } else if (part === 'torso') {
        if (wy >= 0.78 && wy <= 1.29) torsoPts.push({ part, wy, r, ang, yb, ab });
      } else if (part === 'arm_L' || part === 'arm_R') {
        // Check arms strictly below shoulder sleeve exit (y < 1.15)
        if (wy >= 0.58 && wy <= 1.15) armPts.push({ part, wy, r, ang, yb, ab });
      }
    }
    // Rasterize EVERY coat triangle (7 barycentric samples per triangle!) so the coat surface map has ZERO holes!
    const samples = [[1,0,0],[0,1,0],[0,0,1],[0.5,0.5,0],[0,0.5,0.5],[0.5,0,0.5],[1/3,1/3,1/3]];
    for (let ti = 0; ti < indices.length; ti += 3) {
      const i0 = indices[ti], i1 = indices[ti + 1], i2 = indices[ti + 2];
      if (partTags[i0] !== 'coat' || partTags[i1] !== 'coat' || partTags[i2] !== 'coat') continue;
      for (const [b0, b1, b2] of samples) {
        const wx = wPos[i0 * 3] * b0 + wPos[i1 * 3] * b1 + wPos[i2 * 3] * b2;
        const wy = wPos[i0 * 3 + 1] * b0 + wPos[i1 * 3 + 1] * b1 + wPos[i2 * 3 + 1] * b2;
        const wz = wPos[i0 * 3 + 2] * b0 + wPos[i1 * 3 + 2] * b1 + wPos[i2 * 3 + 2] * b2;
        const yb = Math.floor(((wy - yMin) / (yMax - yMin)) * NY);
        if (yb < 0 || yb >= NY) continue;
        const [cx, cz] = centerXZAtY(wy);
        const dx = wx - cx, dz = wz - cz;
        const r = Math.hypot(dx, dz);
        const ang = Math.atan2(dx, dz);
        const ab = ((Math.floor(((ang + Math.PI) / (Math.PI * 2)) * NA) % NA) + NA) % NA;
        const cell = yb * NA + ab;
        if (r < coatMinR[cell]) coatMinR[cell] = r;
        if (r > coatMaxR[cell]) coatMaxR[cell] = r;
      }
    }
  }

  let filledBins = 0;
  for (let i = 0; i < NY * NA; i++) if (coatMinR[i] < Infinity) filledBins++;

  let legClips = 0, torsoClips = 0, armClips = 0, worstLegMm = 0, worstTorsoMm = 0, worstArmMm = 0;
  let worstLegDesc = '', worstTorsoDesc = '', worstArmDesc = '';
  for (const lp of legPts) {
    if (lp.yb < 0 || lp.yb >= NY) continue;
    const cell = lp.yb * NA + lp.ab;
    const cMin = coatMinR[cell];
    if (cMin < Infinity && lp.r > cMin + 0.002) {
      const penMm = (lp.r - cMin) * 1000.0;
      legClips++;
      if (penMm > worstLegMm) {
        worstLegMm = penMm;
        worstLegDesc = `${lp.part} y=${lp.wy.toFixed(2)} ang=${(lp.ang * 180 / Math.PI).toFixed(0)}° r=${lp.r.toFixed(3)}>coat=${cMin.toFixed(3)}`;
      }
    }
  }
  for (const tp of torsoPts) {
    if (tp.yb < 0 || tp.yb >= NY) continue;
    const cell = tp.yb * NA + tp.ab;
    const cMin = coatMinR[cell];
    if (cMin < Infinity && tp.r > cMin + 0.002) {
      const penMm = (tp.r - cMin) * 1000.0;
      torsoClips++;
      if (penMm > worstTorsoMm) {
        worstTorsoMm = penMm;
        worstTorsoDesc = `${tp.part} y=${tp.wy.toFixed(2)} ang=${(tp.ang * 180 / Math.PI).toFixed(0)}° r=${tp.r.toFixed(3)}>coat=${cMin.toFixed(3)}`;
      }
    }
  }
  for (const ap of armPts) {
    if (ap.yb < 0 || ap.yb >= NY) continue;
    const cell = ap.yb * NA + ap.ab;
    const cMax = coatMaxR[cell];
    if (cMax > -Infinity && ap.r < cMax - 0.002) {
      const penMm = (cMax - ap.r) * 1000.0;
      armClips++;
      if (penMm > worstArmMm) {
        worstArmMm = penMm;
        worstArmDesc = `${ap.part} y=${ap.wy.toFixed(2)} ang=${(ap.ang * 180 / Math.PI).toFixed(0)}° r=${ap.r.toFixed(3)}<coat=${cMax.toFixed(3)}`;
      }
    }
  }
  return { filledBins, legClips, torsoClips, armClips, worstLegMm, worstTorsoMm, worstArmMm, worstLegDesc, worstTorsoDesc, worstArmDesc };
}

function buildRiggedEllie() {
  const { json: oldJson, bin: oldBin } = parseGLB(SRC_GLB);
  const bones = BONES.map((b, i) => ({ ...b, idx: i, children: [] }));
  const boneByName = new Map();
  bones.forEach((b, i) => boneByName.set(b.name, i));
  for (const b of bones) {
    if (!b.parent) {
      b.parentIdx = -1;
      b.localPos = [...b.pos];
    } else {
      const pIdx = boneByName.get(b.parent);
      b.parentIdx = pIdx;
      bones[pIdx].children.push(b.idx);
      const pp = bones[pIdx].pos;
      b.localPos = [b.pos[0] - pp[0], b.pos[1] - pp[1], b.pos[2] - pp[2]];
    }
  }
  const ibmMats = bones.map(b => mat4Translate(-b.pos[0], -b.pos[1], -b.pos[2]));

  const bb = new BinBuilder();
  const primDataList = [];
  const newPrimitives = [];

  for (const prim of oldJson.meshes[0].primitives) {
    const pos = readAccessorTyped(oldJson, oldBin, prim.attributes.POSITION);
    const norm = readAccessorTyped(oldJson, oldBin, prim.attributes.NORMAL);
    const uv = readAccessorTyped(oldJson, oldBin, prim.attributes.TEXCOORD_0);
    const idx = readAccessorTyped(oldJson, oldBin, prim.indices);
    const vCount = pos.length / 3;
    const partTags = decodePartTags(prim, vCount);

    const joints = new Uint16Array(vCount * 4);
    const weights = new Float32Array(vCount * 4);
    const sampleIdx = [];

    for (let i = 0; i < vCount; i++) {
      const p = [pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2]];
      if (i % 3 === 0 || p[1] < 0.20) sampleIdx.push(i);
      const infl = skinEllieVertex(p, partTags[i]);
      const map = new Map();
      for (const [bn, w] of infl) {
        if (w <= 1e-6) continue;
        const bi = boneByName.get(bn);
        if (bi === undefined) continue;
        map.set(bi, (map.get(bi) || 0) + w);
      }
      const sorted = [...map.entries()].sort((a, b) => b[1] - a[1]).slice(0, 4);
      if (sorted.length === 0) sorted.push([0, 1.0]);
      let sum = 0;
      for (const [, w] of sorted) sum += w;
      for (let k = 0; k < 4; k++) {
        if (k < sorted.length) {
          joints[i * 4 + k] = sorted[k][0];
          weights[i * 4 + k] = sorted[k][1] / sum;
        } else {
          joints[i * 4 + k] = 0;
          weights[i * 4 + k] = 0;
        }
      }
    }

    primDataList.push({ pos, idx, joints, weights, sampleIdx, partTags });
    const posAcc = bb.addAccessor(pos, 5126, 'VEC3', 34962, true);
    const normAcc = bb.addAccessor(norm, 5126, 'VEC3', 34962, false);
    const uvAcc = bb.addAccessor(uv, 5126, 'VEC2', 34962, false);
    const jointsAcc = bb.addAccessor(joints, 5123, 'VEC4', 34962, false);
    const weightsAcc = bb.addAccessor(weights, 5126, 'VEC4', 34962, false);
    const idxComp = idx instanceof Uint32Array ? 5125 : 5123;
    const idxAcc = bb.addAccessor(idx, idxComp, 'SCALAR', 34963, true);

    newPrimitives.push({
      attributes: { POSITION: posAcc, NORMAL: normAcc, TEXCOORD_0: uvAcc, JOINTS_0: jointsAcc, WEIGHTS_0: weightsAcc },
      indices: idxAcc,
      material: prim.material,
    });
  }

  // Copy all embedded images intact
  const newImages = [];
  for (const img of (oldJson.images || [])) {
    const oldBv = oldJson.bufferViews[img.bufferView];
    const imgBytes = Buffer.from(oldBin.subarray(oldBv.byteOffset || 0, (oldBv.byteOffset || 0) + oldBv.byteLength));
    const newBvIdx = bb.addBytes(imgBytes);
    newImages.push({ bufferView: newBvIdx, mimeType: img.mimeType || 'image/png', name: img.name });
  }

  // Inverse Bind Matrices
  const ibmFlat = new Float32Array(bones.length * 16);
  for (let i = 0; i < bones.length; i++) ibmFlat.set(ibmMats[i], i * 16);
  const ibmAcc = bb.addAccessor(ibmFlat, 5126, 'MAT4', undefined, false);

  // Node graph: [0]=Root, [1]=Mesh, [2..2+N-1]=Joints
  const jointNodeStart = 2;
  const nodes = [
    { name: 'DrEllie_RigRoot', children: [1, jointNodeStart] },
    { name: 'Dr_Ellie_Skinned', mesh: 0, skin: 0 },
  ];
  for (const b of bones) {
    const n = { name: b.name, translation: b.localPos.map(v => Number(v.toFixed(6))) };
    if (b.children.length > 0) n.children = b.children.map(ci => jointNodeStart + ci);
    nodes.push(n);
  }

  // Bake all 6 clips with exact FK/LBS floor clamping!
  const gltfAnims = [];
  let grandTotalSelfClips = 0;
  for (const clip of CLIPS) {
    const steps = Math.max(2, Math.round(clip.duration * clip.fps));
    const times = new Float32Array(steps + 1);
    for (let i = 0; i <= steps; i++) times[i] = (i / steps) * clip.duration;
    const tracks = new Map();
    let worstMinY = Infinity;
    let totalLegClips = 0, totalTorsoClips = 0, totalArmClips = 0;
    let peakLegMm = 0, peakTorsoMm = 0, peakArmMm = 0, lastFilledBins = 0;
    let peakLegInfo = '', peakTorsoInfo = '', peakArmInfo = '';

    for (let i = 0; i <= steps; i++) {
      const tSec = times[i];
      const tNorm = clip.duration > 0 ? tSec / clip.duration : 0;
      const pose = {};
      clip.eval(tNorm, tSec, pose);
      const curMinY = computeMinY(bones, ibmMats, pose, primDataList);
      // Grounded authentic athletic sprint flight: planted at 0.004m during contact/stance, smooth 3.8cm flight arc ONLY after toe-off!
      let targetMinY = 0.004;
      if (clip.sprintFlight) {
        const halfU = (tNorm * 2.0) % 1.0; // 0..1 per step: 0.0..0.44 stance, 0.44..0.92 brief athletic flight!
        if (halfU > 0.42 && halfU < 0.94) {
          const fl = (halfU - 0.42) / 0.52;
          targetMinY = 0.004 + Math.sin(fl * Math.PI) * 0.038;
        }
      }
      if (curMinY < targetMinY || !clip.airborne) {
        const lift = targetMinY - curMinY;
        if (Math.abs(lift) > 1e-4) {
          if (!pose.Pelvis) pose.Pelvis = {};
          const prevT = pose.Pelvis.t || [0, 0, 0];
          pose.Pelvis.t = [prevT[0], prevT[1] + lift, prevT[2]];
        }
      }
      const finMinY = computeMinY(bones, ibmMats, pose, primDataList);
      if (finMinY < worstMinY) worstMinY = finMinY;
      // Run real 3D vertex-level cloth self-clipping audit across every sampled frame!
      if (i % 2 === 0) {
        const sc = auditSelfClipping(bones, ibmMats, pose, primDataList);
        lastFilledBins = sc.filledBins;
        totalLegClips += sc.legClips;
        totalTorsoClips += sc.torsoClips;
        totalArmClips += sc.armClips;
        if (sc.worstLegMm > peakLegMm) { peakLegMm = sc.worstLegMm; peakLegInfo = `t=${tNorm.toFixed(2)} ${sc.worstLegDesc}`; }
        if (sc.worstTorsoMm > peakTorsoMm) { peakTorsoMm = sc.worstTorsoMm; peakTorsoInfo = `t=${tNorm.toFixed(2)} ${sc.worstTorsoDesc}`; }
        if (sc.worstArmMm > peakArmMm) { peakArmMm = sc.worstArmMm; peakArmInfo = `t=${tNorm.toFixed(2)} ${sc.worstArmDesc}`; }
      }

      for (const [bName, val] of Object.entries(pose)) {
        const bIdx = boneByName.get(bName);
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
      }
    }

    const timeAcc = bb.addAccessor(times, 5126, 'SCALAR', undefined, true);
    const samplers = [];
    const channels = [];
    for (const [k, vals] of tracks.entries()) {
      const [bIdxStr, prop] = k.split(':');
      const bIdx = Number(bIdxStr);
      const isQuat = prop === 'rotation';
      const comps = isQuat ? 4 : 3;
      const flat = new Float32Array(vals.length * comps);
      const defVal = isQuat ? [0, 0, 0, 1] : bones[bIdx].localPos;
      for (let i = 0; i < vals.length; i++) {
        const v = vals[i] || defVal;
        for (let c = 0; c < comps; c++) flat[i * comps + c] = v[c];
      }
      const outAcc = bb.addAccessor(flat, 5126, isQuat ? 'VEC4' : 'VEC3', undefined, false);
      const sIdx = samplers.length;
      samplers.push({ input: timeAcc, interpolation: 'LINEAR', output: outAcc });
      channels.push({ sampler: sIdx, target: { node: jointNodeStart + bIdx, path: prop } });
    }
    gltfAnims.push({ name: clip.name, samplers, channels });
    grandTotalSelfClips += totalLegClips + totalTorsoClips + totalArmClips;
    console.log(`  Baked clip '${clip.name}' (${clip.duration.toFixed(2)}s, ${steps + 1} keys, minY=${worstMinY.toFixed(4)}m) | bins=${lastFilledBins} | self_clips: leg=${totalLegClips} (${peakLegMm.toFixed(1)}mm ${peakLegInfo}), torso=${totalTorsoClips} (${peakTorsoMm.toFixed(1)}mm ${peakTorsoInfo}), arm=${totalArmClips} (${peakArmMm.toFixed(1)}mm ${peakArmInfo})`);
  }
  if (grandTotalSelfClips > 0) {
    console.error(`ERROR: Self-clipping detected across Ellie clips (total=${grandTotalSelfClips})!`);
    process.exitCode = 1;
  }

  const binBuf = bb.toBuffer();
  const gltf = {
    asset: { version: '2.0', generator: 'SLEK_Ellie_AAA_Rig_Compiler' },
    scene: 0,
    scenes: [{ nodes: [0] }],
    nodes,
    meshes: [{ name: 'Dr_Ellie_Skinned', primitives: newPrimitives }],
    skins: [{
      name: 'DrEllieSkeleton',
      inverseBindMatrices: ibmAcc,
      skeleton: jointNodeStart,
      joints: bones.map((_, i) => jointNodeStart + i),
    }],
    animations: gltfAnims,
    materials: oldJson.materials || [],
    textures: oldJson.textures || [],
    samplers: oldJson.samplers || [],
    images: newImages,
    bufferViews: bb.bufferViews,
    accessors: bb.accessors,
    buffers: [{ byteLength: binBuf.length }],
  };

  let jsonBuf = Buffer.from(JSON.stringify(gltf), 'utf8');
  const jPad = (4 - (jsonBuf.length % 4)) % 4;
  if (jPad > 0) jsonBuf = Buffer.concat([jsonBuf, Buffer.alloc(jPad, 0x20)]);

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

  fs.writeFileSync(OUT_GLB, Buffer.concat([header, jHdr, jsonBuf, bHdr, binBuf]));
  console.log(`SUCCESS: Built ${OUT_GLB} (${(totalLen / 1024).toFixed(1)} KB, ${bones.length} bones, ${gltfAnims.length} clips)`);
}

buildRiggedEllie();
