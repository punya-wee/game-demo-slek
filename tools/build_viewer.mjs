// ============================================================================
// Pack ACTUAL final PS2 .glb models into a standalone 360° WebGL2 HTML Viewer
// Reads the real .glb files from assets/models/ so the viewer displays 100%
// authentic final geometry + artist-painted diffuse & emissive textures!
// ============================================================================

import fs from 'fs';
import zlib from 'zlib';
import { encodePNG, clamp, lerp } from './ps2_engine.mjs';

const MODEL_DIR = 'd:/slek/game-demo-slek/assets/models/';
const OUT_DOCS = 'd:/slek/game-demo-slek/docs/slek_3d_model_viewer.html';
const OUT_ART  = 'C:/Users/ch02e/.gemini/antigravity/brain/30edc53f-3562-493b-b180-2334d02507cf/slek_3d_model_viewer.html';

// Minimal PNG decoder (supports our own 8-bit RGBA PNGs written by encodePNG)
function decodePNG(buf) {
  const w = buf.readUInt32BE(16), h = buf.readUInt32BE(20);
  const idats = [];
  let off = 8;
  while (off < buf.length) {
    const len = buf.readUInt32BE(off);
    const type = buf.subarray(off + 4, off + 8).toString('ascii');
    if (type === 'IDAT') idats.push(buf.subarray(off + 8, off + 8 + len));
    off += 12 + len;
  }
  const raw = zlib.inflateSync(Buffer.concat(idats));
  const rgba = new Uint8Array(w * h * 4);
  for (let y = 0; y < h; y++) {
    rgba.set(raw.subarray(y * (1 + w * 4) + 1, (y + 1) * (1 + w * 4)), y * w * 4);
  }
  return { w, h, data: rgba };
}

function resizePNGToBase64(pngBuf, targetSize) {
  const src = decodePNG(pngBuf);
  if (src.w <= targetSize && src.h <= targetSize) {
    return 'data:image/png;base64,' + pngBuf.toString('base64');
  }
  const dw = targetSize, dh = targetSize;
  const out = new Uint8Array(dw * dh * 4);
  const sx = src.w / dw, sy = src.h / dh;
  for (let y = 0; y < dh; y++) {
    const y0 = Math.min(Math.floor(y * sy), src.h - 1);
    const y1 = Math.min(Math.floor((y + 1) * sy), src.h);
    for (let x = 0; x < dw; x++) {
      const x0 = Math.min(Math.floor(x * sx), src.w - 1);
      const x1 = Math.min(Math.floor((x + 1) * sx), src.w);
      let r = 0, g = 0, b = 0, cnt = 0;
      for (let py = y0; py < Math.max(y0 + 1, y1); py++) {
        for (let px = x0; px < Math.max(x0 + 1, x1); px++) {
          const i = (py * src.w + px) * 4;
          r += src.data[i]; g += src.data[i + 1]; b += src.data[i + 2]; cnt++;
        }
      }
      const o = (y * dw + x) * 4;
      out[o] = Math.round(r / cnt); out[o + 1] = Math.round(g / cnt); out[o + 2] = Math.round(b / cnt); out[o + 3] = 255;
    }
  }
  return 'data:image/png;base64,' + encodePNG(dw, dh, out).toString('base64');
}

