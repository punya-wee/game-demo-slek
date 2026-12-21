// Procedural PBR Texture Atlas Generator (Albedo, Normal, Roughness/Metallic, Emissive PNGs)
// Zero external dependencies — uses built-in Node zlib for valid PNG encoding.

import zlib from 'node:zlib';

// ---------- Minimal CRC32 + PNG Encoder ----------
const CRC_TABLE = new Uint32Array(256);
for (let i = 0; i < 256; i++) {
  let c = i;
  for (let k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
  CRC_TABLE[i] = c >>> 0;
}
function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}
function pngChunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const t = Buffer.from(type, 'ascii');
  const body = Buffer.concat([t, data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body), 0);
  return Buffer.concat([len, body, crc]);
}
export function encodePNG(width, height, rgba) {
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 6; // RGBA
  ihdr[10] = 0; ihdr[11] = 0; ihdr[12] = 0;

  const stride = width * 4;
  const raw = Buffer.alloc((stride + 1) * height);
  for (let y = 0; y < height; y++) {
    raw[y * (stride + 1)] = 0; // filter None
    raw.set(rgba.subarray(y * stride, (y + 1) * stride), y * (stride + 1) + 1);
  }
  const idat = zlib.deflateSync(raw, { level: 6 });
  const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  return Buffer.concat([sig, pngChunk('IHDR', ihdr), pngChunk('IDAT', idat), pngChunk('IEND', Buffer.alloc(0))]);
}

// ---------- Fast Deterministic Noise ----------
function hash2(x, y) {
  let h = (x * 374761393 + y * 668265263) | 0;
  h = ((h ^ (h >> 13)) * 1274126177) | 0;
  return ((h ^ (h >> 16)) >>> 0) / 4294967295;
}
function smoothstep(t) { return t * t * (3 - 2 * t); }
function vnoise(x, y) {
  const ix = Math.floor(x), iy = Math.floor(y);
  const fx = smoothstep(x - ix), fy = smoothstep(y - iy);
  const a = hash2(ix, iy), b = hash2(ix + 1, iy);
  const c = hash2(ix, iy + 1), d = hash2(ix + 1, iy + 1);
  return a + (b - a) * fx + (c - a) * fy + (a - b - c + d) * fx * fy;
}
function fbm(x, y, oct = 4) {
  let v = 0, amp = 0.5, freq = 1;
  for (let i = 0; i < oct; i++) {
    v += amp * vnoise(x * freq, y * freq);
    freq *= 2.03; amp *= 0.5;
  }
  return v;
}
// Cellular / Voronoi distance for basalt cracks, acid bubbles, molten lava veins
function voronoi(x, y) {
  const ix = Math.floor(x), iy = Math.floor(y);
  let d1 = 9, d2 = 9;
  for (let dy = -1; dy <= 1; dy++) {
    for (let dx = -1; dx <= 1; dx++) {
      const cx = ix + dx, cy = iy + dy;
      const px = cx + hash2(cx * 3 + 11, cy * 7 + 19);
      const py = cy + hash2(cx * 5 + 23, cy * 11 + 31);
      const d = Math.hypot(x - px, y - py);
      if (d < d1) { d2 = d1; d1 = d; }
      else if (d < d2) { d2 = d; }
    }
  }
  return { d1, edge: d2 - d1 };
}

const clamp01 = (v) => (v < 0 ? 0 : v > 1 ? 1 : v);
const lerp = (a, b, t) => a + (b - a) * t;

// ---------- Tiny 5x7 Pixel Font for Crisp Stencils ("S-01", "HP 100", "W 1/3") ----------
const FONT = {
  '0': ['01110','10001','10011','10101','11001','10001','01110'],
  '1': ['00100','01100','00100','00100','00100','00100','01110'],
  '2': ['01110','10001','00001','00110','01000','10000','11111'],
  '3': ['11110','00001','00001','01110','00001','00001','11110'],
  'S': ['01111','10000','10000','01110','00001','00001','11110'],
  '-': ['00000','00000','00000','11111','00000','00000','00000'],
  'H': ['10001','10001','10001','11111','10001','10001','10001'],
  'P': ['11110','10001','10001','11110','10000','10000','10000'],
  'W': ['10001','10001','10001','10101','10101','11011','10001'],
  '/': ['00001','00010','00100','00100','01000','10000','00000'],
  ' ': ['00000','00000','00000','00000','00000','00000','00000'],
};

// ---------- Atlas Canvas Wrapper ----------
export class TextureAtlas {
  constructor(size = 512) {
    this.size = size;
    const n = size * size * 4;
    this.albedo = new Uint8Array(n);
    this.orm = new Uint8Array(n);      // R=AO, G=Roughness, B=Metallic, A=255
    this.emissive = new Uint8Array(n); // RGB emissive, A=255
    this.height = new Float32Array(size * size);
    for (let i = 0; i < size * size; i++) {
      this.albedo[i * 4 + 3] = 255;
      this.orm[i * 4] = 255; this.orm[i * 4 + 1] = 160; this.orm[i * 4 + 2] = 0; this.orm[i * 4 + 3] = 255;
      this.emissive[i * 4 + 3] = 255;
    }
  }

