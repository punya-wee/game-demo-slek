// ============================================================================
// SLEK PS2 Low-Poly Quad Topology + Artist-Painted Texture Engine (ps2_engine.mjs)
// Generates crisp ~2k-4.5k tri Meta Quest 3 / Godot 4 .glb assets with real
// artist-painted diffuse textures, Sobel normal maps, ORM, and HDR emissives,
// plus a perspective-correct textured software PBR turnaround renderer.
// ============================================================================

import fs from 'fs';
import zlib from 'zlib';

export const CONCEPT_DIR = 'C:/Users/ch02e/.gemini/antigravity/brain/30edc53f-3562-493b-b180-2334d02507cf/scratch/concept_rgba/';

// ---- Math helpers ----
export const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
export const lerp = (a, b, t) => a + (b - a) * t;
export const smoothstep = (e0, e1, x) => {
  const t = clamp((x - e0) / (e1 - e0 || 1e-6), 0, 1);
  return t * t * (3 - 2 * t);
};
export function vAdd(a, b) { return [a[0] + b[0], a[1] + b[1], a[2] + b[2]]; }
export function vSub(a, b) { return [a[0] - b[0], a[1] - b[1], a[2] - b[2]]; }
export function vScale(a, s) { return [a[0] * s, a[1] * s, a[2] * s]; }
export function vDot(a, b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; }
export function vCross(a, b) {
  return [
    a[1] * b[2] - a[2] * b[1],
    a[2] * b[0] - a[0] * b[2],
    a[0] * b[1] - a[1] * b[0],
  ];
}
export function vLen(a) { return Math.hypot(a[0], a[1], a[2]); }
export function vNorm(a) {
  const l = Math.hypot(a[0], a[1], a[2]) || 1e-8;
  return [a[0] / l, a[1] / l, a[2] / l];
}
export function vLerp(a, b, t) {
  return [lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t)];
}
export function rotVec(v, rx, ry, rz) {
  let [x, y, z] = v;
  if (rx) { const c = Math.cos(rx), s = Math.sin(rx); const ny = y * c - z * s, nz = y * s + z * c; y = ny; z = nz; }
  if (ry) { const c = Math.cos(ry), s = Math.sin(ry); const nx = x * c + z * s, nz = -x * s + z * c; x = nx; z = nz; }
  if (rz) { const c = Math.cos(rz), s = Math.sin(rz); const nx = x * c - y * s, ny = x * s + y * c; x = nx; y = ny; }
  return [x, y, z];
}

// ---- Deterministic 2D Value Noise ----
function hash2(ix, iy) {
  let n = Math.imul(ix, 374761393) + Math.imul(iy, 668265263);
  n = (n ^ (n >>> 13)) * 1274126177;
  return ((n ^ (n >>> 16)) >>> 0) / 4294967296;
}
export function noise2(x, y) {
  const ix = Math.floor(x), iy = Math.floor(y);
  const fx = x - ix, fy = y - iy;
  const u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy);
  const a = hash2(ix, iy), b = hash2(ix + 1, iy);
  const c = hash2(ix, iy + 1), d = hash2(ix + 1, iy + 1);
  return lerp(lerp(a, b, u), lerp(c, d, u), v);
}
export function fbm2(x, y, oct = 4) {
  let val = 0, amp = 0.5, freq = 1;
  for (let i = 0; i < oct; i++) {
    val += amp * noise2(x * freq, y * freq);
    freq *= 2.02;
    amp *= 0.5;
  }
  return val;
}

// ---- Load decoded BGRA artist images ----
const _imgCache = new Map();
export function loadBGRA(filename) {
  if (_imgCache.has(filename)) return _imgCache.get(filename);
  const buf = fs.readFileSync(CONCEPT_DIR + filename);
  const w = buf.readInt32LE(0);
  const h = buf.readInt32LE(4);
  const bgra = buf.subarray(8);
  const rgba = new Uint8Array(w * h * 4);
  for (let i = 0; i < w * h; i++) {
    const o = i * 4;
    rgba[o]     = bgra[o + 2]; // R
    rgba[o + 1] = bgra[o + 1]; // G
    rgba[o + 2] = bgra[o];     // B
    rgba[o + 3] = bgra[o + 3]; // A
  }
  const img = { w, h, data: rgba };
  _imgCache.set(filename, img);
  return img;
}

export function sampleBilinear(img, x, y) {
  const cx = clamp(x, 0, img.w - 1.0001);
  const cy = clamp(y, 0, img.h - 1.0001);
  const x0 = Math.floor(cx), y0 = Math.floor(cy);
  const x1 = Math.min(x0 + 1, img.w - 1), y1 = Math.min(y0 + 1, img.h - 1);
  const fx = cx - x0, fy = cy - y0;
  const i00 = (y0 * img.w + x0) * 4, i10 = (y0 * img.w + x1) * 4;
  const i01 = (y1 * img.w + x0) * 4, i11 = (y1 * img.w + x1) * 4;
  const d = img.data;
  const out = [0, 0, 0, 0];
  for (let c = 0; c < 4; c++) {
    const top = d[i00 + c] * (1 - fx) + d[i10 + c] * fx;
    const bot = d[i01 + c] * (1 - fx) + d[i11 + c] * fx;
    out[c] = top * (1 - fy) + bot * fy;
  }
  return out;
}

// ---- PNG Encoder ----
const crcTable = new Uint32Array(256);
for (let n = 0; n < 256; n++) {
  let c = n;
  for (let k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
  crcTable[n] = c >>> 0;
}
function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) c = crcTable[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}
function pngChunk(type, data) {
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length, 0);
  const t = Buffer.from(type, 'ascii');
  const body = Buffer.concat([t, data]);
  const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(body), 0);
  return Buffer.concat([len, body, crc]);
}
export function encodePNG(w, h, rgba) {
  const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8; ihdr[9] = 6; // 8-bit RGBA
  const raw = Buffer.alloc(h * (1 + w * 4));
  for (let y = 0; y < h; y++) {
    const ro = y * (1 + w * 4);
    raw[ro] = 0;
    raw.set(rgba.subarray(y * w * 4, (y + 1) * w * 4), ro + 1);
  }
  const idat = zlib.deflateSync(raw, { level: 6 });
  return Buffer.concat([sig, pngChunk('IHDR', ihdr), pngChunk('IDAT', idat), pngChunk('IEND', Buffer.alloc(0))]);
}

// ---- TexCanvas: Artist Texture Compositor ----
export class TexCanvas {
  constructor(w, h, fillRGB = [128, 128, 128]) {
    this.w = w;
    this.h = h;
    this.data = new Uint8Array(w * h * 4);
    this.fillRect(0, 0, w, h, fillRGB[0], fillRGB[1], fillRGB[2], 255);
  }

  fillRect(x0, y0, w, h, r, g, b, a = 255) {
    const xa = clamp(Math.floor(x0), 0, this.w), xb = clamp(Math.ceil(x0 + w), 0, this.w);
    const ya = clamp(Math.floor(y0), 0, this.h), yb = clamp(Math.ceil(y0 + h), 0, this.h);
    const alpha = a / 255;
    for (let y = ya; y < yb; y++) {
      for (let x = xa; x < xb; x++) {
        const i = (y * this.w + x) * 4;
        if (alpha >= 0.999) {
          this.data[i] = clamp(Math.round(r), 0, 255);
          this.data[i + 1] = clamp(Math.round(g), 0, 255);
          this.data[i + 2] = clamp(Math.round(b), 0, 255);
          this.data[i + 3] = 255;
        } else {
          this.data[i] = Math.round(lerp(this.data[i], r, alpha));
          this.data[i + 1] = Math.round(lerp(this.data[i + 1], g, alpha));
          this.data[i + 2] = Math.round(lerp(this.data[i + 2], b, alpha));
        }
      }
    }
  }