function parseGLBForViewer(filename, texSize = 256) {
  const buf = fs.readFileSync(MODEL_DIR + filename);
  const jLen = buf.readUInt32LE(12);
  const gltf = JSON.parse(buf.subarray(20, 20 + jLen).toString('utf8'));
  const binStart = 20 + jLen + 8;
  const bin = buf.subarray(binStart);

  const readAcc = (accIdx) => {
    const acc = gltf.accessors[accIdx];
    const bv = gltf.bufferViews[acc.bufferView];
    const off = (bv.byteOffset || 0) + (acc.byteOffset || 0);
    const comps = acc.type === 'VEC3' ? 3 : acc.type === 'VEC2' ? 2 : 1;
    const n = acc.count * comps;
    if (acc.componentType === 5126) return new Float32Array(bin.buffer, bin.byteOffset + off, n);
    if (acc.componentType === 5123) return new Uint16Array(bin.buffer, bin.byteOffset + off, n);
    return new Uint32Array(bin.buffer, bin.byteOffset + off, n);
  };

  const readImg = (texObj, sz) => {
    if (!texObj) return null;
    const imgIdx = gltf.textures[texObj.index].source;
    const bv = gltf.bufferViews[gltf.images[imgIdx].bufferView];
    const png = bin.subarray(bv.byteOffset || 0, (bv.byteOffset || 0) + bv.byteLength);
    return resizePNGToBase64(png, sz);
  };

  let totalTris = 0;
  let minY = Infinity, maxY = -Infinity;
  const prims = [];

  for (const p of gltf.meshes[0].primitives) {
    const pos = readAcc(p.attributes.POSITION);
    const norm = readAcc(p.attributes.NORMAL);
    const uv = readAcc(p.attributes.TEXCOORD_0);
    const idx = readAcc(p.indices);
    totalTris += idx.length / 3;
    for (let i = 1; i < pos.length; i += 3) {
      if (pos[i] < minY) minY = pos[i];
      if (pos[i] > maxY) maxY = pos[i];
    }
    const mat = gltf.materials[p.material];
    // Keep face & HUD textures crisp at 320px!
    const sz = (mat.name.includes('Face') || mat.name.includes('Tech_Hair')) ? 320 : texSize;
    // Quantize floats to Int16/Uint16 compressed base64 buffers for fast compact HTML!
    const qPos = new Float32Array(pos);
    const qNorm = new Int8Array(norm.length);
    for (let i = 0; i < norm.length; i++) qNorm[i] = clamp(Math.round(norm[i] * 127), -127, 127);
    const qUV = new Uint16Array(uv.length);
    for (let i = 0; i < uv.length; i++) qUV[i] = clamp(Math.round((uv[i] - Math.floor(uv[i])) * 65535), 0, 65535);
    const qIdx = new Uint16Array(idx);

    prims.push({
      posB64: Buffer.from(qPos.buffer).toString('base64'),
      normB64: Buffer.from(qNorm.buffer).toString('base64'),
      uvB64: Buffer.from(qUV.buffer).toString('base64'),
      idxB64: Buffer.from(qIdx.buffer).toString('base64'),
      idxCount: qIdx.length,
      albedo: readImg(mat.pbrMetallicRoughness.baseColorTexture, sz),
      emissive: readImg(mat.emissiveTexture, Math.min(sz, 256)),
      emissiveFactor: mat.emissiveFactor || [1, 1, 1],
    });
  }

  return {
    file: filename,
    tris: totalTris,
    height: +(maxY - minY).toFixed(2),
    prims,
  };
}

const specs = [
  { id: 'ellie',   label: 'Dr. Ellie',       sub: 'Protagonist • 1.62m', file: 'dr_ellie.glb',            cam: { y: 0.84, d: 2.35, yaw: 0.25, pitch: 0.08 }, close: { y: 1.50, d: 0.56, yaw: -0.12, pitch: 0.04 } },
  { id: 'vrarm',   label: 'VR Wrist HUD',    sub: '1st-Person Left Arm', file: 'dr_ellie_vr_left_arm.glb', cam: { y: 0.08, d: 0.62, yaw: 0.35, pitch: 0.62 }, close: { y: 0.10, d: 0.34, yaw: 0.15, pitch: 0.92 } },
  { id: 'runner',  label: 'Runner S-01',     sub: 'Tiller • 0.95m',      file: 'runner_s01.glb',          cam: { y: 0.44, d: 1.85, yaw: 0.65, pitch: 0.16 }, close: { y: 0.64, d: 0.78, yaw: 0.48, pitch: 0.08 } },
  { id: 'spitter', label: 'Spitter S-02',    sub: 'Fermenter • 1.63m',   file: 'spitter_s02.glb',         cam: { y: 0.82, d: 2.40, yaw: 0.50, pitch: 0.12 }, close: { y: 1.04, d: 1.05, yaw: -0.20, pitch: 0.06 } },
  { id: 'brute',   label: 'Brute S-03',      sub: 'Excavator • 2.82m',   file: 'brute_s03.glb',           cam: { y: 1.38, d: 4.20, yaw: 0.45, pitch: 0.12 }, close: { y: 1.84, d: 1.52, yaw: -0.15, pitch: 0.05 } },
];