  // Paint a rectangular UV tile [u0,v0,u1,v1] in 0..1 using callback(u, v, px, py) -> { c:[r,g,b], r, m, h, e?:[r,g,b], ao? }
  fillTile(u0, v0, u1, v1, fn) {
    const S = this.size;
    const x0 = Math.max(0, Math.floor(u0 * S));
    const y0 = Math.max(0, Math.floor(v0 * S));
    const x1 = Math.min(S, Math.ceil(u1 * S));
    const y1 = Math.min(S, Math.ceil(v1 * S));
    for (let y = y0; y < y1; y++) {
      const v = (y - y0) / Math.max(1, y1 - y0 - 1);
      for (let x = x0; x < x1; x++) {
        const u = (x - x0) / Math.max(1, x1 - x0 - 1);
        const res = fn(u, v, x, y);
        const idx = (y * S + x) * 4;
        this.albedo[idx]     = Math.round(clamp01(res.c[0]) * 255);
        this.albedo[idx + 1] = Math.round(clamp01(res.c[1]) * 255);
        this.albedo[idx + 2] = Math.round(clamp01(res.c[2]) * 255);
        this.orm[idx]        = Math.round(clamp01(res.ao ?? 1.0) * 255);
        this.orm[idx + 1]    = Math.round(clamp01(res.r ?? 0.65) * 255);
        this.orm[idx + 2]    = Math.round(clamp01(res.m ?? 0.0) * 255);
        this.height[y * S + x] = res.h ?? 0.5;
        if (res.e) {
          this.emissive[idx]     = Math.round(clamp01(res.e[0]) * 255);
          this.emissive[idx + 1] = Math.round(clamp01(res.e[1]) * 255);
          this.emissive[idx + 2] = Math.round(clamp01(res.e[2]) * 255);
        }
      }
    }
  }

  drawText(u0, v0, text, pixelScale, col, emissiveCol = null, alpha = 1.0) {
    const S = this.size;
    let cx = Math.floor(u0 * S);
    const cy = Math.floor(v0 * S);
    for (const ch of text) {
      const glyph = FONT[ch] || FONT[' '];
      for (let gy = 0; gy < 7; gy++) {
        for (let gx = 0; gx < 5; gx++) {
          if (glyph[gy][gx] !== '1') continue;
          for (let sy = 0; sy < pixelScale; sy++) {
            for (let sx = 0; sx < pixelScale; sx++) {
              const px = cx + gx * pixelScale + sx;
              const py = cy + gy * pixelScale + sy;
              if (px < 0 || px >= S || py < 0 || py >= S) continue;
              const idx = (py * S + px) * 4;
              // Slight stencil distress noise when non-emissive
              const a = emissiveCol ? alpha : alpha * (0.72 + 0.28 * hash2(px, py));
              this.albedo[idx]     = Math.round(lerp(this.albedo[idx], col[0] * 255, a));
              this.albedo[idx + 1] = Math.round(lerp(this.albedo[idx + 1], col[1] * 255, a));
              this.albedo[idx + 2] = Math.round(lerp(this.albedo[idx + 2], col[2] * 255, a));
              if (emissiveCol) {
                this.emissive[idx]     = Math.round(clamp01(emissiveCol[0]) * 255);
                this.emissive[idx + 1] = Math.round(clamp01(emissiveCol[1]) * 255);
                this.emissive[idx + 2] = Math.round(clamp01(emissiveCol[2]) * 255);
              }
            }
          }
        }
      }
      cx += 6 * pixelScale;
    }
  }

  // Generate Sobel Tangent-Space Normal Map from heightfield
  buildNormalMap(strength = 3.2) {
    const S = this.size;
    const out = new Uint8Array(S * S * 4);
    const H = (x, y) => this.height[Math.max(0, Math.min(S - 1, y)) * S + Math.max(0, Math.min(S - 1, x))];
    for (let y = 0; y < S; y++) {
      for (let x = 0; x < S; x++) {
        const tl = H(x - 1, y - 1), tc = H(x, y - 1), tr = H(x + 1, y - 1);
        const ml = H(x - 1, y),                        mr = H(x + 1, y);
        const bl = H(x - 1, y + 1), bc = H(x, y + 1), br = H(x + 1, y + 1);
        const dx = (tr + 2 * mr + br - tl - 2 * ml - bl) * strength;
        const dy = (bl + 2 * bc + br - tl - 2 * tc - tr) * strength;
        const dz = 1.0;
        const inv = 1 / Math.hypot(dx, dy, dz);
        const idx = (y * S + x) * 4;
        out[idx]     = Math.round((-dx * inv * 0.5 + 0.5) * 255);
        out[idx + 1] = Math.round((-dy * inv * 0.5 + 0.5) * 255);
        out[idx + 2] = Math.round((dz * inv * 0.5 + 0.5) * 255);
        out[idx + 3] = 255;
      }
    }
    return out;
  }

  exportPNGs(normalStrength = 3.0) {
    const normal = this.buildNormalMap(normalStrength);
    return {
      albedo: encodePNG(this.size, this.size, this.albedo),
      normal: encodePNG(this.size, this.size, normal),
      orm: encodePNG(this.size, this.size, this.orm),
      emissive: encodePNG(this.size, this.size, this.emissive),
    };
  }
}

