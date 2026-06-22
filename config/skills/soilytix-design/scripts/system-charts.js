/* Soilytix field-report chart helpers — flat SVG, thin lines, no gradients.
   Palette mirrors colors_and_type.css. Each fn renders into a mount element. */
(function () {
  const C = {
    plum: "#ad5491", olive: "#9cc35a", sage: "#d2e6a6", forest: "#20401a",
    teal: "#5f9e92", red: "#c0584f", navy: "#41418a", gray: "#d2d2cb",
    charcoal: "#4a4a44", bau: "#b6b6af", emerald: "#1ab172", ink: "#173d2a",
    axis: "#6c7e72", grid: "#e8ebe0",
    seq: ["#1f3a17", "#3a5d20", "#5e8a2a", "#86b446", "#a8c96a", "#cfe3a3"],
  };
  const F = "Inter, sans-serif";
  const svg = (vb, inner) =>
    `<svg viewBox="0 0 ${vb[0]} ${vb[1]}" width="100%" preserveAspectRatio="xMidYMid meet" font-family="${F}">${inner}</svg>`;
  const txt = (x, y, s, o = {}) =>
    `<text x="${x}" y="${y}" font-size="${o.size || 13}" fill="${o.fill || C.axis}" text-anchor="${o.anchor || "start"}" font-weight="${o.weight || 400}" ${o.ls ? `letter-spacing="${o.ls}"` : ""}>${s}</text>`;
  const rrect = (x, y, w, h, r, fill, o = {}) =>
    `<rect x="${x}" y="${y}" width="${Math.max(0, w)}" height="${h}" rx="${r}" fill="${fill}" ${o.stroke ? `stroke="${o.stroke}" stroke-width="${o.sw || 1}"` : ""}/>`;

  // ---- diverging stacked bar -------------------------------------------------
  function divergingBar(el) {
    const data = [
      { c: "Rice", dsoc: -0.10, net: 0.43, ghg: 0.50 },
      { c: "Flax", dsoc: -0.14, net: 0.41, ghg: 0.57 },
      { c: "Cotton", dsoc: -0.11, net: 0.39, ghg: 0.47 },
      { c: "Canola", dsoc: -0.19, net: 0.37, ghg: 0.62 },
      { c: "Soybeans", dsoc: -0.16, net: 0.35, ghg: 0.46 },
    ];
    const W = 580, H = 360, L = 110, R = 560, T = 26, B = 296;
    const dmin = -0.3, dmax = 0.7, span = dmax - dmin;
    const x = (v) => L + ((v - dmin) / span) * (R - L);
    const rowH = (B - T) / data.length, bh = 26;
    let s = "";
    for (let t = -0.3; t <= 0.701; t += 0.1) {
      const xv = x(t), v = Math.round(t * 10) / 10;
      const zero = Math.abs(v) < 0.001;
      s += `<line x1="${xv}" y1="${T}" x2="${xv}" y2="${B}" stroke="${zero ? C.forest : C.grid}" stroke-width="${zero ? 1.5 : 1}"/>`;
      s += txt(xv, B + 22, (v).toFixed(1).replace("-", "\u2212"), { anchor: "middle", size: 12 });
    }
    data.forEach((d, i) => {
      const cy = T + i * rowH + rowH / 2, y = cy - bh / 2;
      s += rrect(x(d.dsoc), y, x(0) - x(d.dsoc), bh, 3, C.plum);
      s += rrect(x(0), y, x(d.net) - x(0), bh, 0, C.olive);
      s += rrect(x(d.net), y, x(d.ghg) - x(d.net), bh, 3, C.sage);
      s += `<rect x="${x(0)}" y="${y}" width="${x(d.ghg) - x(0)}" height="${bh}" rx="3" fill="none"/>`;
      s += txt(L - 14, cy + 5, d.c, { anchor: "end", fill: C.ink, weight: 600, size: 15 });
    });
    // legend
    const lg = [["Field dSOC EF", C.plum], ["Field net EF", C.olive], ["Field GHG EF", C.sage]];
    let lx = L; lg.forEach(([t, col]) => {
      s += `<circle cx="${lx + 6}" cy="${B + 48}" r="6" fill="${col}"/>`;
      s += txt(lx + 18, B + 52, t, { fill: C.ink, size: 13 });
      lx += 28 + t.length * 7.7;
    });
    el.innerHTML = svg([W, H], s);
  }

  // ---- donut -----------------------------------------------------------------
  function polar(cx, cy, r, a) { const t = (a - 90) * Math.PI / 180; return [cx + r * Math.cos(t), cy + r * Math.sin(t)]; }
  function arc(cx, cy, ro, ri, a0, a1) {
    const [x0, y0] = polar(cx, cy, ro, a1), [x1, y1] = polar(cx, cy, ro, a0);
    const [x2, y2] = polar(cx, cy, ri, a0), [x3, y3] = polar(cx, cy, ri, a1);
    const big = a1 - a0 > 180 ? 1 : 0;
    return `M${x0} ${y0}A${ro} ${ro} 0 ${big} 0 ${x1} ${y1}L${x2} ${y2}A${ri} ${ri} 0 ${big} 1 ${x3} ${y3}Z`;
  }
  function donut(el) {
    const segs = [
      { l: "On-field", v: 38, c: C.seq[0] },
      { l: "Fuel & energy", v: 14, c: C.seq[1] },
      { l: "Machinery", v: 11, c: C.seq[2] },
      { l: "Sequestration", v: 9, c: C.seq[3] },
      { l: "Plant protection", v: 8, c: C.seq[4] },
      { l: "Seed production", v: 8, c: C.seq[5] },
      { l: "Fertilizer", v: 12, c: C.olive },
    ];
    const W = 520, H = 320, cx = 170, cy = 160, ro = 120, ri = 78;
    const total = segs.reduce((a, b) => a + b.v, 0);
    let a = 0, s = "";
    segs.forEach((g) => {
      const a1 = a + (g.v / total) * 360;
      s += `<path d="${arc(cx, cy, ro, ri, a, a1)}" fill="${g.c}"/>`;
      a = a1;
    });
    // inner teal sequestration sub-arc
    s += `<path d="${arc(cx, cy, ri - 6, ri - 20, 230, 320)}" fill="${C.teal}"/>`;
    s += txt(cx, cy - 2, "Cradle-to-gate", { anchor: "middle", fill: C.ink, weight: 600, size: 14 });
    s += txt(cx, cy + 16, "by stage", { anchor: "middle", fill: C.axis, size: 12 });
    // legend at right
    let ly = 40;
    segs.forEach((g) => {
      s += rrect(330, ly - 10, 13, 13, 3, g.c);
      s += txt(352, ly + 1, `${g.l}`, { fill: C.ink, size: 13 });
      s += txt(W - 4, ly + 1, `${g.v}%`, { fill: C.axis, anchor: "end", size: 12.5, weight: 500 });
      ly += 26;
    });
    el.innerHTML = svg([W, H], s);
  }

  // ---- projection line -------------------------------------------------------
  function lineProjection(el) {
    const years = [2021, 2022, 2023, 2024, 2025, 2026, 2027, 2028, 2029, 2030];
    const hist = [75, 92, 81, 137];
    const bau = [137, 142, 146, 149, 152, 155, 157];
    const plan = [137, 110, 86, 66, 50, 38, 30];
    const W = 620, H = 380, L = 64, R = 600, T = 24, B = 320;
    const ymax = 200;
    const x = (i) => L + (i / (years.length - 1)) * (R - L);
    const y = (v) => B - (v / ymax) * (B - T);
    let s = "";
    for (let v = 0; v <= 200; v += 20) {
      s += `<line x1="${L}" y1="${y(v)}" x2="${R}" y2="${y(v)}" stroke="${C.grid}" stroke-width="1"/>`;
      s += txt(L - 10, y(v) + 4, v + "K", { anchor: "end", size: 11.5 });
    }
    // historical band
    s += `<rect x="${x(0)}" y="${T}" width="${x(3) - x(0)}" height="${B - T}" fill="#f0f3e8"/>`;
    years.forEach((yr, i) => s += txt(x(i), B + 22, yr, { anchor: "middle", size: 11.5 }));
    const path = (vals, off) => "M" + vals.map((v, i) => `${x(i + off)} ${y(v)}`).join("L");
    s += `<path d="${path(hist, 0)}" fill="none" stroke="${C.charcoal}" stroke-width="2.5"/>`;
    s += `<path d="${path(bau, 3)}" fill="none" stroke="${C.bau}" stroke-width="2.5" stroke-dasharray="2 6" stroke-linecap="round"/>`;
    s += `<path d="${path(plan, 3)}" fill="none" stroke="${C.olive}" stroke-width="2.5" stroke-dasharray="2 6" stroke-linecap="round"/>`;
    s += `<circle cx="${x(3)}" cy="${y(137)}" r="6" fill="${C.charcoal}"/>`;
    s += `<circle cx="${x(9)}" cy="${y(bau[6])}" r="7" fill="${C.bau}"/>`;
    s += `<circle cx="${x(9)}" cy="${y(plan[6])}" r="7" fill="${C.olive}"/>`;
    const lg = [["Historical", C.charcoal], ["BAU", C.bau], ["Plan", C.olive]];
    let lx = L + 90; lg.forEach(([t, col]) => {
      s += `<circle cx="${lx}" cy="${B + 46}" r="6" fill="${col}"/>`;
      s += txt(lx + 12, B + 50, t, { fill: C.ink, size: 13 });
      lx += 34 + t.length * 7.5;
    });
    s += txt(18, (T + B) / 2, "MtCO2e", { anchor: "middle", size: 12, fill: C.axis }).replace("<text", `<text transform="rotate(-90 18 ${(T + B) / 2})"`);
    el.innerHTML = svg([W, H], s);
  }

  // ---- stacked horizontal bar ------------------------------------------------
  function stackedBar(el) {
    const rows = [
      { y: 2021, v: [1.2, 1.6, 2.4, 2.0] },
      { y: 2022, v: [1.6, 1.5, 2.0, 1.9] },
      { y: 2023, v: [1.0, 1.7, 2.2, 2.4] },
      { y: 2024, v: [0.6, 1.6, 2.8, 2.6] },
    ];
    const cols = [C.red, C.sage, C.olive, C.forest];
    const labels = ["None", "Low", "Medium", "High"];
    const W = 600, H = 300, L = 60, R = 580, T = 20, B = 230, xmax = 8;
    const x = (v) => L + (v / xmax) * (R - L);
    let s = "";
    for (let t = 0; t <= 8; t += 2) {
      s += `<line x1="${x(t)}" y1="${T}" x2="${x(t)}" y2="${B}" stroke="${C.grid}" stroke-width="1"/>`;
      s += txt(x(t), B + 22, t + "M ac", { anchor: "middle", size: 11.5 });
    }
    const rowH = (B - T) / rows.length, bh = 26;
    rows.forEach((r, i) => {
      const cy = T + i * rowH + rowH / 2, yy = cy - bh / 2;
      let acc = 0;
      r.v.forEach((v, k) => {
        s += rrect(x(acc), yy, x(acc + v) - x(acc), bh, k === 0 ? 3 : 0, cols[k]);
        acc += v;
      });
      s += txt(L - 12, cy + 5, r.y, { anchor: "end", fill: C.ink, weight: 600, size: 14 });
    });
    let lx = L; labels.forEach((t, k) => {
      s += `<circle cx="${lx + 6}" cy="${B + 46}" r="6" fill="${cols[k]}"/>`;
      s += txt(lx + 18, B + 50, t, { fill: C.ink, size: 13 });
      lx += 30 + t.length * 8;
    });
    el.innerHTML = svg([W, H], s);
  }

  // ---- horizontal bars (commodity) -------------------------------------------
  function hbar(el, opts) {
    const o = opts || {};
    const data = o.data || [
      { l: "Corn", v: 86 }, { l: "Soybean", v: 53 }, { l: "Oats", v: 31 }, { l: "Barley", v: 45 },
    ];
    const xmax = o.xmax || 100, unit = o.unit || "K", hi = o.highlight;
    const color = o.color || C.teal;
    const W = 600, H = 60 + data.length * 46, L = 96, R = 580, T = 16;
    const B = H - 40, x = (v) => L + (v / xmax) * (R - L);
    let s = "";
    for (let t = 0; t <= xmax; t += xmax / 5) {
      s += `<line x1="${x(t)}" y1="${T}" x2="${x(t)}" y2="${B}" stroke="${C.grid}" stroke-width="1"/>`;
      s += txt(x(t), B + 22, Math.round(t) + unit, { anchor: "middle", size: 11.5 });
    }
    const rowH = (B - T) / data.length, bh = 22;
    data.forEach((d, i) => {
      const cy = T + i * rowH + rowH / 2, yy = cy - bh / 2;
      s += rrect(x(0), yy, x(d.v) - x(0), bh, 4, hi === i ? C.navy : color);
      s += txt(L - 12, cy + 5, d.l, { anchor: "end", fill: C.ink, weight: 600, size: 14 });
    });
    el.innerHTML = svg([W, H], s);
  }

  window.SoilCharts = { divergingBar, donut, lineProjection, stackedBar, hbar, palette: C };
})();
