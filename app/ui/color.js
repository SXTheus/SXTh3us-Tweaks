'use strict';
// Contas de cor (contraste WCAG) e desenho dos papeis de parede.

const Color = {
  rgb: (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16)),
  hex: (c) => `#${c.map((v) => Math.max(0, Math.min(255, Math.round(v))).toString(16).padStart(2, '0')).join('')}`,
  mix: (a, b, p) => a.map((v, i) => v + (b[i] - v) * p),
  lum(c) {
    const [r, g, b] = c.map((v) => { const s = v / 255; return s <= 0.04045 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4; });
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  },
  contrast(a, b) {
    const [x, y] = [Color.lum(a), Color.lum(b)].sort((m, n) => n - m);
    return (x + 0.05) / (y + 0.05);
  },
  // clareia ou escurece ate ficar legivel sobre os fundos dados
  readable(c, grounds, min) {
    const to = Color.lum(grounds[0]) > 0.4 ? [0, 0, 0] : [255, 255, 255];
    for (let p = 0; p <= 1; p += 0.04) {
      const m = Color.mix(c, to, p);
      if (grounds.every((g) => Color.contrast(m, g) >= min)) return m;
    }
    return to;
  },
  // texto branco quando da para ler (4,5:1); senao o que contrastar mais
  over(c) {
    const white = Color.contrast(c, [255, 255, 255]), dark = Color.contrast(c, [13, 20, 36]);
    return white >= 4.5 || white > dark ? [255, 255, 255] : [13, 20, 36];
  },
  hsv([r, g, b]) {
    const max = Math.max(r, g, b), d = max - Math.min(r, g, b);
    let h = 0;
    if (d) h = max === r ? ((g - b) / d + 6) % 6 : max === g ? (b - r) / d + 2 : (r - g) / d + 4;
    return [h * 60, max ? d / max : 0, max / 255];
  },
  fromHsv(h, s, v) {
    const f = (n) => { const k = (n + h / 60) % 6; return 255 * (v - v * s * Math.max(0, Math.min(k, 4 - k, 1))); };
    return [f(5), f(3), f(1)];
  },
};