// =========================================================================
// ATLAS 1: DR. ELLIE + VR HIGH-TECH WRIST CUFF (4x4 UV Grid, 1024x1024)
// Tile Layout (each tile = 0.25 x 0.25):
// (0,0) Face & Tired Eyes   (1,0) Hair Strands       (2,0) Lab Coat Clean+Folds  (3,0) Lab Coat Hem (Blood+Mars Dust)
// (0,1) Under-Suit Dark     (1,1) Under-Suit Light   (2,1) Titanium Wrist Cuff   (3,1) OLED HUD ("HP 100" + ECG + "W 1/3")
// (0,2) Bandaged Hand/Skin  (1,2) Glove & Straps     (2,2) EVA Collar Alloy      (3,2) ID Badge + Yellow Star Sticker
// (0,3) Leather Mars Boot   (1,3) Woven Bracelet     (2,3) Skin Forearm/Neck     (3,3) Glowing Cyan Micro-LED
// =========================================================================
export const ELLIE_TILES = {
  face:       [0.00, 0.00, 0.25, 0.25],
  hair:       [0.25, 0.00, 0.50, 0.25],
  coat:       [0.50, 0.00, 0.75, 0.25],
  coat_hem:   [0.75, 0.00, 1.00, 0.25],
  suit_dark:  [0.00, 0.25, 0.25, 0.50],
  suit_light: [0.25, 0.25, 0.50, 0.50],
  titanium:   [0.50, 0.25, 0.75, 0.50],
  hud:        [0.75, 0.25, 1.00, 0.50],
  bandage:    [0.00, 0.50, 0.25, 0.75],
  glove:      [0.25, 0.50, 0.50, 0.75],
  eva:        [0.50, 0.50, 0.75, 0.75],
  badge:      [0.75, 0.50, 1.00, 0.75],
  boot:       [0.00, 0.75, 0.25, 1.00],
  bracelet:   [0.25, 0.75, 0.50, 1.00],
  skin:       [0.50, 0.75, 0.75, 1.00],
  led_teal:   [0.75, 0.75, 1.00, 1.00],
};

