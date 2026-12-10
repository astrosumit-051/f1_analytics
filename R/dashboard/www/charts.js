// charts.js: the dashboard's charts, drawn as SVG in the browser (issue #79).
// The server sends a spec as JSON in a div's data-spec; these functions draw it.
// Style after financial apps: one thin line, a soft gradient below it, the axis on
// the right in mono, dashed reference lines labelled at the right edge, hover crosshair.
(function () {
  "use strict";
  const NS = "http://www.w3.org/2000/svg";
  const css = v => getComputedStyle(document.documentElement).getPropertyValue(v).trim();
  const el = (tag, attrs, parent, text) => {
    const e = document.createElementNS(NS, tag);
    for (const k in attrs) e.setAttribute(k, attrs[k]);
    if (text != null) e.textContent = text;
    if (parent) parent.appendChild(e);
    return e;
  };
  const pct = p => Math.round(p * 100) + "%";
  let uid = 0;

  function gradient(svg, color, top) {
    const id = "g" + (++uid);
    const g = el("linearGradient", { id, x1: 0, x2: 0, y1: 0, y2: 1 }, el("defs", {}, svg));
    el("stop", { offset: "0%", "stop-color": color, "stop-opacity": top }, g);
    el("stop", { offset: "100%", "stop-color": color, "stop-opacity": 0 }, g);
    return `url(#${id})`;
  }

  // The chance across gaps. spec: {series:[{x,p,lo,hi,color,bold,label}], typical:{x,p}|null,
  // point:{x,p}, refs:[{v,label}], xmax}
  function curve(host, spec) {
    host.innerHTML = "";
    const W = host.clientWidth, H = host.clientHeight || 340;
    if (!W) return;
    const svg = el("svg", { width: W, height: H }, host);
    const m = { l: 6, r: 52, t: 14, b: 28 };
    const X = x => m.l + (W - m.l - m.r) * x / spec.xmax;
    const Y = v => m.t + (H - m.t - m.b) * (1 - v);
    const ink = css("--ink"), faint = css("--faint"), line = css("--line");
    [0, 0.25, 0.5, 0.75, 1].forEach(v => {
      el("line", { x1: m.l, x2: W - m.r, y1: Y(v), y2: Y(v), stroke: line, "stroke-width": 1, "stroke-dasharray": v === 0 ? "" : "1 4" }, svg);
      el("text", { x: W - m.r + 10, y: Y(v) + 4, class: "ax" }, svg, pct(v));
    });
    for (let x = 0; x <= spec.xmax; x++) el("text", { x: X(x), y: H - 8, class: "ax", "text-anchor": "middle" }, svg, x + " s");
    (spec.refs || []).forEach(r => {
      el("line", { x1: m.l, x2: W - m.r, y1: Y(r.v), y2: Y(r.v), stroke: faint, "stroke-dasharray": "4 4" }, svg);
      el("text", { x: m.l + 2, y: Y(r.v) - 6, class: "ax ref" }, svg, r.label);
    });
    const path = (xs, ys) => xs.map((x, i) => (i ? "L" : "M") + X(x).toFixed(1) + "," + Y(ys[i]).toFixed(1)).join("");
    const sel = spec.series.find(s => s.bold) || spec.series[0];
    // likely range, then the soft area under the chosen line
    el("path", { d: path(sel.x, sel.hi) + sel.x.slice().reverse().map((x, i, a) => "L" + X(x).toFixed(1) + "," + Y(sel.lo[sel.lo.length - 1 - i]).toFixed(1)).join("") + "Z",
                 fill: sel.color, "fill-opacity": 0.06 }, svg);
    el("path", { d: path(sel.x, sel.p) + `L${X(sel.x[sel.x.length - 1])},${Y(0)}L${X(sel.x[0])},${Y(0)}Z`, fill: gradient(svg, sel.color, 0.07) }, svg);
    spec.series.filter(s => !s.bold).forEach(s =>
      el("path", { d: path(s.x, s.p), fill: "none", stroke: s.color, "stroke-width": 1.4, "stroke-dasharray": "5 4", opacity: 0.9 }, svg));
    if (spec.typical) el("path", { d: path(spec.typical.x, spec.typical.p), fill: "none", stroke: faint, "stroke-width": 1.4, "stroke-dasharray": "2 3" }, svg);
    el("path", { d: path(sel.x, sel.p), fill: "none", stroke: sel.color, "stroke-width": 2.2, "stroke-linejoin": "round" }, svg);
    // legend, top left, as quiet text
    const leg = el("g", {}, svg); let lx = m.l + 2;
    spec.series.concat(spec.typical ? [{ label: "Typical pit cycle", color: faint, typical: true }] : []).forEach(s => {
      el("line", { x1: lx, x2: lx + 16, y1: m.t - 2, y2: m.t - 2, stroke: s.color, "stroke-width": s.bold ? 2.2 : 1.4, "stroke-dasharray": s.bold ? "" : (s.typical ? "2 3" : "5 4") }, leg);
      const t = el("text", { x: lx + 22, y: m.t + 2, class: "ax leg" }, leg, s.label);
      lx += 22 + t.getComputedTextLength() + 18;
    });
    // the chosen point
    const pt = spec.point;
    el("line", { x1: X(pt.x), x2: X(pt.x), y1: Y(pt.p), y2: Y(0), stroke: ink, "stroke-width": 1, "stroke-dasharray": "2 3", opacity: 0.5 }, svg);
    el("circle", { cx: X(pt.x), cy: Y(pt.p), r: 9, fill: sel.color, "fill-opacity": 0.15 }, svg);
    el("circle", { cx: X(pt.x), cy: Y(pt.p), r: 4.5, fill: sel.color, stroke: css("--bg"), "stroke-width": 2 }, svg);
    // hover: crosshair and value
    const cross = el("line", { y1: m.t, y2: Y(0), stroke: ink, "stroke-width": 1, opacity: 0 }, svg);
    const dot = el("circle", { r: 4, fill: sel.color, opacity: 0 }, svg);
    const tip = el("text", { class: "ax tipv", opacity: 0 }, svg);
    const hit = el("rect", { x: m.l, y: m.t, width: W - m.l - m.r, height: H - m.t - m.b, fill: "transparent" }, svg);
    hit.addEventListener("mousemove", ev => {
      const r = svg.getBoundingClientRect(), gx = (ev.clientX - r.left - m.l) / (W - m.l - m.r) * spec.xmax;
      let i = 0, best = Infinity;
      sel.x.forEach((x, j) => { const d = Math.abs(x - gx); if (d < best) { best = d; i = j; } });
      if (best > 0.15) { cross.setAttribute("opacity", 0); dot.setAttribute("opacity", 0); tip.setAttribute("opacity", 0); return; }
      const cx = X(sel.x[i]), cy = Y(sel.p[i]);
      cross.setAttribute("x1", cx); cross.setAttribute("x2", cx); cross.setAttribute("opacity", 0.25);
      dot.setAttribute("cx", cx); dot.setAttribute("cy", cy); dot.setAttribute("opacity", 1);
      tip.textContent = `${sel.x[i].toFixed(1)} s  ·  ${pct(sel.p[i])}`;
      tip.setAttribute("x", Math.min(cx + 8, W - m.r - 90)); tip.setAttribute("y", Math.max(cy - 12, m.t + 12)); tip.setAttribute("opacity", 1);
    });
    hit.addEventListener("mouseleave", () => { cross.setAttribute("opacity", 0); dot.setAttribute("opacity", 0); tip.setAttribute("opacity", 0); });
  }

  // Predicted against happened, by group: paired bars, like estimate-vs-actual charts.
  // spec: {groups:[{label, pred, obs, n}], ymax}
  function bars(host, spec) {
    host.innerHTML = "";
    const W = host.clientWidth, H = host.clientHeight || 320;
    if (!W) return;
    const svg = el("svg", { width: W, height: H }, host);
    const m = { l: 6, r: 46, t: 34, b: 46 };
    const ymax = spec.ymax, Y = v => m.t + (H - m.t - m.b) * (1 - v / ymax);
    const line = css("--line");
    for (let v = 0; v <= ymax + 1e-9; v += 0.25) {
      el("line", { x1: m.l, x2: W - m.r, y1: Y(v), y2: Y(v), stroke: line, "stroke-dasharray": v === 0 ? "" : "1 4" }, svg);
      el("text", { x: W - m.r + 10, y: Y(v) + 4, class: "ax" }, svg, pct(v));
    }
    const leg = el("g", {}, svg);
    el("rect", { x: m.l + 2, y: 6, width: 10, height: 10, rx: 2, fill: css("--est") }, leg);
    el("text", { x: m.l + 18, y: 15, class: "ax leg" }, leg, "Predicted");
    el("rect", { x: m.l + 96, y: 6, width: 10, height: 10, rx: 2, fill: css("--ink") }, leg);
    el("text", { x: m.l + 112, y: 15, class: "ax leg" }, leg, "Happened");
    const n = spec.groups.length, slot = (W - m.l - m.r) / n, bw = Math.min(34, slot * 0.28);
    spec.groups.forEach((g, i) => {
      const cx = m.l + slot * (i + 0.5);
      const bar = (x, v, fill) => el("rect", { x, y: Y(Math.min(v, ymax)), width: bw, height: Y(0) - Y(Math.min(v, ymax)), rx: 3, fill }, svg);
      bar(cx - bw - 2, g.pred, css("--est")); bar(cx + 2, g.obs, css("--ink"));
      el("text", { x: cx - bw / 2 - 2, y: Y(Math.min(g.pred, ymax)) - 6, class: "ax val", "text-anchor": "middle" }, svg, pct(g.pred));
      el("text", { x: cx + bw / 2 + 2, y: Y(Math.min(g.obs, ymax)) - 6, class: "ax val strong", "text-anchor": "middle" }, svg, pct(g.obs));
      el("text", { x: cx, y: H - 24, class: "ax", "text-anchor": "middle" }, svg, g.label);
      el("text", { x: cx, y: H - 8, class: "ax dim", "text-anchor": "middle" }, svg, g.n + (g.n === 1 ? " pair" : " pairs"));
    });
  }

  const DRAW = { curve, bars };
  function drawAll() {
    document.querySelectorAll(".fchart[data-spec]").forEach(h => {
      if (!h.offsetParent) return;
      try { DRAW[h.dataset.kind](h, JSON.parse(h.dataset.spec)); } catch (e) { console.error(e); }
    });
  }
  window.undercutCharts = { drawAll };
  $(document).on("shiny:value", () => setTimeout(drawAll, 0));
  $(document).on("shown.bs.tab", () => setTimeout(drawAll, 0));
  window.addEventListener("resize", drawAll);
})();