  blendPixel(x, y, r, g, b, a) {
    if (x < 0 || x >= this.w || y < 0 || y >= this.h || a <= 0) return;
    const i = (y * this.w + x) * 4;
    const t = clamp(a, 0, 1);
    this.data[i]     = clamp(Math.round(lerp(this.data[i], r, t)), 0, 255);
    this.data[i + 1] = clamp(Math.round(lerp(this.data[i + 1], g, t)), 0, 255);
    this.data[i + 2] = clamp(Math.round(lerp(this.data[i + 2], b, t)), 0, 255);
    this.data[i + 3] = 255;
  }

  // Blit resized crop from a loaded artist BGRA image
  blitResized(srcImg, sx, sy, sw, sh, dx, dy, dw, dh, opts = {}) {
    const { flipX = false, flipY = false, gain = 1.0, sat = 1.0, tint = null, gamma = 1.0, mirrorTile = false } = opts;
    for (let y = 0; y < dh; y++) {
      const py = dy + y;
      if (py < 0 || py >= this.h) continue;
      let ty = (y + 0.5) / dh;
      if (flipY) ty = 1 - ty;
      if (mirrorTile) {
        const cyc = (ty * 2) % 2;
        ty = cyc <= 1 ? cyc : 2 - cyc;
      }
      const srcY = sy + ty * (sh - 1);
      for (let x = 0; x < dw; x++) {
        const px = dx + x;
        if (px < 0 || px >= this.w) continue;
        let tx = (x + 0.5) / dw;
        if (flipX) tx = 1 - tx;
        if (mirrorTile) {
          const cyc = (tx * 2) % 2;
          tx = cyc <= 1 ? cyc : 2 - cyc;
        }
        const srcX = sx + tx * (sw - 1);
        let [r, g, b] = sampleBilinear(srcImg, srcX, srcY);
        if (gamma !== 1.0) {
          r = 255 * Math.pow(clamp(r / 255, 0, 1), gamma);
          g = 255 * Math.pow(clamp(g / 255, 0, 1), gamma);
          b = 255 * Math.pow(clamp(b / 255, 0, 1), gamma);
        }
        if (sat !== 1.0) {
          const lum = 0.299 * r + 0.587 * g + 0.114 * b;
          r = lerp(lum, r, sat); g = lerp(lum, g, sat); b = lerp(lum, b, sat);
        }
        r *= gain; g *= gain; b *= gain;
        if (tint) {
          r = lerp(r, tint[0], tint[3]);
          g = lerp(g, tint[1], tint[3]);
          b = lerp(b, tint[2], tint[3]);
        }
        const o = (py * this.w + px) * 4;
        this.data[o]     = clamp(Math.round(r), 0, 255);
        this.data[o + 1] = clamp(Math.round(g), 0, 255);
        this.data[o + 2] = clamp(Math.round(b), 0, 255);
        this.data[o + 3] = 255;
      }
    }
  }

  // Blit a cropped foreground hero region, masking out dark studio background & dilating edges!
  blitForegroundClean(srcImg, sx, sy, sw, sh, dx, dy, dw, dh, bgRGB, bgDist = 24, opts = {}) {
    const { gain = 1.0, sat = 1.0, gamma = 1.0, flipX = false } = opts;
    const buf = new Float32Array(dw * dh * 3);
    const valid = new Uint8Array(dw * dh);
    for (let y = 0; y < dh; y++) {
      const ty = (y + 0.5) / dh;
      const srcY = sy + ty * (sh - 1);
      for (let x = 0; x < dw; x++) {
        let tx = (x + 0.5) / dw;
        if (flipX) tx = 1 - tx;
        const srcX = sx + tx * (sw - 1);
        const [r, g, b] = sampleBilinear(srcImg, srcX, srcY);
        const d = Math.hypot(r - bgRGB[0], g - bgRGB[1], b - bgRGB[2]);
        const idx = y * dw + x;
        if (d > bgDist) {
          valid[idx] = 1;
          buf[idx * 3] = r; buf[idx * 3 + 1] = g; buf[idx * 3 + 2] = b;
        }
      }
    }
    // Iterative pull/dilation to fill any masked background pixels cleanly with nearest artist pixels
    for (let pass = 0; pass < 36; pass++) {
      let changed = 0;
      const nextValid = new Uint8Array(valid);
      const nextBuf = new Float32Array(buf);
      for (let y = 0; y < dh; y++) {
        for (let x = 0; x < dw; x++) {
          const idx = y * dw + x;
          if (valid[idx]) continue;
          let sr = 0, sg = 0, sb = 0, cnt = 0;
          for (let oy = -1; oy <= 1; oy++) {
            const ny = y + oy; if (ny < 0 || ny >= dh) continue;
            for (let ox = -1; ox <= 1; ox++) {
              const nx = x + ox; if (nx < 0 || nx >= dw) continue;
              const ni = ny * dw + nx;
              if (valid[ni]) {
                sr += buf[ni * 3]; sg += buf[ni * 3 + 1]; sb += buf[ni * 3 + 2]; cnt++;
              }
            }
          }
          if (cnt > 0) {
            nextValid[idx] = 1;
            nextBuf[idx * 3] = sr / cnt;
            nextBuf[idx * 3 + 1] = sg / cnt;
            nextBuf[idx * 3 + 2] = sb / cnt;
            changed++;
          }
        }
      }
      valid.set(nextValid);
      buf.set(nextBuf);
      if (changed === 0) break;
    }
    for (let y = 0; y < dh; y++) {
      const py = dy + y; if (py < 0 || py >= this.h) continue;
      for (let x = 0; x < dw; x++) {
        const px = dx + x; if (px < 0 || px >= this.w) continue;
        const idx = y * dw + x;
        let r = buf[idx * 3], g = buf[idx * 3 + 1], b = buf[idx * 3 + 2];
        if (gamma !== 1.0) {
          r = 255 * Math.pow(clamp(r / 255, 0, 1), gamma);
          g = 255 * Math.pow(clamp(g / 255, 0, 1), gamma);
          b = 255 * Math.pow(clamp(b / 255, 0, 1), gamma);
        }
        if (sat !== 1.0) {
          const lum = 0.299 * r + 0.587 * g + 0.114 * b;
          r = lerp(lum, r, sat); g = lerp(lum, g, sat); b = lerp(lum, b, sat);
        }
        const o = (py * this.w + px) * 4;
        this.data[o]     = clamp(Math.round(r * gain), 0, 255);
        this.data[o + 1] = clamp(Math.round(g * gain), 0, 255);
        this.data[o + 2] = clamp(Math.round(b * gain), 0, 255);
        this.data[o + 3] = 255;
      }
    }
  }

  // Paint soft radial gradient / stain / glow
  paintRadial(cx, cy, rx, ry, rgb, alpha = 1.0, power = 1.8) {
    const xa = clamp(Math.floor(cx - rx), 0, this.w), xb = clamp(Math.ceil(cx + rx), 0, this.w);
    const ya = clamp(Math.floor(cy - ry), 0, this.h), yb = clamp(Math.ceil(cy + ry), 0, this.h);
    for (let y = ya; y < yb; y++) {
      for (let x = xa; x < xb; x++) {
        const d = Math.hypot((x - cx) / rx, (y - cy) / ry);
        if (d >= 1) continue;
        const a = Math.pow(1 - d, power) * alpha;
        this.blendPixel(x, y, rgb[0], rgb[1], rgb[2], a);
      }
    }
  }

  // Paint crisp stencil line / fold crease / stripe
  paintLine(x0, y0, x1, y1, width, rgb, alpha = 1.0) {
    const dx = x1 - x0, dy = y1 - y0;
    const len = Math.hypot(dx, dy) || 1;
    const steps = Math.ceil(len * 1.5);
    const rad = width * 0.5;
    for (let s = 0; s <= steps; s++) {
      const t = s / steps;
      this.paintRadial(lerp(x0, x1, t), lerp(y0, y1, t), rad + 0.6, rad + 0.6, rgb, alpha, 1.0);
    }
  }