const payload = {};
for (const s of specs) {
  payload[s.id] = { ...s, ...parseGLBForViewer(s.file, 256) };
  console.log(`Packed ${s.file}: ${payload[s.id].tris} tris`);
}

const html = `<!DOCTYPE html>
<html lang="th">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1" />
<title>SLEK — Interactive 360° PS2 3D Model Viewer</title>
<style>
  :root {
    --bg: #0f1318;
    --panel: rgba(20, 25, 33, 0.88);
    --border: rgba(148, 163, 184, 0.22);
    --text: #e6edf3;
    --muted: #94a3b8;
    --accent: #38bdf8;
    --accent-soft: rgba(56, 189, 248, 0.18);
  }
  * { box-sizing: border-box; margin: 0; padding: 0; }
  html, body { width: 100%; height: 100%; overflow: hidden; background: var(--bg); color: var(--text); font-family: system-ui, -apple-system, 'Segoe UI', sans-serif; }
  #gl { width: 100%; height: 100%; display: block; cursor: grab; }
  #gl:active { cursor: grabbing; }
  .hud-top {
    position: fixed; top: 14px; left: 14px; right: 14px;
    display: flex; flex-wrap: wrap; gap: 8px; align-items: center; justify-content: space-between;
    pointer-events: none;
  }
  .tabs, .controls {
    display: flex; flex-wrap: wrap; gap: 6px; padding: 6px;
    background: var(--panel); border: 1px solid var(--border); border-radius: 12px;
    backdrop-filter: blur(10px); pointer-events: auto;
  }
  button {
    appearance: none; border: 1px solid transparent; background: transparent; color: var(--text);
    padding: 7px 12px; border-radius: 8px; font-size: 13px; font-weight: 600; cursor: pointer;
    transition: all 0.15s ease;
  }
  button:hover { background: rgba(255,255,255,0.08); }
  button.active { background: var(--accent-soft); border-color: var(--accent); color: #7dd3fc; }
  .hud-bottom {
    position: fixed; bottom: 14px; left: 14px; right: 14px;
    display: flex; flex-wrap: wrap; align-items: flex-end; justify-content: space-between; gap: 10px;
    pointer-events: none;
  }
  .info-card {
    background: var(--panel); border: 1px solid var(--border); border-radius: 12px;
    padding: 12px 16px; backdrop-filter: blur(10px); pointer-events: auto; max-width: 420px;
  }
  .info-title { font-size: 16px; font-weight: 700; display: flex; align-items: center; gap: 8px; }
  .badge { font-size: 11px; padding: 2px 8px; border-radius: 999px; background: var(--accent-soft); color: #7dd3fc; border: 1px solid rgba(56,189,248,0.4); }
  .info-meta { font-size: 12px; color: var(--muted); margin-top: 4px; }
  .hint { font-size: 12px; color: var(--muted); background: var(--panel); border: 1px solid var(--border); padding: 8px 12px; border-radius: 10px; backdrop-filter: blur(10px); }
</style>
</head>
<body>
<canvas id="gl"></canvas>

<div class="hud-top">
  <div class="tabs" id="modelTabs"></div>
  <div class="controls">
    <button id="btnFull" class="active">Full Body</button>
    <button id="btnClose">Close-Up</button>
    <button id="btnSpin" class="active">Auto-Spin</button>
    <button id="btnWire">Wireframe</button>
    <button id="btnEnv">Env: Studio</button>
  </div>
</div>

<div class="hud-bottom">
  <div class="info-card">
    <div class="info-title"><span id="mTitle">Dr. Ellie</span><span class="badge" id="mTris">0 tris</span></div>
    <div class="info-meta" id="mMeta">PS2 Low-Poly Quad Topology • Artist-Painted PBR + Emissive • Godot 4 / Meta Quest 3</div>
  </div>
  <div class="hint">ลากเมาส์เพื่อหมุน 360° • Scroll ซูมเข้า/ออก • คลิกขวาเลื่อนกล้อง</div>
</div>

<script>
const MODELS = ${JSON.stringify(payload)};
const canvas = document.getElementById('gl');
const gl = canvas.getContext('webgl2', { antialias: true, alpha: false });

const vsSrc = \`#version 300 es
precision highp float;
in vec3 aPos;
in vec3 aNorm;
in vec2 aUV;
uniform mat4 uMVP;
uniform mat4 uModel;
out vec3 vNorm;
out vec3 vWorld;
out vec2 vUV;
void main() {
  vec4 wp = uModel * vec4(aPos, 1.0);
  vWorld = wp.xyz;
  vNorm = normalize(mat3(uModel) * aNorm);
  vUV = aUV;
  gl_Position = uMVP * vec4(aPos, 1.0);
}\`;

const fsSrc = \`#version 300 es
precision highp float;
in vec3 vNorm;
in vec3 vWorld;
in vec2 vUV;
uniform sampler2D uAlbedo;
uniform sampler2D uEmissive;
uniform int uHasEmissive;
uniform vec3 uEmisFactor;
uniform vec3 uCamPos;
uniform vec3 uKeyDir;
uniform vec3 uKeyCol;
uniform vec3 uFillCol;
uniform vec3 uAmbCol;
uniform int uWire;
out vec4 fragColor;
void main() {
  if (uWire == 1) {
    fragColor = vec4(0.25, 0.82, 1.0, 1.0);
    return;
  }
  vec3 N = normalize(vNorm);
  if (!gl_FrontFacing) N = -N;
  vec3 V = normalize(uCamPos - vWorld);
  vec3 alb = pow(texture(uAlbedo, vUV).rgb, vec3(2.2));
  float ndl1 = max(dot(N, normalize(uKeyDir)), 0.0);
  float ndl2 = max(dot(N, normalize(vec3(-0.7, 0.25, 0.45))), 0.0);
  float ndlRim = max(dot(N, normalize(vec3(0.1, 0.45, -0.9))), 0.0);
  float fres = pow(1.0 - max(dot(N, V), 0.05), 3.0);
  vec3 H = normalize(normalize(uKeyDir) + V);
  float spec = pow(max(dot(N, H), 0.0), 22.0) * 0.16;
  vec3 col = alb * (uAmbCol + uKeyCol * ndl1 + uFillCol * ndl2) + vec3(spec) + vec3(fres * (0.06 + 0.20 * ndlRim));
  if (uHasEmissive == 1) {
    vec3 em = pow(texture(uEmissive, vUV).rgb, vec3(1.8)) * uEmisFactor * 1.45;
    col += em;
  }
  // Gentle ACES filmic tone map
  col = (col * (2.51 * col + 0.03)) / (col * (2.43 * col + 0.59) + 0.14);
  fragColor = vec4(pow(clamp(col, 0.0, 1.0), vec3(1.0 / 2.2)), 1.0);
}\`;

function compile(type, src) {
  const s = gl.createShader(type);
  gl.shaderSource(s, src); gl.compileShader(s);
  if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
  return s;
}
const prog = gl.createProgram();
gl.attachShader(prog, compile(gl.VERTEX_SHADER, vsSrc));
gl.attachShader(prog, compile(gl.FRAGMENT_SHADER, fsSrc));
gl.linkProgram(prog);
gl.useProgram(prog);

const loc = {
  pos: gl.getAttribLocation(prog, 'aPos'),
  norm: gl.getAttribLocation(prog, 'aNorm'),
  uv: gl.getAttribLocation(prog, 'aUV'),
  uMVP: gl.getUniformLocation(prog, 'uMVP'),
  uModel: gl.getUniformLocation(prog, 'uModel'),
  uAlbedo: gl.getUniformLocation(prog, 'uAlbedo'),
  uEmissive: gl.getUniformLocation(prog, 'uEmissive'),
  uHasEmissive: gl.getUniformLocation(prog, 'uHasEmissive'),
  uEmisFactor: gl.getUniformLocation(prog, 'uEmisFactor'),
  uCamPos: gl.getUniformLocation(prog, 'uCamPos'),
  uKeyDir: gl.getUniformLocation(prog, 'uKeyDir'),
  uKeyCol: gl.getUniformLocation(prog, 'uKeyCol'),
  uFillCol: gl.getUniformLocation(prog, 'uFillCol'),
  uAmbCol: gl.getUniformLocation(prog, 'uAmbCol'),
  uWire: gl.getUniformLocation(prog, 'uWire'),
};

function b64ToBytes(b64) {
  const bin = atob(b64);
  const arr = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) arr[i] = bin.charCodeAt(i);
  return arr;
}

function makeTex(dataUrl) {
  const tex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, tex);
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array([80, 80, 90, 255]));
  if (dataUrl) {
    const img = new Image();
    img.onload = () => {
      gl.bindTexture(gl.TEXTURE_2D, tex);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, img);
      gl.generateMipmap(gl.TEXTURE_2D);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.REPEAT);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.REPEAT);
    };
    img.src = dataUrl;
  }
  return tex;
}

const gpuCache = {};
function loadModelGPU(id) {
  if (gpuCache[id]) return gpuCache[id];
  const m = MODELS[id];
  const prims = m.prims.map(p => {
    const pos = new Float32Array(b64ToBytes(p.posB64).buffer);
    const n8 = new Int8Array(b64ToBytes(p.normB64).buffer);
    const norm = new Float32Array(n8.length);
    for (let i = 0; i < n8.length; i++) norm[i] = n8[i] / 127;
    const u16 = new Uint16Array(b64ToBytes(p.uvB64).buffer);
    const uv = new Float32Array(u16.length);
    for (let i = 0; i < u16.length; i++) uv[i] = u16[i] / 65535;
    const idx = new Uint16Array(b64ToBytes(p.idxB64).buffer);

    // Wireframe line index buffer
    const wIdx = new Uint16Array(idx.length * 2);
    for (let i = 0, j = 0; i < idx.length; i += 3) {
      wIdx[j++] = idx[i]; wIdx[j++] = idx[i+1];
      wIdx[j++] = idx[i+1]; wIdx[j++] = idx[i+2];
      wIdx[j++] = idx[i+2]; wIdx[j++] = idx[i];
    }

    const vao = gl.createVertexArray();
    gl.bindVertexArray(vao);
    const mkBuf = (data, attr, size) => {
      const b = gl.createBuffer();
      gl.bindBuffer(gl.ARRAY_BUFFER, b);
      gl.bufferData(gl.ARRAY_BUFFER, data, gl.STATIC_DRAW);
      gl.enableVertexAttribArray(attr);
      gl.vertexAttribPointer(attr, size, gl.FLOAT, false, 0, 0);
    };
    mkBuf(pos, loc.pos, 3);
    mkBuf(norm, loc.norm, 3);
    mkBuf(uv, loc.uv, 2);

    const ib = gl.createBuffer();
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, ib);
    gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, idx, gl.STATIC_DRAW);

    const wib = gl.createBuffer();
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, wib);
    gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, wIdx, gl.STATIC_DRAW);
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, ib);

    gl.bindVertexArray(null);
    return {
      vao, ib, wib, idxCount: idx.length, wCount: wIdx.length,
      albedoTex: makeTex(p.albedo),
      emisTex: p.emissive ? makeTex(p.emissive) : null,
      emisFactor: p.emissiveFactor,
    };
  });
  gpuCache[id] = prims;
  return prims;
}

// Matrix math
function persp(fovy, asp, near, far) {
  const f = 1 / Math.tan(fovy / 2), nf = 1 / (near - far);
  return new Float32Array([f/asp,0,0,0, 0,f,0,0, 0,0,(far+near)*nf,-1, 0,0,2*far*near*nf,0]);
}
function lookAt(eye, tgt, up) {
  let zx = eye[0]-tgt[0], zy = eye[1]-tgt[1], zz = eye[2]-tgt[2];
  let l = Math.hypot(zx,zy,zz)||1; zx/=l; zy/=l; zz/=l;
  let xx = up[1]*zz - up[2]*zy, xy = up[2]*zx - up[0]*zz, xz = up[0]*zy - up[1]*zx;
  l = Math.hypot(xx,xy,xz)||1; xx/=l; xy/=l; xz/=l;
  let yx = zy*xz - zz*xy, yy = zz*xx - zx*xz, yz = zx*xy - zy*xx;
  return new Float32Array([
    xx,yx,zx,0, xy,yy,zy,0, xz,yz,zz,0,
    -(xx*eye[0]+xy*eye[1]+xz*eye[2]), -(yx*eye[0]+yy*eye[1]+yz*eye[2]), -(zx*eye[0]+zy*eye[1]+zz*eye[2]), 1
  ]);
}
function mul(a, b) {
  const o = new Float32Array(16);
  for (let c=0;c<4;c++) for (let r=0;r<4;r++) {
    o[c*4+r] = a[r]*b[c*4] + a[4+r]*b[c*4+1] + a[8+r]*b[c*4+2] + a[12+r]*b[c*4+3];
  }
  return o;
}

const ENVS = [
  { name: 'Studio',      bg: [0.09, 0.11, 0.14], key: [0.85, 0.83, 0.80], fill: [0.24, 0.28, 0.34], amb: [0.34, 0.36, 0.40] },
  { name: 'Ares Lab B3', bg: [0.84, 0.86, 0.88], key: [0.95, 0.96, 1.00], fill: [0.36, 0.40, 0.44], amb: [0.44, 0.46, 0.49] },
  { name: 'Mars Surface',bg: [0.68, 0.34, 0.18], key: [1.10, 0.72, 0.46], fill: [0.32, 0.20, 0.16], amb: [0.36, 0.24, 0.18] },
];

let curId = 'ellie', autoSpin = true, wireframe = false, envIdx = 0;
let yaw = 0.25, pitch = 0.08, dist = 2.35, targetY = 0.84, targetX = 0;

function selectModel(id, close = false) {
  curId = id;
  const m = MODELS[id];
  const c = close ? m.close : m.cam;
  yaw = c.yaw; pitch = c.pitch; dist = c.d; targetY = c.y; targetX = 0;
  document.getElementById('mTitle').textContent = m.label + ' — ' + m.sub;
  document.getElementById('mTris').textContent = m.tris.toLocaleString() + ' tris';
  document.getElementById('mMeta').textContent = m.file + ' • Real-world scale ' + m.height + 'm • Artist-Painted PBR + Emissive';
  document.querySelectorAll('#modelTabs button').forEach(b => b.classList.toggle('active', b.dataset.id === id));
  document.getElementById('btnFull').classList.toggle('active', !close);
  document.getElementById('btnClose').classList.toggle('active', close);
  loadModelGPU(id);
}

const tabWrap = document.getElementById('modelTabs');
for (const id of Object.keys(MODELS)) {
  const b = document.createElement('button');
  b.textContent = MODELS[id].label;
  b.dataset.id = id;
  b.onclick = () => selectModel(id, false);
  tabWrap.appendChild(b);
}
document.getElementById('btnFull').onclick = () => selectModel(curId, false);
document.getElementById('btnClose').onclick = () => selectModel(curId, true);
document.getElementById('btnSpin').onclick = (e) => { autoSpin = !autoSpin; e.target.classList.toggle('active', autoSpin); };
document.getElementById('btnWire').onclick = (e) => { wireframe = !wireframe; e.target.classList.toggle('active', wireframe); };
document.getElementById('btnEnv').onclick = (e) => { envIdx = (envIdx + 1) % ENVS.length; e.target.textContent = 'Env: ' + ENVS[envIdx].name; };

// Orbit & Pan controls
let drag = 0, lx = 0, ly = 0;
canvas.oncontextmenu = e => e.preventDefault();
canvas.onpointerdown = e => { drag = e.button === 2 ? 2 : 1; lx = e.clientX; ly = e.clientY; canvas.setPointerCapture(e.pointerId); };
canvas.onpointerup = () => drag = 0;
canvas.onpointermove = e => {
  if (!drag) return;
  const dx = e.clientX - lx, dy = e.clientY - ly; lx = e.clientX; ly = e.clientY;
  if (drag === 1) { yaw -= dx * 0.008; pitch = Math.max(-1.3, Math.min(1.3, pitch + dy * 0.008)); }
  else { targetY += dy * dist * 0.0014; targetX -= dx * dist * 0.0014; }
};
canvas.onwheel = e => { e.preventDefault(); dist = Math.max(0.24, Math.min(8.0, dist * (1 + e.deltaY * 0.001))); };

function resize() {
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  canvas.width = Math.floor(window.innerWidth * dpr);
  canvas.height = Math.floor(window.innerHeight * dpr);
  gl.viewport(0, 0, canvas.width, canvas.height);
}
window.onresize = resize;
resize();
selectModel('ellie', false);

const ident = new Float32Array([1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1]);
let lastT = performance.now();
function frame(t) {
  const dt = Math.min(0.05, (t - lastT) / 1000); lastT = t;
  if (autoSpin && !drag) yaw += dt * 0.45;

  const env = ENVS[envIdx];
  gl.clearColor(env.bg[0], env.bg[1], env.bg[2], 1.0);
  gl.enable(gl.DEPTH_TEST);
  gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);

  const eye = [
    targetX + dist * Math.cos(pitch) * Math.sin(yaw),
    targetY + dist * Math.sin(pitch),
    dist * Math.cos(pitch) * Math.cos(yaw),
  ];
  const proj = persp(36 * Math.PI / 180, canvas.width / canvas.height, 0.05, 50);
  const view = lookAt(eye, [targetX, targetY, 0], [0, 1, 0]);
  const mvp = mul(proj, view);

  gl.useProgram(prog);
  gl.uniformMatrix4fv(loc.uMVP, false, mvp);
  gl.uniformMatrix4fv(loc.uModel, false, ident);
  gl.uniform3fv(loc.uCamPos, eye);
  gl.uniform3f(loc.uKeyDir, 0.55, 0.72, 0.85);
  gl.uniform3fv(loc.uKeyCol, env.key);
  gl.uniform3fv(loc.uFillCol, env.fill);
  gl.uniform3fv(loc.uAmbCol, env.amb);

  const prims = loadModelGPU(curId);
  for (const p of prims) {
    gl.bindVertexArray(p.vao);
    gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, p.albedoTex); gl.uniform1i(loc.uAlbedo, 0);
    if (p.emisTex) {
      gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, p.emisTex); gl.uniform1i(loc.uEmissive, 1);
      gl.uniform1i(loc.uHasEmissive, 1); gl.uniform3fv(loc.uEmisFactor, p.emisFactor);
    } else {
      gl.uniform1i(loc.uHasEmissive, 0);
    }
    gl.uniform1i(loc.uWire, 0);
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, p.ib);
    gl.drawElements(gl.TRIANGLES, p.idxCount, gl.UNSIGNED_SHORT, 0);
    if (wireframe) {
      gl.uniform1i(loc.uWire, 1);
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, p.wib);
      gl.drawElements(gl.LINES, p.wCount, gl.UNSIGNED_SHORT, 0);
    }
  }
  requestAnimationFrame(frame);
}
requestAnimationFrame(frame);
</script>
</body>
</html>`;

fs.writeFileSync(OUT_DOCS, html, 'utf8');
fs.writeFileSync(OUT_ART, html, 'utf8');
console.log(`Wrote 360° WebGL2 GLB Viewer (${(html.length / 1024 / 1024).toFixed(2)} MB) to docs & artifacts!`);