export function createEllieAtlas(size = 1024) {
  const A = new TextureAtlas(size);

  // (0,0) High-Clarity Face Texture (Front-hemisphere UV: u=0.5 center, u=0.15..0.85 covers full face width!)
  A.fillTile(...ELLIE_TILES.face, (u, v) => {
    const n = fbm(u * 26, v * 26, 4);
    const fine = fbm(u * 64, v * 64, 2);
    // Warm pale realistic human skin base with subtle cheek/forehead variation
    let r = 0.85 - 0.05 * n - 0.02 * fine;
    let g = 0.70 - 0.05 * n - 0.02 * fine;
    let b = 0.62 - 0.04 * n - 0.02 * fine;
    let rough = 0.52 + 0.08 * n, h = 0.5 + 0.04 * n;

    const dx = Math.abs(u - 0.5);
    // Soft jawline & temple contour shading
    const jawShade = clamp01((dx - 0.30) * 3.0) * 0.14;
    r -= jawShade; g -= jawShade * 1.05; b -= jawShade * 1.05;

    // Soft cheekbone contour & subtle rosy undertone
    if (dx > 0.12 && dx < 0.34 && v > 0.48 && v < 0.72) {
      const hollow = Math.exp(-Math.pow((dx - 0.24) * 9, 2) - Math.pow((v - 0.62) * 10, 2));
      r -= hollow * 0.09; g -= hollow * 0.10; b -= hollow * 0.09;
      const blush = Math.exp(-Math.pow((dx - 0.22) * 10, 2) - Math.pow((v - 0.55) * 11, 2));
      r += blush * 0.04; g -= blush * 0.02; b -= blush * 0.02;
    }

    // Large, crystal-clear almond eyes & exhausted dark under-eye circles
    for (const ex of [0.33, 0.67]) {
      // Tired dark under-eye shadow
      const ed = Math.hypot((u - ex) * 0.95, (v - 0.49) * 1.85);
      if (ed < 0.135) {
        const k = Math.pow(1 - ed / 0.135, 1.3);
        r -= k * 0.24; g -= k * 0.25; b -= k * 0.21;
        h -= k * 0.16;
      }
      // Upper eyelid crease
      const creaseY = 0.395 + Math.pow((u - ex) * 5.2, 2) * 0.032;
      if (Math.abs(u - ex) < 0.10 && Math.abs(v - creaseY) < 0.009) {
        r -= 0.16; g -= 0.16; b -= 0.14; h -= 0.08;
      }
      // Almond Sclera (white of eye)
      const eyeD = Math.hypot((u - ex) * 1.15, (v - 0.448) * 3.0);
      if (eyeD < 0.105) {
        const edgeAO = clamp01((eyeD - 0.075) / 0.030);
        r = lerp(0.91, 0.68, edgeAO); g = lerp(0.89, 0.63, edgeAO); b = lerp(0.87, 0.62, edgeAO);
        rough = 0.10; h = 0.58;
        // Rich dark hazel-brown iris with ring detail
        const irD = Math.hypot((u - ex) * 1.85, (v - 0.448) * 2.15);
        if (irD < 0.072) {
          const limbal = clamp01((irD - 0.052) / 0.020);
          r = lerp(0.28, 0.08, limbal); g = lerp(0.18, 0.05, limbal); b = lerp(0.12, 0.04, limbal);
          rough = 0.06;
        }
        // Crisp black pupil
        if (irD < 0.036) { r = 0.03; g = 0.03; b = 0.04; }
        // Bright specular catchlights (makes eyes look alive!)
        if (Math.hypot(u - (ex - 0.015), v - 0.434) < 0.014) { r = 1; g = 1; b = 1; }
        if (Math.hypot(u - (ex + 0.012), v - 0.456) < 0.007) { r = 0.85; g = 0.90; b = 0.95; }
      }
      // Crisp dark upper eyelash line
      const lashY = 0.415 + Math.pow((u - ex) * 4.8, 2) * 0.030;
      if (Math.abs(u - ex) < 0.095 && Math.abs(v - lashY) < 0.012) {
        r = 0.07; g = 0.05; b = 0.05; h = 0.62;
      }
      // Tapered expressive dark brown eyebrows
      const browDx = (u - ex) / 0.105;
      if (Math.abs(browDx) < 1.0) {
        const browArch = 0.345 - (1 - browDx * browDx) * 0.024 + (u < 0.5 ? browDx : -browDx) * 0.014;
        const browThick = 0.017 * Math.sqrt(Math.max(0, 1 - browDx * browDx));
        const bd = Math.abs(v - browArch);
        if (bd < browThick) {
          const bk = 1 - bd / browThick;
          r = lerp(r, 0.16, bk * 0.88); g = lerp(g, 0.10, bk * 0.88); b = lerp(b, 0.08, bk * 0.88);
          h += bk * 0.10;
        }
      }
    }

    // Soft nose bridge highlight & subtle nostril shading
    if (dx < 0.055 && v > 0.43 && v < 0.64) {
      const ns = (1 - dx / 0.055) * 0.07;
      r += ns; g += ns * 0.85; b += ns * 0.75; h += ns * 2.0;
    }
    for (const nx of [0.46, 0.54]) {
      if (Math.hypot((u - nx) * 2.2, (v - 0.635) * 3.5) < 0.035) {
        r -= 0.18; g -= 0.18; b -= 0.16; h -= 0.12;
      }
    }

    // Sculpted natural lips (upper cupid's bow + fuller lower lip)
    const lipD = Math.hypot((u - 0.5) * 1.05, (v - 0.745) * 3.4);
    if (lipD < 0.125) {
      const k = Math.pow(1 - lipD / 0.125, 0.85);
      r = lerp(r, 0.62, k * 0.85); g = lerp(g, 0.36, k * 0.85); b = lerp(b, 0.35, k * 0.85);
      rough = 0.36; h += k * 0.12;
      // Mouth parting line
      if (Math.abs(u - 0.5) < 0.105 && Math.abs(v - (0.742 + Math.pow((u - 0.5) * 5, 2) * 0.015)) < 0.008) {
        r *= 0.42; g *= 0.40; b *= 0.42; h -= 0.10;
      }
    }

    // Subtle Mars grime & faint scratch across right cheek (storytelling!)
    const grime = fbm(u * 16 + 7, v * 16 + 3, 3);
    if (u > 0.58 && u < 0.80 && v > 0.56 && v < 0.72 && grime > 0.56) {
      const gk = (grime - 0.56) * 1.4;
      r = lerp(r, 0.50, gk); g = lerp(g, 0.28, gk); b = lerp(b, 0.20, gk);
    }
    return { c: [r, g, b], r: rough, m: 0, h };
  });

  // (1,0) Hair Strands (rich dark brown with fibrous sheen & normal ridges)
  A.fillTile(...ELLIE_TILES.hair, (u, v) => {
    const strand = Math.sin(u * 140 + fbm(u * 12, v * 8, 3) * 6) * 0.5 + 0.5;
    const n = fbm(u * 30, v * 10, 3);
    const k = 0.65 + 0.35 * strand;
    return { c: [0.22 * k + 0.05 * n, 0.14 * k + 0.03 * n, 0.10 * k + 0.02 * n], r: 0.58 + 0.25 * (1 - strand), m: 0, h: 0.3 + 0.55 * strand };
  });

  // (2,0) Lab Coat Upper (Woven fabric, subtle creases, creases, light wear)
  A.fillTile(...ELLIE_TILES.coat, (u, v) => {
    const weave = (Math.sin(u * 220) * Math.sin(v * 220)) * 0.03;
    const folds = fbm(u * 8, v * 5, 4);
    const grime = fbm(u * 14 + 4, v * 14 + 9, 3);
    let r = 0.85 - 0.10 * folds + weave, g = 0.83 - 0.11 * folds + weave, b = 0.79 - 0.11 * folds + weave;
    // Occasional faint blood smudge
    if (grime > 0.70) {
      const k = (grime - 0.70) * 3.0;
      r = lerp(r, 0.42, k * 0.65); g = lerp(g, 0.12, k * 0.65); b = lerp(b, 0.10, k * 0.65);
    }
    return { c: [r, g, b], r: 0.84 + 0.08 * folds, m: 0, h: 0.5 + 0.25 * folds + weave * 2 };
  });

  // (3,0) Lab Coat Tattered Hem (Heavy rusty Mars dust + dried blood splatter!)
  A.fillTile(...ELLIE_TILES.coat_hem, (u, v) => {
    const folds = fbm(u * 10, v * 7, 4);
    const spatter = fbm(u * 22 + 2, v * 22 + 5, 4);
    const dustGrad = clamp01((v - 0.25) * 1.4 + (folds - 0.4) * 0.6);
    let r = lerp(0.84, 0.56, dustGrad), g = lerp(0.82, 0.36, dustGrad), b = lerp(0.77, 0.24, dustGrad);
    let rough = 0.88;
    // Dried blood splatter (higher-contrast organic drops + smears)
    const splat1 = fbm(u * 14 + 2.3, v * 14 + 5.7, 4);
    const splat2 = fbm(u * 38 + 9.1, v * 38 + 1.4, 3);
    const bloodMask = clamp01((splat1 - 0.52) * 3.8 + (splat2 - 0.58) * 2.5) * clamp01((v - 0.12) * 2.2);
    if (bloodMask > 0.15) {
      const bk = clamp01((bloodMask - 0.15) * 1.4);
      r = lerp(r, 0.30, bk); g = lerp(g, 0.04, bk); b = lerp(b, 0.05, bk);
      rough = lerp(rough, 0.34, bk);
    }
    return { c: [r, g, b], r: rough, m: 0, h: 0.5 + 0.22 * folds };
  });

  // (0,1) Mars Thermal Under-Suit Dark (Hex/ribbed technical weave + panel seams)
  A.fillTile(...ELLIE_TILES.suit_dark, (u, v) => {
    const rib = Math.sin(v * 140) * 0.5 + 0.5;
    const n = fbm(u * 18, v * 18, 3);
    const seam = (Math.abs((u * 4) % 1 - 0.5) < 0.025 || Math.abs((v * 4) % 1 - 0.5) < 0.025) ? 0.14 : 0;
    const base = 0.20 + 0.04 * rib + 0.04 * n - seam;
    return { c: [base * 0.92, base * 1.04, base * 1.15], r: 0.62 - 0.1 * rib, m: 0.14, h: 0.5 + 0.18 * rib - seam * 2 };
  });

  // (1,1) Under-Suit Chest Panel Light Grey + Tactical Seams
  A.fillTile(...ELLIE_TILES.suit_light, (u, v) => {
    const n = fbm(u * 20, v * 20, 3);
    const seam = (Math.abs(u - 0.5) < 0.018 || Math.abs(v - 0.5) < 0.018) ? 0.18 : 0;
    const c = 0.72 - 0.08 * n - seam;
    return { c: [c, c * 0.99, c * 0.95], r: 0.66, m: 0.08, h: 0.55 - seam * 2.5 + 0.08 * n };
  });

  // (2,1) High-Tech Gunmetal Titanium Wrist Cuff (Brushed alloy + beveled panel lines + scuffs)
  A.fillTile(...ELLIE_TILES.titanium, (u, v) => {
    const brush = fbm(u * 80, v * 8, 3);
    const scratch = fbm(u * 35 + 3, v * 35 + 7, 3);
    const groove = (Math.abs((v * 3) % 1 - 0.5) > 0.45 || Math.abs((u * 4) % 1 - 0.5) > 0.46) ? 1 : 0;
    let c = 0.27 + 0.08 * brush - groove * 0.14;
    if (scratch > 0.74) c += 0.16; // metallic edge wear
    return { c: [c * 0.92, c * 1.0, c * 1.08], r: 0.28 + 0.18 * (1 - brush), m: 0.86, h: 0.6 - groove * 0.35 + 0.06 * brush };
  });

  // (3,1) CRISP HIGH-TECH OLED WRIST HUD ("HP 100" + ECG + "W 1/3")
  A.fillTile(...ELLIE_TILES.hud, (u, v) => {
    // Dark glass background with subtle scanlines and cyan border
    const scan = (Math.sin(v * 180) * 0.5 + 0.5) * 0.06;
    const border = (u < 0.06 || u > 0.94 || v < 0.05 || v > 0.95);
    const frame = (u > 0.08 && u < 0.92 && v > 0.07 && v < 0.93 && (u < 0.105 || u > 0.895 || v < 0.095 || v > 0.905));
    let c = [0.03, 0.09 + scan, 0.09 + scan];
    let e = [0.01, 0.05, 0.05];
    if (border) { c = [0.16, 0.20, 0.23]; e = [0, 0, 0]; }
    if (frame) { c = [0.22, 0.85, 0.70]; e = [0.25, 0.92, 0.74]; }
    // ECG Heartbeat waveform around v = 0.62 (clean clearance below HP 100!)
    let ecgY = 0.62;
    if (u > 0.38 && u < 0.44) ecgY -= (u - 0.38) * 1.1;
    else if (u >= 0.44 && u < 0.50) ecgY = 0.55 + (u - 0.44) * 3.2;
    else if (u >= 0.50 && u < 0.56) ecgY = 0.74 - (u - 0.50) * 4.5;
    else if (u >= 0.56 && u < 0.62) ecgY = 0.47 + (u - 0.56) * 2.5;
    if (u > 0.14 && u < 0.86 && Math.abs(v - ecgY) < 0.014) {
      c = [0.40, 1.0, 0.82]; e = [0.35, 1.0, 0.80];
    }
    // Health bar fill at v = 0.75..0.79
    if (u > 0.15 && u < 0.85 && v > 0.75 && v < 0.79) {
      c = [0.25, 0.92, 0.72]; e = [0.25, 0.95, 0.75];
    }
    return { c, r: 0.12, m: 0.2, h: border ? 0.7 : 0.45, e };
  });
  // Paint crisp glowing pixel typography onto HUD tile (u0=0.75..1.0, v0=0.25..0.50)
  const ps = Math.max(2, Math.round(size / 256));
  A.drawText(0.835, 0.278, 'HP', ps, [0.45, 1.0, 0.85], [0.40, 1.0, 0.85]);
  A.drawText(0.800, 0.318, '100', ps + 1, [0.55, 1.0, 0.90], [0.45, 1.0, 0.88]);
  A.drawText(0.805, 0.452, 'W 1/3', Math.max(2, ps - 1), [0.40, 0.98, 0.82], [0.35, 0.96, 0.80]);

  // (0,2) Bandaged Hand Gauze Wraps (Diagonal cloth strips + grime + dried blood)
  A.fillTile(...ELLIE_TILES.bandage, (u, v) => {
    const diag = ((u * 5 + v * 3) % 1);
    const stripEdge = (diag < 0.08 || diag > 0.92) ? 0.20 : 0;
    const n = fbm(u * 26, v * 26, 4);
    let r = 0.78 - 0.10 * n - stripEdge, g = 0.74 - 0.11 * n - stripEdge, b = 0.65 - 0.10 * n - stripEdge;
    if (n > 0.66) { const k = (n - 0.66) * 2.5; r = lerp(r, 0.46, k); g = lerp(g, 0.16, k); b = lerp(b, 0.13, k); }
    return { c: [r, g, b], r: 0.86, m: 0, h: 0.55 - stripEdge * 2 + 0.12 * Math.sin(diag * Math.PI) };
  });

  // (1,2) Tactical Glove & Holster Straps
  A.fillTile(...ELLIE_TILES.glove, (u, v) => {
    const grain = fbm(u * 40, v * 40, 3);
    const c = 0.30 + 0.08 * grain;
    return { c: [c * 1.02, c, c * 0.96], r: 0.74, m: 0.08, h: 0.5 + 0.12 * grain };
  });

  // (2,2) Collapsible Mars EVA Neck Ring Alloy
  A.fillTile(...ELLIE_TILES.eva, (u, v) => {
    const n = fbm(u * 24, v * 12, 3);
    const bolt = (Math.abs((u * 6) % 1 - 0.5) < 0.08 && Math.abs(v - 0.5) < 0.12) ? 0.15 : 0;
    const c = 0.46 + 0.08 * n - bolt;
    return { c: [c * 0.96, c, c * 1.04], r: 0.38, m: 0.74, h: 0.55 - bolt * 2 + 0.08 * n };
  });

  // (3,2) Chest ID Badge + Photo + Yellow Star Sticker from her 7-year-old son!
  A.fillTile(...ELLIE_TILES.badge, (u, v) => {
    let c = [0.85, 0.84, 0.80], r = 0.55, h = 0.55;
    if (v < 0.18) c = [0.18, 0.38, 0.46]; // Ares header bar
    if (u > 0.12 && u < 0.46 && v > 0.28 && v < 0.76) c = [0.42, 0.38, 0.36]; // ID portrait
    if (u > 0.54 && u < 0.88 && (Math.abs(v - 0.42) < 0.04 || Math.abs(v - 0.56) < 0.04 || Math.abs(v - 0.70) < 0.04)) c = [0.25, 0.27, 0.30];
    // Yellow Star Sticker on top-right corner!
    const su = u - 0.78, sv = v - 0.26;
    const ang = Math.atan2(sv, su);
    const rad = Math.hypot(su, sv);
    const starR = 0.12 + 0.055 * Math.cos(ang * 5);
    if (rad < starR) { c = [0.97, 0.82, 0.22]; r = 0.35; h = 0.72; }
    return { c, r, m: 0.05, h };
  });

  // (0,3) Scuffed Leather Mars Boots + Dust
  A.fillTile(...ELLIE_TILES.boot, (u, v) => {
    const n = fbm(u * 28, v * 28, 4);
    const dust = clamp01((v - 0.55) * 2.0) * 0.55;
    return { c: [lerp(0.28 + 0.06 * n, 0.55, dust), lerp(0.21 + 0.05 * n, 0.35, dust), lerp(0.16 + 0.04 * n, 0.22, dust)], r: 0.78, m: 0.05, h: 0.5 + 0.16 * n };
  });

  // (1,3) Child's Colorful Woven Thread Bracelet
  A.fillTile(...ELLIE_TILES.bracelet, (u, v) => {
    const braid = Math.floor((u * 12 + v * 6)) % 3;
    const cols = [[0.78, 0.24, 0.24], [0.88, 0.70, 0.22], [0.22, 0.65, 0.58]];
    const t = Math.sin(u * 90) * 0.15 + 0.85;
    return { c: cols[braid].map((x) => x * t), r: 0.84, m: 0, h: 0.5 + 0.25 * Math.sin(u * 90) };
  });

  // (2,3) Pale Exhausted Skin (Forearms, Neck, Knuckles with subtle veins/bruises)
  A.fillTile(...ELLIE_TILES.skin, (u, v) => {
    const n = fbm(u * 24, v * 24, 3);
    const bruise = fbm(u * 10 + 5, v * 10 + 2, 3);
    let r = 0.83 - 0.07 * n, g = 0.68 - 0.07 * n, b = 0.59 - 0.06 * n;
    if (bruise > 0.68) { r -= 0.12; g -= 0.15; b -= 0.08; }
    return { c: [r, g, b], r: 0.56, m: 0, h: 0.5 + 0.06 * n };
  });

  // (3,3) Emissive Cyan-Teal Micro-LED Strip
  A.fillTile(...ELLIE_TILES.led_teal, () => ({ c: [0.35, 1.0, 0.82], r: 0.10, m: 0.1, h: 0.7, e: [0.30, 1.0, 0.80] }));

  return A;
}