  // Paint crisp 5x7 pixel-font stencil text (e.g., "S-01", "S-02", "S-03")
  paintStencilText(text, x0, y0, scale, rgb, alpha = 0.88) {
    const glyphs = {
      'S': ['01110','10001','10000','01110','00001','10001','01110'],
      '-': ['00000','00000','00000','11111','00000','00000','00000'],
      '0': ['01110','10011','10101','10101','11001','10001','01110'],
      '1': ['00100','01100','00100','00100','00100','00100','01110'],
      '2': ['01110','10001','00001','00110','01000','10000','11111'],
      '3': ['01110','10001','00001','00110','00001','10001','01110'],
    };
    let cx = x0;
    for (const ch of text) {
      const g = glyphs[ch];
      if (!g) { cx += scale * 4; continue; }
      for (let r = 0; r < 7; r++) {
        for (let c = 0; c < 5; c++) {
          if (g[r][c] === '1') {
            for (let py = 0; py < scale; py++) {
              for (let px = 0; px < scale; px++) {
                // Distressed stencil grunge
                const grunge = fbm2((cx + c * scale + px) * 0.14, (y0 + r * scale + py) * 0.14, 3);
                if (grunge > 0.28) {
                  this.blendPixel(Math.round(cx + c * scale + px), Math.round(y0 + r * scale + py), rgb[0], rgb[1], rgb[2], alpha * clamp(grunge * 1.4, 0.4, 1));
                }
              }
            }
          }
        }
      }
      cx += scale * 6.2;
    }
  }

  // Overlay painterly cloth folds, Mars dust, dried blood, or grunge onto a region
  applyRegionFX(x0, y0, w, h, fn) {
    for (let y = 0; y < h; y++) {
      const py = y0 + y; if (py < 0 || py >= this.h) continue;
      for (let x = 0; x < w; x++) {
        const px = x0 + x; if (px < 0 || px >= this.w) continue;
        const i = (py * this.w + px) * 4;
        const u = x / (w - 1 || 1), v = y / (h - 1 || 1);
        const [r, g, b] = fn(u, v, this.data[i], this.data[i + 1], this.data[i + 2], px, py);
        this.data[i]     = clamp(Math.round(r), 0, 255);
        this.data[i + 1] = clamp(Math.round(g), 0, 255);
        this.data[i + 2] = clamp(Math.round(b), 0, 255);
      }
    }
  }

  // Derive tangent-space Sobel normal map from albedo luminance
  deriveNormalMap(strength = 1.8) {
    const out = new Uint8Array(this.w * this.h * 4);
    const lum = new Float32Array(this.w * this.h);
    for (let i = 0; i < this.w * this.h; i++) {
      const o = i * 4;
      lum[i] = (0.299 * this.data[o] + 0.587 * this.data[o + 1] + 0.114 * this.data[o + 2]) / 255;
    }
    const at = (x, y) => lum[clamp(y, 0, this.h - 1) * this.w + clamp(x, 0, this.w - 1)];
    for (let y = 0; y < this.h; y++) {
      for (let x = 0; x < this.w; x++) {
        const tl = at(x - 1, y - 1), tc = at(x, y - 1), tr = at(x + 1, y - 1);
        const ml = at(x - 1, y),                        mr = at(x + 1, y);
        const bl = at(x - 1, y + 1), bc = at(x, y + 1), br = at(x + 1, y + 1);
        const dx = (tr + 2 * mr + br) - (tl + 2 * ml + bl);
        const dy = (bl + 2 * bc + br) - (tl + 2 * tc + tr);
        let nx = -dx * strength, ny = -dy * strength, nz = 1.0;
        const l = Math.hypot(nx, ny, nz);
        nx /= l; ny /= l; nz /= l;
        const o = (y * this.w + x) * 4;
        out[o]     = clamp(Math.round((nx * 0.5 + 0.5) * 255), 0, 255);
        out[o + 1] = clamp(Math.round((ny * 0.5 + 0.5) * 255), 0, 255);
        out[o + 2] = clamp(Math.round((nz * 0.5 + 0.5) * 255), 0, 255);
        out[o + 3] = 255;
      }
    }
    return { w: this.w, h: this.h, data: out };
  }

  // Derive ORM map (R=AO, G=Roughness, B=Metallic) using a callback (u, v, r, g, b) => [ao, rough, metal]
  deriveORM(fn) {
    const out = new Uint8Array(this.w * this.h * 4);
    for (let y = 0; y < this.h; y++) {
      const v = y / (this.h - 1 || 1);
      for (let x = 0; x < this.w; x++) {
        const u = x / (this.w - 1 || 1);
        const o = (y * this.w + x) * 4;
        const [ao, rough, metal] = fn(u, v, this.data[o], this.data[o + 1], this.data[o + 2]);
        out[o]     = clamp(Math.round(ao * 255), 0, 255);
        out[o + 1] = clamp(Math.round(rough * 255), 0, 255);
        out[o + 2] = clamp(Math.round(metal * 255), 0, 255);
        out[o + 3] = 255;
      }
    }
    return { w: this.w, h: this.h, data: out };
  }

  // Derive Emissive map using callback (u, v, r, g, b) => [er, eg, eb]
  deriveEmissive(fn) {
    const out = new Uint8Array(this.w * this.h * 4);
    for (let y = 0; y < this.h; y++) {
      const v = y / (this.h - 1 || 1);
      for (let x = 0; x < this.w; x++) {
        const u = x / (this.w - 1 || 1);
        const o = (y * this.w + x) * 4;
        const [er, eg, eb] = fn(u, v, this.data[o], this.data[o + 1], this.data[o + 2]);
        out[o]     = clamp(Math.round(er), 0, 255);
        out[o + 1] = clamp(Math.round(eg), 0, 255);
        out[o + 2] = clamp(Math.round(eb), 0, 255);
        out[o + 3] = 255;
      }
    }
    return { w: this.w, h: this.h, data: out };
  }
}

// ---- Multi-Material PS2 Quad Mesh Model ----
export class PS2Model {
  constructor(name) {
    this.name = name;
    this.materials = []; // { name, albedo, normal, orm, emissive, emissiveFactor, doubleSided }
    this.prims = [];     // one per material: { pos:[], norm:[], uv:[], idx:[], parts:[] }
    this.currentPart = 'torso';
  }

  setPart(partName) {
    this.currentPart = partName || 'torso';
  }

  addMaterial(mat) {
    const id = this.materials.length;
    this.materials.push({
      name: mat.name || `Mat_${id}`,
      albedo: mat.albedo, // { w, h, data }
      normal: mat.normal || null,
      orm: mat.orm || null,
      emissive: mat.emissive || null,
      emissiveFactor: mat.emissiveFactor || [1, 1, 1],
      doubleSided: !!mat.doubleSided,
      roughnessFactor: mat.roughnessFactor ?? 1.0,
      metallicFactor: mat.metallicFactor ?? 1.0,
    });
    this.prims.push({ pos: [], norm: [], uv: [], idx: [], parts: [] });
    return id;
  }

  _addVert(prim, p, n, uv) {
    const idx = prim.pos.length / 3;
    prim.pos.push(p[0], p[1], p[2]);
    prim.norm.push(n[0], n[1], n[2]);
    prim.uv.push(uv[0], uv[1]);
    prim.parts.push(this.currentPart);
    return idx;
  }