// numeros sempre iguais, para a previa e o papel de parede final sairem identicos
function seeded(seed) {
  let a = seed;
  return () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function drawWallpaper(canvas, style, hex) {
  const W = canvas.width, H = canvas.height, k = H / 2160;
  const g = canvas.getContext('2d');
  const [hue, sat] = Color.hsv(Color.rgb(hex));
  const soft = Math.min(1, sat * 1.6); // cor quase cinza gera papel de parede quase cinza
  const tone = (s, v, turn = 0) => Color.fromHsv((hue + turn) % 360, s * soft, v);
  const glow = tone(0.62, 0.78), core = tone(0.3, 0.96), line = tone(0.52, 0.84), glow2 = tone(0.55, 0.82, 38);
  const rgba = (c, a) => `rgba(${c.map(Math.round).join(',')},${a})`;
  const gray = [200, 206, 214];
  const px = (v) => Math.max(0.6, v * k);
  const at = { Waves: [0.5, 1, 1.15, 0], Hex: [0.76, 0.3, 0.95, 0.08], Minimal: [0.68, 0.58, 1.1, 0], Rings: [0.72, 0.62, 0.95, 0.06], Aurora: [0, 0, 0, 0] }[style];

  // fundo ponto a ponto, com um ruido leve para nao aparecer faixa no escuro
  const img = g.createImageData(W, H), d = img.data, rnd = seeded(2112);
  const ca = Math.cos(0.611), sa = Math.sin(0.611), span = W * ca + H * sa;
  const gx = W * at[0], gy = H * at[1], gr2 = (H * at[2]) ** 2 || 1, cr2 = (H * at[3]) ** 2;
  const waveA = [], waveB = [];
  for (let x = 0; x < W; x++) {
    const f = (x / W) * Math.PI;
    waveA.push([H * (0.6 + 0.08 * Math.sin(f * 1.8 + 0.6)), Math.max(0, 0.3 + 0.16 * Math.sin(f * 1.3 + 1.1))]);
    waveB.push([H * (0.5 + 0.06 * Math.sin(f * 2.6 + 2.2)), Math.max(0, 0.16 + 0.08 * Math.sin(f * 2 + 0.3))]);
  }
  for (let y = 0, i = 0; y < H; y++) {
    for (let x = 0; x < W; x++, i += 4) {
      const t = (x * ca + y * sa) / span;
      let r = 17 - 12 * t, gg = 19 - 12 * t, b = 24 - 15 * t;
      const add = (c, f) => { r += (c[0] - r) * f; gg += (c[1] - gg) * f; b += (c[2] - b) * f; };
      if (style === 'Aurora') {
        add(glow, waveA[x][1] * Math.exp(-(((y - waveA[x][0]) / (H * 0.11)) ** 2)));
        add(glow2, waveB[x][1] * Math.exp(-(((y - waveB[x][0]) / (H * 0.05)) ** 2)));
      } else {
        const q = (x - gx) ** 2 + (y - gy) ** 2;
        add(glow, 0.34 * Math.exp((-2.6 * q) / gr2));
        if (cr2) add(core, 0.5 * Math.exp((-2.4 * q) / cr2));
      }
      const v = Math.min(1, Math.max(0, (Math.hypot((x - W / 2) / (W * 0.75), (y - H / 2) / (H * 0.75)) - 0.45) / 0.7));
      const m = 1 - 0.6 * v * v * (3 - 2 * v), n = rnd() - rnd();
      d[i] = r * m + n + 0.5; d[i + 1] = gg * m + n + 0.5; d[i + 2] = b * m + n + 0.5; d[i + 3] = 255;
    }
  }
  g.putImageData(img, 0, 0);

  const r2 = seeded(7);
  g.lineCap = 'round';
  const stroke = (color, width) => { g.strokeStyle = color; g.lineWidth = px(width); g.stroke(); };
  if (style === 'Waves') {
    for (let i = 0; i < 16; i++) {
      const base = H * (0.5 + i * 0.022), amp = H * 0.07 * (1 - i / 22), ph = i * 0.42;
      g.beginPath();
      for (let s = 0; s <= 160; s++) {
        const f = (s / 160) * Math.PI;
        g.lineTo((W * s) / 160, base + amp * Math.sin(f * 2.2 + ph) + amp * 0.35 * Math.sin(f * 5.1 + ph * 1.7));
      }
      if (i % 5 === 2) stroke(rgba(line, 0.47), 2.6); else stroke(rgba(gray, (8 + i) / 255), 1.6);
    }
  } else if (style === 'Hex') {
    const R = H * 0.058, dx = R * 1.5, dy = R * Math.sqrt(3);
    for (let c = -1; c * dx < W + R; c++) {
      for (let l = -1; l * dy < H + R; l++) {
        const cx = c * dx, cy = l * dy + (c % 2 ? dy / 2 : 0), q = Math.hypot(cx - gx, cy - gy) / H, a = 0.14 * Math.exp(-q * q * 2.4);
        const hot = r2() < 0.07 && q < 0.55;
        if (a < 0.005) continue;
        g.beginPath();
        for (let j = 0; j < 6; j++) g.lineTo(cx + R * 0.94 * Math.cos((Math.PI / 3) * j), cy + R * 0.94 * Math.sin((Math.PI / 3) * j));
        g.closePath();
        if (hot) { g.fillStyle = rgba(glow, 0.1); g.fill(); stroke(rgba(line, 0.59), 2.2); } else stroke(rgba(gray, a), 1.4);
      }
    }
  } else if (style === 'Aurora') {
    for (let i = 0; i < 140; i++) {
      g.fillStyle = rgba(gray, 0.1 + r2() * 0.27);
      g.beginPath(); g.arc(r2() * W, r2() * H * 0.45, px(0.6 + r2() * 1.1), 0, 7); g.fill();
    }
  } else if (style === 'Minimal') {
    const R = H * 0.36;
    g.beginPath(); g.arc(gx, gy, R, 0, 7); stroke(rgba(gray, 0.06), 1.6);
    g.beginPath(); g.arc(gx, gy, R, 3.49, 4.71); stroke(rgba(line, 0.59), 3);
  } else {
    for (let i = 0; i < 18; i++) { g.beginPath(); g.arc(gx, gy, H * 0.14 * 1.155 ** i, 0, 7); stroke(rgba(gray, Math.max(4, 22 - i) / 255), 1.8); }
    for (const i of [2, 4, 7, 11]) {
      const s = Math.PI * (1 + r2() * 0.8), e = s + 0.66 + r2();
      g.beginPath(); g.arc(gx, gy, H * 0.14 * 1.155 ** i, s, e); stroke(rgba(glow, 0.07), 14); stroke(rgba(line, 0.59), 3);
    }
    g.fillStyle = rgba(core, 0.9); g.beginPath(); g.arc(gx, gy, px(6), 0, 7); g.fill();
  }
}