// =========================================================================
// ATLAS 2: MONSTERS (Runner S-01 / Spitter S-02 / Brute S-03) — 2x4 UV Grid
// (0,0) Cracked Basalt Chitin       (1,0) Stenciled Armor ("S-01"/"S-02"/"S-03")
// (0,1) Striated Wet Bruised Flesh  (1,1) Bone & Blood-Tipped Claws
// (0,2) Rusted Lab Metal / Collar   (1,2) Emissive Bioluminescence (Eyes / Acid Sac / Molten Cores!)
// =========================================================================
export const MONSTER_TILES = {
  chitin:  [0.0, 0.00, 0.5, 0.33],
  stencil: [0.5, 0.00, 1.0, 0.33],
  flesh:   [0.0, 0.33, 0.5, 0.66],
  claw:    [0.5, 0.33, 1.0, 0.66],
  metal:   [0.0, 0.66, 0.5, 1.00],
  glow:    [0.5, 0.66, 1.0, 1.00],
};

export function createMonsterAtlas(type, size = 1024) {
  const A = new TextureAtlas(size);
  const isSpitter = type === 'spitter';
  const isBrute = type === 'brute';
  const isRunner = type === 'runner';

  // Shared Domain-Warped Organic Cracked Basalt Chitin painter
  const paintChitin = (u, v) => {
    const wu = u + 0.09 * (fbm(u * 8 + 1.1, v * 8 + 2.3, 3) - 0.5);
    const wv = v + 0.09 * (fbm(u * 8 + 5.7, v * 8 + 3.1, 3) - 0.5);
    const vor = voronoi(wu * (isBrute ? 9 : 13), wv * (isBrute ? 9 : 13));
    const n = fbm(u * 30, v * 30, 4);
    const crack = clamp01(1 - vor.edge * 16);
    const scratch = clamp01((fbm(u * 45 + 4, v * 12 + 2, 3) - 0.62) * 3.0) * 0.24;
    const edgeWear = clamp01((vor.edge - 0.12) * 2.8) * n * 0.26 + scratch;
    let r = (isSpitter ? 0.10 : 0.09) + 0.09 * n + edgeWear - crack * 0.08;
    let g = (isSpitter ? 0.15 : 0.10) + 0.09 * n + edgeWear - crack * 0.08;
    let b = (isSpitter ? 0.11 : 0.12) + 0.09 * n + edgeWear - crack * 0.08;
    return { c: [r, g, b], r: 0.78 - edgeWear * 0.75 + crack * 0.18, m: 0.22, h: 0.62 - crack * 0.48 + 0.16 * n + scratch * 0.3 };
  };

  A.fillTile(...MONSTER_TILES.chitin, paintChitin);
  A.fillTile(...MONSTER_TILES.stencil, paintChitin);
  const code = isRunner ? 'S-01' : isSpitter ? 'S-02' : 'S-03';
  const sc = Math.max(4, Math.round(size / 100));
  A.drawText(0.62, 0.12, code, sc, [0.80, 0.78, 0.72], null, 0.86);

  // Domain-Warped Striated Wet Bruised Muscle / Sinew Flesh (Organic!)
  A.fillTile(...MONSTER_TILES.flesh, (u, v) => {
    const warp = fbm(u * 9, v * 9, 4) * 0.18;
    const fiber = Math.sin((u + warp) * 145) * 0.5 + 0.5;
    const fine = fbm(u * 32, v * 32, 3);
    const vein = clamp01(1 - voronoi((u + warp) * 7, (v + warp) * 7).edge * 22);
    const bruise = clamp01((fbm(u * 6 + 3, v * 6 + 7, 3) - 0.45) * 2.5);
    let r, g, b;
    if (isSpitter) {
      r = 0.34 + 0.14 * fiber - 0.10 * vein - 0.05 * bruise;
      g = 0.44 + 0.15 * fiber - 0.06 * vein;
      b = 0.36 + 0.12 * fiber - 0.08 * vein + 0.04 * bruise;
    } else {
      r = 0.44 + 0.20 * fiber - 0.15 * vein + 0.06 * fine - 0.08 * bruise;
      g = 0.20 + 0.11 * fiber - 0.10 * vein - 0.05 * bruise;
      b = 0.24 + 0.11 * fiber - 0.06 * vein + 0.06 * bruise;
    }
    return { c: [r, g, b], r: 0.18 + 0.14 * (1 - fiber), m: 0.03, h: 0.42 + 0.34 * fiber - 0.18 * vein + 0.08 * fine };
  });

  // Bone Claws + Wet Dried Blood Gradient toward tip (v -> 1)
  A.fillTile(...MONSTER_TILES.claw, (u, v) => {
    const ridge = Math.sin(u * 85 + fbm(u * 10, v * 10, 3) * 3) * 0.5 + 0.5;
    const n = fbm(u * 22, v * 22, 4);
    const blood = isRunner ? clamp01((v - 0.30) * 2.0 + (n - 0.5) * 0.6) : clamp01((v - 0.62) * 1.8 + (n - 0.5) * 0.4);
    const br = 0.58 + 0.14 * ridge - 0.10 * n;
    const bg = 0.52 + 0.12 * ridge - 0.10 * n;
    const bb = 0.42 + 0.10 * ridge - 0.09 * n;
    return {
      c: [lerp(br, 0.38, blood), lerp(bg, 0.04, blood), lerp(bb, 0.05, blood)],
      r: lerp(0.44, 0.14, blood),
      m: 0.06,
      h: 0.48 + 0.28 * ridge + 0.08 * n,
    };
  });

  // Lab Hardware: Hazard Stripes for Runner collar, Rich Corroded Pitted Rusted Steel for Spitter/Brute
  A.fillTile(...MONSTER_TILES.metal, (u, v) => {
    const n1 = fbm(u * 16 + 1.5, v * 16 + 2.7, 4);
    const n2 = fbm(u * 48 + 6.1, v * 48 + 0.9, 3);
    if (isRunner) {
      const stripe = ((u * 8 + v * 4) % 1) < 0.5;
      const grime = clamp01((n1 - 0.42) * 2.2);
      const base = stripe ? [0.85, 0.65, 0.15] : [0.09, 0.10, 0.12];
      return { c: base.map((x) => lerp(x, 0.20, grime * 0.65)), r: 0.55 + 0.25 * grime, m: 0.28, h: 0.5 + 0.18 * n2 };
    }
    const rust = clamp01((n1 - 0.42) * 3.4 + (n2 - 0.5) * 1.2);
    const scratch = clamp01((n2 - 0.68) * 4.0) * 0.25;
    return {
      c: [lerp(0.24 + scratch, 0.52, rust), lerp(0.24 + scratch, 0.22, rust), lerp(0.26 + scratch, 0.11, rust)],
      r: lerp(0.32, 0.86, rust),
      m: lerp(0.88, 0.25, rust),
      h: 0.58 - rust * 0.28 + 0.16 * n2,
    };
  });

  // Domain-Warped Organic Bioluminescent Emissive Tile (Bubbling Acid / Cracked Molten Core / Crimson Eyes)
  A.fillTile(...MONSTER_TILES.glow, (u, v) => {
    const wu = u + 0.11 * (fbm(u * 7 + 2, v * 7 + 4, 3) - 0.5);
    const wv = v + 0.11 * (fbm(u * 7 + 8, v * 7 + 1, 3) - 0.5);
    const vor = voronoi(wu * 9, wv * 9);
    const n = fbm(u * 22, v * 22, 4);
    if (isSpitter) {
      const cell = clamp01(1 - vor.d1 * 1.35 + 0.15 * n);
      const vein = clamp01(1 - vor.edge * 13);
      const r = lerp(0.28, 0.88, cell) * (1 - vein * 0.65);
      const g = lerp(0.72, 1.00, cell) * (1 - vein * 0.42);
      const b = lerp(0.06, 0.44, cell) * (1 - vein * 0.65);
      return { c: [r, g, b], r: 0.10, m: 0, h: 0.35 + 0.50 * cell - 0.28 * vein, e: [r * 0.95, g * 1.0, b * 0.8] };
    }
    if (isBrute) {
      const heat = clamp01(1 - vor.d1 * 1.15 + 0.28 * n);
      const crust = clamp01(1 - vor.edge * 14);
      const r = lerp(0.95, 1.0, heat) * (1 - crust * 0.55);
      const g = lerp(0.38, 0.95, heat) * (1 - crust * 0.72);
      const b = lerp(0.03, 0.68, Math.pow(heat, 2)) * (1 - crust * 0.85);
      return { c: [r, g, b], r: 0.12 + 0.48 * crust, m: 0, h: 0.42 + 0.42 * heat - 0.32 * crust, e: [r, g * 0.95, b * 0.85] };
    }
    const glow = clamp01(0.75 + 0.25 * (1 - vor.d1));
    return { c: [1.0, 0.24 * glow, 0.14 * glow], r: 0.08, m: 0, h: 0.6, e: [1.0, 0.22, 0.14] };
  });

  return A;
}