  // Add raw triangle with optional flat normal
  addTri(matIdx, p0, p1, p2, uv0, uv1, uv2) {
    const prim = this.prims[matIdx];
    const n = vNorm(vCross(vSub(p1, p0), vSub(p2, p0)));
    const a = this._addVert(prim, p0, n, uv0);
    const b = this._addVert(prim, p1, n, uv1);
    const c = this._addVert(prim, p2, n, uv2);
    prim.idx.push(a, b, c);
  }

  // Add a clean sculpted quad grid [rows][cols] of 3D positions & UVs
  // Auto-verifies outward normal direction against refCenter (if provided) or smooth surface normals.
  addGrid(matIdx, grid, uvs, opts = {}) {
    const {
      smooth = true,
      wrapU = false,
      refCenter = null,
      flipWinding = false,
      invertCheck = false,
    } = opts;
    const prim = this.prims[matIdx];
    const R = grid.length, C = grid[0].length;

    // Check average winding vs refCenter if given
    let flip = flipWinding;
    if (refCenter) {
      let score = 0;
      for (let r = 0; r < R - 1; r++) {
        for (let c = 0; c < C - 1; c++) {
          const p00 = grid[r][c], p10 = grid[r + 1][c], p01 = grid[r][c + 1], p11 = grid[r + 1][c + 1];
          const n = vCross(vSub(p10, p00), vSub(p01, p00));
          const mid = [
            (p00[0] + p10[0] + p01[0] + p11[0]) * 0.25,
            (p00[1] + p10[1] + p01[1] + p11[1]) * 0.25,
            (p00[2] + p10[2] + p01[2] + p11[2]) * 0.25,
          ];
          const out = vSub(mid, refCenter);
          score += vDot(n, out);
        }
      }
      if (invertCheck ? score > 0 : score < 0) flip = !flip;
    }

    if (!smooth) {
      // Faceted crisp PS2 shading (each quad gets clean flat normal)
      for (let r = 0; r < R - 1; r++) {
        for (let c = 0; c < C - 1; c++) {
          const p00 = grid[r][c], p10 = grid[r + 1][c], p01 = grid[r][c + 1], p11 = grid[r + 1][c + 1];
          const t00 = uvs[r][c], t10 = uvs[r + 1][c], t01 = uvs[r][c + 1], t11 = uvs[r + 1][c + 1];
          if (!flip) {
            this.addTri(matIdx, p00, p10, p11, t00, t10, t11);
            this.addTri(matIdx, p00, p11, p01, t00, t11, t01);
          } else {
            this.addTri(matIdx, p00, p11, p10, t00, t11, t10);
            this.addTri(matIdx, p00, p01, p11, t00, t01, t11);
          }
        }
      }
      return;
    }

    // Smooth vertex normals computed across grid
    const nGrid = Array.from({ length: R }, () => Array.from({ length: C }, () => [0, 0, 0]));
    for (let r = 0; r < R - 1; r++) {
      for (let c = 0; c < C - 1; c++) {
        const p00 = grid[r][c], p10 = grid[r + 1][c], p01 = grid[r][c + 1], p11 = grid[r + 1][c + 1];
        let n1 = vCross(vSub(p10, p00), vSub(p11, p00));
        let n2 = vCross(vSub(p11, p00), vSub(p01, p00));
        if (flip) { n1 = vScale(n1, -1); n2 = vScale(n2, -1); }
        nGrid[r][c] = vAdd(nGrid[r][c], vAdd(n1, n2));
        nGrid[r + 1][c] = vAdd(nGrid[r + 1][c], n1);
        nGrid[r + 1][c + 1] = vAdd(nGrid[r + 1][c + 1], vAdd(n1, n2));
        nGrid[r][c + 1] = vAdd(nGrid[r][c + 1], n2);
      }
    }
    if (wrapU) {
      for (let r = 0; r < R; r++) {
        const avg = vAdd(nGrid[r][0], nGrid[r][C - 1]);
        nGrid[r][0] = avg;
        nGrid[r][C - 1] = avg;
      }
    }

    const vIdx = Array.from({ length: R }, () => new Int32Array(C));
    for (let r = 0; r < R; r++) {
      for (let c = 0; c < C; c++) {
        vIdx[r][c] = this._addVert(prim, grid[r][c], vNorm(nGrid[r][c]), uvs[r][c]);
      }
    }
    for (let r = 0; r < R - 1; r++) {
      for (let c = 0; c < C - 1; c++) {
        const a = vIdx[r][c], b = vIdx[r + 1][c], d = vIdx[r + 1][c + 1], e = vIdx[r][c + 1];
        if (!flip) {
          prim.idx.push(a, b, d, a, d, e);
        } else {
          prim.idx.push(a, d, b, a, e, d);
        }
      }
    }
  }

  // Extrude an open sculpted quad surface (like lab coat, hair lock, armor plate) into a watertight solid shell!
  addSolidShell(matIdx, outerGrid, uvs, thickness, opts = {}) {
    const { smooth = true, refCenter = null, flipWinding = false, backMatIdx = matIdx, backUVs = uvs } = opts;
    const R = outerGrid.length, C = outerGrid[0].length;
    // Compute vertex normals on outerGrid
    const nGrid = Array.from({ length: R }, () => Array.from({ length: C }, () => [0, 0, 0]));
    let flip = flipWinding;
    if (refCenter) {
      let score = 0;
      for (let r = 0; r < R - 1; r++) {
        for (let c = 0; c < C - 1; c++) {
          const p00 = outerGrid[r][c], p10 = outerGrid[r + 1][c], p01 = outerGrid[r][c + 1];
          const n = vCross(vSub(p10, p00), vSub(p01, p00));
          score += vDot(n, vSub(p00, refCenter));
        }
      }
      if (score < 0) flip = !flip;
    }
    for (let r = 0; r < R - 1; r++) {
      for (let c = 0; c < C - 1; c++) {
        const p00 = outerGrid[r][c], p10 = outerGrid[r + 1][c], p01 = outerGrid[r][c + 1], p11 = outerGrid[r + 1][c + 1];
        let n1 = vCross(vSub(p10, p00), vSub(p11, p00));
        let n2 = vCross(vSub(p11, p00), vSub(p01, p00));
        if (flip) { n1 = vScale(n1, -1); n2 = vScale(n2, -1); }
        nGrid[r][c] = vAdd(nGrid[r][c], vAdd(n1, n2));
        nGrid[r + 1][c] = vAdd(nGrid[r + 1][c], n1);
        nGrid[r + 1][c + 1] = vAdd(nGrid[r + 1][c + 1], vAdd(n1, n2));
        nGrid[r][c + 1] = vAdd(nGrid[r][c + 1], n2);
      }
    }
    const innerGrid = Array.from({ length: R }, (_, r) =>
      Array.from({ length: C }, (_, c) => {
        const n = vNorm(nGrid[r][c]);
        const t = typeof thickness === 'function' ? thickness(r / (R - 1 || 1), c / (C - 1 || 1)) : thickness;
        return vSub(outerGrid[r][c], vScale(n, t));
      })
    );
    // Outer face
    this.addGrid(matIdx, outerGrid, uvs, { smooth, flipWinding: flip });
    // Inner face (reversed winding!)
    this.addGrid(backMatIdx, innerGrid, backUVs, { smooth, flipWinding: !flip });
    // Stitch 4 perimeter borders cleanly
    const stitch = (pA, pB, uA, uB, rev) => {
      const g = [pA, pB], u = [uA, uB];
      this.addGrid(matIdx, g, u, { smooth: false, flipWinding: rev ? !flip : flip });
    };
    stitch(outerGrid[0], innerGrid[0], uvs[0], uvs[0], true);
    stitch(outerGrid[R - 1], innerGrid[R - 1], uvs[R - 1], uvs[R - 1], false);
    stitch(outerGrid.map(row => row[0]), innerGrid.map(row => row[0]), uvs.map(row => row[0]), uvs.map(row => row[0]), false);
    stitch(outerGrid.map(row => row[C - 1]), innerGrid.map(row => row[C - 1]), uvs.map(row => row[C - 1]), uvs.map(row => row[C - 1]), true);
  }

  // Loft closed anatomical rings [ring0, ring1, ...] where each ring has same length N (closed loop)
  addLoft(matIdx, rings, uvRect = [0, 0, 1, 1], opts = {}) {
    const { smooth = true, capStart = true, capEnd = true, uRepeat = 1, vFlip = false } = opts;
    const R = rings.length;
    const N = rings[0].length;
    const [u0, v0, u1, v1] = uvRect;

    // Build closed grid with duplicated seam column for clean UV wrap
    const grid = [];
    const uvs = [];
    let cx = 0, cy = 0, cz = 0, cnt = 0;
    for (let r = 0; r < R; r++) {
      const row = [], uRow = [];
      const tv = vFlip ? 1 - r / (R - 1 || 1) : r / (R - 1 || 1);
      const vv = lerp(v0, v1, tv);
      for (let i = 0; i <= N; i++) {
        const p = rings[r][i % N];
        row.push(p);
        uRow.push([lerp(u0, u1, ((i / N) * uRepeat) % 1.00001), vv]);
        cx += p[0]; cy += p[1]; cz += p[2]; cnt++;
      }
      grid.push(row);
      uvs.push(uRow);
    }

    // Verify outward winding per ring vs ring center!
    let score = 0;
    for (let r = 0; r < R - 1; r++) {
      let rcx = 0, rcy = 0, rcz = 0;
      for (let i = 0; i < N; i++) {
        rcx += rings[r][i][0] + rings[r + 1][i][0];
        rcy += rings[r][i][1] + rings[r + 1][i][1];
        rcz += rings[r][i][2] + rings[r + 1][i][2];
      }
      const rc = [rcx / (2 * N), rcy / (2 * N), rcz / (2 * N)];
      for (let i = 0; i < N; i++) {
        const p00 = grid[r][i], p10 = grid[r + 1][i], p01 = grid[r][i + 1];
        const n = vCross(vSub(p10, p00), vSub(p01, p00));
        score += vDot(n, vSub(p00, rc));
      }
    }
    const flip = score < 0;
    this.addGrid(matIdx, grid, uvs, { smooth, wrapU: true, flipWinding: flip });

    const capRing = (ring, isStart) => {
      let c = [0, 0, 0];
      for (const p of ring) c = vAdd(c, p);
      c = vScale(c, 1 / ring.length);
      const capUV = [(u0 + u1) * 0.5, isStart ? v0 : v1];
      const nextRing = isStart ? rings[1] : rings[R - 2];
      let nc = [0, 0, 0];
      for (const p of nextRing) nc = vAdd(nc, p);
      nc = vScale(nc, 1 / nextRing.length);
      const outDir = vNorm(vSub(c, nc));
      for (let i = 0; i < N; i++) {
        const p1 = ring[i], p2 = ring[(i + 1) % N];
        const n = vCross(vSub(p1, c), vSub(p2, c));
        const u1p = [lerp(u0, u1, i / N), isStart ? v0 : v1];
        const u2p = [lerp(u0, u1, (i + 1) / N), isStart ? v0 : v1];
        if (vDot(n, outDir) >= 0) this.addTri(matIdx, c, p1, p2, capUV, u1p, u2p);
        else this.addTri(matIdx, c, p2, p1, capUV, u2p, u1p);
      }
    };
    if (capStart) capRing(rings[0], true);
    if (capEnd) capRing(rings[R - 1], false);
  }

  // Anatomical smooth tube along a spine of points [{p, rx, rz, roll?}]
  addTube(matIdx, nodes, sides = 10, uvRect = [0, 0, 1, 1], opts = {}) {
    const { smooth = true, capStart = true, capEnd = true, shapeFn = null } = opts;
    const rings = [];
    let prevT = null, prevN = null;
    for (let i = 0; i < nodes.length; i++) {
      const p = nodes[i].p;
      const rx = nodes[i].rx ?? nodes[i].r ?? 0.05;
      const rz = nodes[i].rz ?? nodes[i].r ?? rx;
      let t;
      if (i === 0) t = vNorm(vSub(nodes[1].p, p));
      else if (i === nodes.length - 1) t = vNorm(vSub(p, nodes[i - 1].p));
      else t = vNorm(vSub(nodes[i + 1].p, nodes[i - 1].p));

      let n;
      if (!prevN) {
        const up = Math.abs(t[1]) < 0.9 ? [0, 1, 0] : [0, 0, 1];
        n = vNorm(vCross(up, t));
      } else {
        // Parallel transport frame (zero twist!)
        const proj = vSub(prevN, vScale(t, vDot(prevN, t)));
        n = vLen(proj) > 1e-4 ? vNorm(proj) : vNorm(vCross(Math.abs(t[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0], t));
      }
      const b = vNorm(vCross(t, n));
      prevT = t; prevN = n;

      const roll = nodes[i].roll || 0;
      const ring = [];
      for (let s = 0; s < sides; s++) {
        const ang = (s / sides) * Math.PI * 2 + roll;
        let ca = Math.cos(ang), sa = Math.sin(ang);
        if (shapeFn) {
          const mod = shapeFn(ang, i / (nodes.length - 1 || 1));
          ca *= mod[0]; sa *= mod[1];
        }
        const offset = vAdd(vScale(n, ca * rx), vScale(b, sa * rz));
        ring.push(vAdd(p, offset));
      }
      rings.push(ring);
    }
    this.addLoft(matIdx, rings, uvRect, { smooth, capStart, capEnd });
  }

  // Faceted or smooth ellipsoid/dome (e.g., eyes, acid sac, weak-point cores, knuckles)
  addEllipsoid(matIdx, center, radii, segU = 14, segV = 10, uvRect = [0, 0, 1, 1], opts = {}) {
    const { smooth = true, rot = [0, 0, 0], deform = null } = opts;
    const [u0, v0, u1, v1] = uvRect;
    const grid = [], uvs = [];
    for (let iv = 0; iv <= segV; iv++) {
      const tv = iv / segV;
      const phi = tv * Math.PI;
      const row = [], uRow = [];
      for (let iu = 0; iu <= segU; iu++) {
        const tu = iu / segU;
        const theta = tu * Math.PI * 2;
        let lx = Math.sin(phi) * Math.sin(theta) * radii[0];
        let ly = Math.cos(phi) * radii[1];
        let lz = Math.sin(phi) * Math.cos(theta) * radii[2];
        if (deform) {
          const d = deform(lx, ly, lz, tu, tv);
          lx = d[0]; ly = d[1]; lz = d[2];
        }
        const wp = vAdd(center, rotVec([lx, ly, lz], rot[0], rot[1], rot[2]));
        row.push(wp);
        uRow.push([lerp(u0, u1, tu), lerp(v0, v1, tv)]);
      }
      grid.push(row);
      uvs.push(uRow);
    }
    this.addGrid(matIdx, grid, uvs, { smooth, wrapU: true, refCenter: center });
  }

  // Beveled low-poly box / sci-fi panel / cuff block / buckle / bolt
  addBevelBox(matIdx, center, size, rot = [0, 0, 0], bevel = 0.004, uvRect = [0, 0, 1, 1], opts = {}) {
    const { smooth = false, frontUV = null } = opts;
    const hx = size[0] * 0.5, hy = size[1] * 0.5, hz = size[2] * 0.5;
    const b = Math.min(bevel, hx * 0.4, hy * 0.4, hz * 0.4);
    const xf = p => vAdd(center, rotVec(p, rot[0], rot[1], rot[2]));
    const [u0, v0, u1, v1] = uvRect;

    // 4-ring beveled prism along Z for super clean faceted highlights
    const profile = (s, z) => {
      const x = hx - s, y = hy - s;
      const c = Math.min(b, x * 0.35, y * 0.35);
      return [
        xf([-x + c, -y, z]), xf([x - c, -y, z]),
        xf([x, -y + c, z]),  xf([x, y - c, z]),
        xf([x - c, y, z]),   xf([-x + c, y, z]),
        xf([-x, y - c, z]),  xf([-x, -y + c, z]),
      ];
    };
    const rings = [
      profile(b, -hz),
      profile(0, -hz + b),
      profile(0, hz - b),
      profile(b, hz),
    ];
    this.addLoft(matIdx, rings, uvRect, { smooth, capStart: true, capEnd: !frontUV });
    if (frontUV) {
      // Dedicated crisp planar-mapped front face (ideal for OLED HUD screen / ID badge!)
      const [fu0, fv0, fu1, fv1] = frontUV;
      const x = hx - b, y = hy - b, z = hz + 0.0006;
      const p00 = xf([-x, y, z]), p10 = xf([-x, -y, z]), p11 = xf([x, -y, z]), p01 = xf([x, y, z]);
      this.addTri(matIdx, p00, p10, p11, [fu0, fv0], [fu0, fv1], [fu1, fv1]);
      this.addTri(matIdx, p00, p11, p01, [fu0, fv0], [fu1, fv1], [fu1, fv0]);
    }
  }

  // Sharp tapered armored fin / dorsal blade / claw horn (solid watertight 4-sided blade)
  addBlade(matIdx, base, tip, width, thick, uvRect = [0, 0, 1, 1], opts = {}) {
    const { bend = [0, 0, 0], segs = 4 } = opts;
    const axis = vNorm(vSub(tip, base));
    const ref = Math.abs(axis[0]) < 0.85 ? [1, 0, 0] : [0, 1, 0];
    const side = vNorm(vCross(axis, ref));
    const fwd = vNorm(vCross(side, axis));
    const rings = [];
    for (let i = 0; i <= segs; i++) {
      const t = i / segs;
      const w = width * Math.pow(1 - t, 0.72) * 0.5 + 0.0015;
      const th = thick * Math.pow(1 - t, 0.85) * 0.5 + 0.001;
      const curve = Math.sin(t * Math.PI * 0.85);
      const c = vAdd(vLerp(base, tip, t), vScale(bend, curve));
      rings.push([
        vAdd(c, vScale(fwd, w)),
        vAdd(c, vScale(side, th)),
        vSub(c, vScale(fwd, w)),
        vSub(c, vScale(side, th)),
      ]);
    }
    this.addLoft(matIdx, rings, uvRect, { smooth: false, capStart: true, capEnd: true });
  }

  // Ground mesh so minY = 0 (and optionally recenter X)
  ground(recenterX = false) {
    let minY = Infinity, minX = Infinity, maxX = -Infinity;
    for (const p of this.prims) {
      for (let i = 0; i < p.pos.length; i += 3) {
        if (p.pos[i + 1] < minY) minY = p.pos[i + 1];
        if (p.pos[i] < minX) minX = p.pos[i];
        if (p.pos[i] > maxX) maxX = p.pos[i];
      }
    }
    const dx = recenterX ? -(minX + maxX) * 0.5 : 0;
    const dy = -minY;
    for (const p of this.prims) {
      for (let i = 0; i < p.pos.length; i += 3) {
        p.pos[i] += dx;
        p.pos[i + 1] += dy;
      }
    }
  }

  getStats() {
    let verts = 0, tris = 0;
    let min = [Infinity, Infinity, Infinity], max = [-Infinity, -Infinity, -Infinity];
    for (const p of this.prims) {
      verts += p.pos.length / 3;
      tris += p.idx.length / 3;
      for (let i = 0; i < p.pos.length; i += 3) {
        for (let k = 0; k < 3; k++) {
          if (p.pos[i + k] < min[k]) min[k] = p.pos[i + k];
          if (p.pos[i + k] > max[k]) max[k] = p.pos[i + k];
        }
      }
    }
    return {
      verts, tris, min, max,
      size: [max[0] - min[0], max[1] - min[1], max[2] - min[2]],
      center: [(min[0] + max[0]) * 0.5, (min[1] + max[1]) * 0.5, (min[2] + max[2]) * 0.5],
    };
  }

  // Export clean Godot 4 / Meta Quest 3 glTF 2.0 .glb
  exportGLB(outPath) {
    const chunks = [];
    let byteOffset = 0;
    const bufferViews = [];
    const accessors = [];
    const images = [];
    const textures = [];
    const gltfMaterials = [];
    const primitives = [];

    const pushBuf = (buf, target) => {
      const pad = (4 - (buf.length % 4)) % 4;
      const b = pad ? Buffer.concat([buf, Buffer.alloc(pad)]) : buf;
      const bv = { buffer: 0, byteOffset, byteLength: buf.length };
      if (target) bv.target = target;
      const idx = bufferViews.length;
      bufferViews.push(bv);
      chunks.push(b);
      byteOffset += b.length;
      return idx;
    };

    const addTexture = (imgObj) => {
      if (!imgObj) return -1;
      const png = encodePNG(imgObj.w, imgObj.h, imgObj.data);
      const bv = pushBuf(png);
      const imgIdx = images.length;
      images.push({ bufferView: bv, mimeType: 'image/png' });
      const texIdx = textures.length;
      textures.push({ sampler: 0, source: imgIdx });
      return texIdx;
    };

    for (let m = 0; m < this.materials.length; m++) {
      const mat = this.materials[m];
      const baseTex = addTexture(mat.albedo);
      const normTex = addTexture(mat.normal);
      const ormTex = addTexture(mat.orm);
      const emisTex = addTexture(mat.emissive);

      const gMat = {
        name: mat.name,
        pbrMetallicRoughness: {
          baseColorTexture: { index: baseTex },
          metallicFactor: mat.metallicFactor,
          roughnessFactor: mat.roughnessFactor,
        },
        doubleSided: mat.doubleSided,
      };
      if (ormTex >= 0) {
        gMat.pbrMetallicRoughness.metallicRoughnessTexture = { index: ormTex };
        gMat.occlusionTexture = { index: ormTex, strength: 0.85 };
      }
      if (normTex >= 0) gMat.normalTexture = { index: normTex, scale: 0.75 };
      if (emisTex >= 0) {
        gMat.emissiveTexture = { index: emisTex };
        gMat.emissiveFactor = mat.emissiveFactor;
      }
      gltfMaterials.push(gMat);

      const p = this.prims[m];
      if (p.idx.length === 0) continue;

      const posArr = new Float32Array(p.pos);
      const normArr = new Float32Array(p.norm);
      const uvArr = new Float32Array(p.uv);
      const vCount = posArr.length / 3;
      const useU32 = vCount > 65535;
      const idxArr = useU32 ? new Uint32Array(p.idx) : new Uint16Array(p.idx);

      let minP = [Infinity, Infinity, Infinity], maxP = [-Infinity, -Infinity, -Infinity];
      for (let i = 0; i < posArr.length; i += 3) {
        for (let k = 0; k < 3; k++) {
          if (posArr[i + k] < minP[k]) minP[k] = posArr[i + k];
          if (posArr[i + k] > maxP[k]) maxP[k] = posArr[i + k];
        }
      }

      const bvPos = pushBuf(Buffer.from(posArr.buffer), 34962);
      const bvNorm = pushBuf(Buffer.from(normArr.buffer), 34962);
      const bvUV = pushBuf(Buffer.from(uvArr.buffer), 34962);
      const bvIdx = pushBuf(Buffer.from(idxArr.buffer), 34963);

      const accPos = accessors.length;
      accessors.push({ bufferView: bvPos, componentType: 5126, count: vCount, type: 'VEC3', min: minP, max: maxP });
      const accNorm = accessors.length;
      accessors.push({ bufferView: bvNorm, componentType: 5126, count: vCount, type: 'VEC3' });
      const accUV = accessors.length;
      accessors.push({ bufferView: bvUV, componentType: 5126, count: vCount, type: 'VEC2' });
      const accIdx = accessors.length;
      accessors.push({ bufferView: bvIdx, componentType: useU32 ? 5125 : 5123, count: idxArr.length, type: 'SCALAR' });

      // Encode exact per-vertex part tags via compact RLE inside primitive extras!
      const partNames = [];
      const partMap = new Map();
      const partRuns = [];
      let lastId = -1, runLen = 0;
      for (let i = 0; i < p.parts.length; i++) {
        const pn = p.parts[i] || 'torso';
        let pid = partMap.get(pn);
        if (pid === undefined) {
          pid = partNames.length;
          partNames.push(pn);
          partMap.set(pn, pid);
        }
        if (pid === lastId) {
          runLen++;
        } else {
          if (runLen > 0) partRuns.push(lastId, runLen);
          lastId = pid;
          runLen = 1;
        }
      }
      if (runLen > 0) partRuns.push(lastId, runLen);

      primitives.push({
        attributes: { POSITION: accPos, NORMAL: accNorm, TEXCOORD_0: accUV },
        indices: accIdx,
        material: m,
        extras: { partNames, partRuns },
      });
    }

    const binBuf = Buffer.concat(chunks);
    const gltf = {
      asset: { version: '2.0', generator: 'SLEK PS2 Quad & Artist-Texture Engine' },
      scene: 0,
      scenes: [{ nodes: [0] }],
      nodes: [{ name: this.name, mesh: 0 }],
      meshes: [{ name: this.name + '_Mesh', primitives }],
      materials: gltfMaterials,
      textures,
      images,
      samplers: [{ magFilter: 9729, minFilter: 9987, wrapS: 10497, wrapT: 10497 }],
      accessors,
      bufferViews,
      buffers: [{ byteLength: binBuf.length }],
    };

    let jsonBuf = Buffer.from(JSON.stringify(gltf), 'utf8');
    const jPad = (4 - (jsonBuf.length % 4)) % 4;
    if (jPad) jsonBuf = Buffer.concat([jsonBuf, Buffer.alloc(jPad, 0x20)]);

    const totalLen = 12 + 8 + jsonBuf.length + 8 + binBuf.length;
    const header = Buffer.alloc(12);
    header.writeUInt32LE(0x46546c67, 0); // glTF
    header.writeUInt32LE(2, 4);
    header.writeUInt32LE(totalLen, 8);
    const jHdr = Buffer.alloc(8); jHdr.writeUInt32LE(jsonBuf.length, 0); jHdr.writeUInt32LE(0x4e4f534a, 4);
    const bHdr = Buffer.alloc(8); bHdr.writeUInt32LE(binBuf.length, 0); bHdr.writeUInt32LE(0x004e4942, 4);

    fs.writeFileSync(outPath, Buffer.concat([header, jHdr, jsonBuf, bHdr, binBuf]));
    return this.getStats();
  }
}

// ---- Perspective-Correct Textured Software PBR Turnaround Renderer ----
// Renders a 3-panel 1320x540 PNG directly from the exact PS2Model vertices & textures!
export function renderTexturedTurnaroundPNG(model, outPath, opts = {}) {
  const pw = 440, ph = 540;
  const W = pw * 3, H = ph;
  const rgba = new Uint8Array(W * H * 4);
  const stats = model.getStats();
  const h = stats.size[1] || 1;
  const cx = stats.center[0], cy = stats.center[1], cz = stats.center[2];

  const views = opts.views || [
    { yaw: 0.0,   pitch: 0.05, target: [cx, cy, cz], dist: h * 1.48, fov: 36 },
    { yaw: 0.62,  pitch: 0.10, target: [cx, cy, cz], dist: h * 1.48, fov: 36 },
    opts.closeup || { yaw: -0.18, pitch: 0.04, target: [cx, stats.max[1] - h * 0.14, cz], dist: h * 0.42, fov: 32 },
  ];

  // Studio gradient background
  for (let y = 0; y < H; y++) {
    const tv = y / H;
    const r = Math.round(lerp(36, 16, tv));
    const g = Math.round(lerp(42, 19, tv));
    const b = Math.round(lerp(50, 24, tv));
    for (let x = 0; x < W; x++) {
      const o = (y * W + x) * 4;
      rgba[o] = r; rgba[o + 1] = g; rgba[o + 2] = b; rgba[o + 3] = 255;
    }
  }

  const keyDir = vNorm([0.55, 0.72, 0.85]);
  const fillDir = vNorm([-0.75, 0.25, 0.45]);
  const rimDir = vNorm([0.1, 0.45, -0.9]);

  for (let vp = 0; vp < 3; vp++) {
    const v = views[vp];
    const ox = vp * pw;
    const zbuf = new Float32Array(pw * ph).fill(1e9);

    const cyaw = Math.cos(v.yaw), syaw = Math.sin(v.yaw);
    const cp = Math.cos(v.pitch), sp = Math.sin(v.pitch);
    const camPos = [
      v.target[0] + v.dist * cp * syaw,
      v.target[1] + v.dist * sp,
      v.target[2] + v.dist * cp * cyaw,
    ];
    const fwd = vNorm(vSub(v.target, camPos));
    const right = vNorm(vCross(fwd, [0, 1, 0]));
    const up = vNorm(vCross(right, fwd));
    const fScale = (ph * 0.5) / Math.tan((v.fov * Math.PI / 180) * 0.5);

    // Subtle floor disc on full-body views
    if (vp < 2) {
      for (let py = Math.floor(ph * 0.65); py < ph; py++) {
        for (let px = 0; px < pw; px++) {
          const sx = (px - pw * 0.5) / fScale, sy = -(py - ph * 0.5) / fScale;
          const rd = vNorm(vAdd(vAdd(fwd, vScale(right, sx)), vScale(up, sy)));
          if (rd[1] < -0.01) {
            const t = -camPos[1] / rd[1];
            if (t > 0 && t < 30) {
              const hx = camPos[0] + rd[0] * t - cx, hz = camPos[2] + rd[2] * t - cz;
              const d = Math.hypot(hx, hz) / (h * 0.48);
              if (d < 1.0) {
                const ao = smoothstep(0.0, 1.0, d);
                const o = (py * W + (ox + px)) * 4;
                const sh = lerp(0.55, 1.0, ao);
                rgba[o] = Math.round(rgba[o] * sh + 8 * (1 - d));
                rgba[o + 1] = Math.round(rgba[o + 1] * sh + 10 * (1 - d));
                rgba[o + 2] = Math.round(rgba[o + 2] * sh + 14 * (1 - d));
              }
            }
          }
        }
      }
    }

    // Rasterize every material primitive
    for (let m = 0; m < model.prims.length; m++) {
      const prim = model.prims[m];
      const mat = model.materials[m];
      const tex = mat.albedo;
      const emis = mat.emissive;
      const orm = mat.orm;
      const ef = mat.emissiveFactor || [1, 1, 1];

      const vCount = prim.pos.length / 3;
      const scrX = new Float32Array(vCount);
      const scrY = new Float32Array(vCount);
      const camZ = new Float32Array(vCount);

      for (let i = 0; i < vCount; i++) {
        const px = prim.pos[i * 3] - camPos[0];
        const py = prim.pos[i * 3 + 1] - camPos[1];
        const pz = prim.pos[i * 3 + 2] - camPos[2];
        const czv = px * fwd[0] + py * fwd[1] + pz * fwd[2];
        camZ[i] = czv;
        if (czv > 0.02) {
          const rx = px * right[0] + py * right[1] + pz * right[2];
          const uy = px * up[0] + py * up[1] + pz * up[2];
          scrX[i] = pw * 0.5 + (rx / czv) * fScale;
          scrY[i] = ph * 0.5 - (uy / czv) * fScale;
        }
      }

      for (let t = 0; t < prim.idx.length; t += 3) {
        const i0 = prim.idx[t], i1 = prim.idx[t + 1], i2 = prim.idx[t + 2];
        const z0 = camZ[i0], z1 = camZ[i1], z2 = camZ[i2];
        if (z0 <= 0.03 || z1 <= 0.03 || z2 <= 0.03) continue;

        const x0 = scrX[i0], y0 = scrY[i0];
        const x1 = scrX[i1], y1 = scrY[i1];
        const x2 = scrX[i2], y2 = scrY[i2];

        const area = (x1 - x0) * (y2 - y0) - (y1 - y0) * (x2 - x0);
        // Screen-space Y is flipped downward, so CCW front faces have area < 0
        if (!mat.doubleSided && area >= 0) continue;
        if (Math.abs(area) < 0.01) continue;
        const backFace = area > 0;
        const invArea = 1 / area;

        const minX = clamp(Math.floor(Math.min(x0, x1, x2)), 0, pw - 1);
        const maxX = clamp(Math.ceil(Math.max(x0, x1, x2)), 0, pw - 1);
        const minY = clamp(Math.floor(Math.min(y0, y1, y2)), 0, ph - 1);
        const maxY = clamp(Math.ceil(Math.max(y0, y1, y2)), 0, ph - 1);

        const iz0 = 1 / z0, iz1 = 1 / z1, iz2 = 1 / z2;
        const u0z = prim.uv[i0 * 2] * iz0, v0z = prim.uv[i0 * 2 + 1] * iz0;
        const u1z = prim.uv[i1 * 2] * iz1, v1z = prim.uv[i1 * 2 + 1] * iz1;
        const u2z = prim.uv[i2 * 2] * iz2, v2z = prim.uv[i2 * 2 + 1] * iz2;

        const n0x = prim.norm[i0 * 3], n0y = prim.norm[i0 * 3 + 1], n0z = prim.norm[i0 * 3 + 2];
        const n1x = prim.norm[i1 * 3], n1y = prim.norm[i1 * 3 + 1], n1z = prim.norm[i1 * 3 + 2];
        const n2x = prim.norm[i2 * 3], n2y = prim.norm[i2 * 3 + 1], n2z = prim.norm[i2 * 3 + 2];

        for (let py = minY; py <= maxY; py++) {
          const sy = py + 0.5;
          for (let px = minX; px <= maxX; px++) {
            const sx = px + 0.5;
            const w0 = ((x1 - sx) * (y2 - sy) - (y1 - sy) * (x2 - sx)) * invArea;
            const w1 = ((x2 - sx) * (y0 - sy) - (y2 - sy) * (x0 - sx)) * invArea;
            const w2 = 1 - w0 - w1;
            if (w0 < -1e-4 || w1 < -1e-4 || w2 < -1e-4) continue;

            const iz = w0 * iz0 + w1 * iz1 + w2 * iz2;
            const z = 1 / iz;
            const zi = py * pw + px;
            if (z >= zbuf[zi]) continue;
            zbuf[zi] = z;

            let u = (w0 * u0z + w1 * u1z + w2 * u2z) * z;
            let vv = (w0 * v0z + w1 * v1z + w2 * v2z) * z;
            u = u - Math.floor(u);
            vv = vv - Math.floor(vv);

            let nx = w0 * n0x + w1 * n1x + w2 * n2x;
            let ny = w0 * n0y + w1 * n1y + w2 * n2y;
            let nz = w0 * n0z + w1 * n1z + w2 * n2z;
            if (backFace) { nx = -nx; ny = -ny; nz = -nz; }
            const nl = Math.hypot(nx, ny, nz) || 1;
            nx /= nl; ny /= nl; nz /= nl;

            const tx = u * (tex.w - 1), ty = vv * (tex.h - 1);
            const [ar, ag, ab] = sampleBilinear(tex, tx, ty);
            // Convert sRGB to linear for realistic shading
            let lr = Math.pow(ar / 255, 2.2), lg = Math.pow(ag / 255, 2.2), lb = Math.pow(ab / 255, 2.2);

            let ao = 1.0, rough = 0.65, metal = 0.0;
            if (orm) {
              const oi = (clamp(Math.round(ty), 0, orm.h - 1) * orm.w + clamp(Math.round(tx), 0, orm.w - 1)) * 4;
              ao = lerp(0.55, 1.0, orm.data[oi] / 255);
              rough = orm.data[oi + 1] / 255;
              metal = orm.data[oi + 2] / 255;
            }

            // Soft PS2-remaster studio lighting (keeps artist-painted diffuse rich & readable!)
            const ndlKey = Math.max(0, nx * keyDir[0] + ny * keyDir[1] + nz * keyDir[2]);
            const ndlFill = Math.max(0, nx * fillDir[0] + ny * fillDir[1] + nz * fillDir[2]);
            const ndlRim = Math.max(0, nx * rimDir[0] + ny * rimDir[1] + nz * rimDir[2]);
            const ndv = Math.max(0.05, -(nx * fwd[0] + ny * fwd[1] + nz * fwd[2]));
            const fres = Math.pow(1 - ndv, 3.0);

            // Specular highlight (Blinn-Phong)
            const hKey = vNorm(vSub(keyDir, fwd));
            const ndh = Math.max(0, nx * hKey[0] + ny * hKey[1] + nz * hKey[2]);
            const shin = lerp(64, 6, rough);
            const spec = Math.pow(ndh, shin) * lerp(0.55, 0.04, rough);

            // Warm key + cool fill + gentle ambient so painted textures shine clearly
            const diffR = (0.34 + 0.78 * ndlKey + 0.24 * ndlFill) * ao;
            const diffG = (0.35 + 0.76 * ndlKey + 0.26 * ndlFill) * ao;
            const diffB = (0.38 + 0.72 * ndlKey + 0.30 * ndlFill) * ao;

            let cr = lr * diffR * (1 - metal * 0.45) + spec * lerp(1.0, lr * 1.4, metal) + fres * (0.07 + 0.20 * ndlRim);
            let cg = lg * diffG * (1 - metal * 0.45) + spec * lerp(0.98, lg * 1.4, metal) + fres * (0.08 + 0.22 * ndlRim);
            let cb = lb * diffB * (1 - metal * 0.45) + spec * lerp(0.95, lb * 1.4, metal) + fres * (0.10 + 0.25 * ndlRim);

            if (emis) {
              const [er, eg, eb] = sampleBilinear(emis, tx, ty);
              cr += Math.pow(er / 255, 1.8) * ef[0] * 1.45;
              cg += Math.pow(eg / 255, 1.8) * ef[1] * 1.45;
              cb += Math.pow(eb / 255, 1.8) * ef[2] * 1.45;
            }

            // ACES-inspired gentle filmic curve + sRGB output
            const tone = c => Math.pow(clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), 0, 1), 1 / 2.2);
            const o = (py * W + (ox + px)) * 4;
            rgba[o]     = clamp(Math.round(tone(cr) * 255), 0, 255);
            rgba[o + 1] = clamp(Math.round(tone(cg) * 255), 0, 255);
            rgba[o + 2] = clamp(Math.round(tone(cb) * 255), 0, 255);
            rgba[o + 3] = 255;
          }
        }
      }
    }

    // Subtle panel divider line
    if (vp > 0) {
      for (let y = 0; y < H; y++) {
        const o = (y * W + ox) * 4;
        rgba[o] = 62; rgba[o + 1] = 72; rgba[o + 2] = 86;
      }
    }
  }

  fs.writeFileSync(outPath, encodePNG(W, H, rgba));
}
