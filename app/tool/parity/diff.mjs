#!/usr/bin/env node
/**
 * Screen parity diff: compares parity/web/*.png (Playwright, the web app) with parity/app/*.png
 * (integration_test/parity_test.dart, this app) name by name, writes parity/diff/*.png and
 * parity/report.html (web | app | diff, worst first) and parity/report.json.
 *
 *   node tool/parity/diff.mjs [parity dir]     (default: app/parity)
 *
 * pixelmatch threshold 0.1. A screen passes under 0.5 % mismatch on desktop and tablet, 1 % on
 * phones. parity/masks.json blanks regions in both pictures first (clocks, video frames, the
 * version); see README.md. Exits 0 even when screens fail: the report is the result.
 */
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs"
import { dirname, join, resolve } from "node:path"
import { fileURLToPath } from "node:url"
import pixelmatch from "pixelmatch"
import { PNG } from "pngjs"

const HERE = dirname(fileURLToPath(import.meta.url))
const DIR = resolve(process.argv[2] ?? join(HERE, "../../parity"))
const WEB = join(DIR, "web")
const APP = join(DIR, "app")
const DIFF = join(DIR, "diff")
const THRESHOLD = 0.1
const PASS_DESKTOP = 0.5
const PASS_PHONE = 1

const readJson = (file, fallback) => (existsSync(file) ? JSON.parse(readFileSync(file, "utf8")) : fallback)
const spec = readJson(join(DIR, "routes.json"), { viewports: [] })
const masks = readJson(join(DIR, "masks.json"), { masks: [] }).masks ?? []
const viewports = Object.fromEntries((spec.viewports ?? []).map((v) => [v.name, v]))
const skipped = { web: readJson(join(WEB, "_skipped.json"), []), app: readJson(join(APP, "_skipped.json"), []) }

const NAME = /^(.+)-(\d+x\d+)-(light|dark)\.png$/
const pngs = (dir) => (existsSync(dir) ? readdirSync(dir).filter((f) => NAME.test(f)) : [])
const parse = (file) => {
  const [, route, viewport, theme] = file.match(NAME)
  const vp = viewports[viewport]
  const width = Number(viewport.split("x")[0])
  return { file, route, viewport, theme, dpr: vp?.dpr ?? 1, phone: vp?.phone ?? width < 768 }
}
const matches = (rule, value) => rule == null || rule === "*" || (Array.isArray(rule) ? rule.includes(value) : rule === value)
const reasonOf = (side, s) =>
  skipped[side].find((r) => r.route === s.route && r.viewport === s.viewport && r.theme === s.theme && !r.shot)?.reason ??
  skipped[side].find((r) => r.route === s.route && r.viewport === s.viewport && r.theme === s.theme)?.reason

/** The picture on a canvas of the given size; what it does not cover is painted [r,g,b]. */
function onCanvas(png, width, height, fill) {
  if (png.width === width && png.height === height) return png
  const out = new PNG({ width, height })
  for (let i = 0; i < out.data.length; i += 4) out.data.set([...fill, 255], i)
  PNG.bitblt(png, out, 0, 0, Math.min(png.width, width), Math.min(png.height, height), 0, 0)
  return out
}

/** Blanks the masks of this screen in both pictures; returns the number of pixels blanked. */
function applyMasks(s, images, width, height) {
  const hidden = new Uint8Array(width * height)
  for (const m of masks) {
    if (!matches(m.route, s.route) || !matches(m.viewport, s.viewport) || !matches(m.theme, s.theme)) continue
    // CSS pixels; a negative x / y counts from the right / bottom edge.
    let [x, y, w, h] = m.rect.map((n) => Math.round(n * s.dpr))
    if (x < 0) x += width
    if (y < 0) y += height
    for (let row = Math.max(0, y); row < Math.min(height, y + h); row++) {
      for (let col = Math.max(0, x); col < Math.min(width, x + w); col++) hidden[row * width + col] = 1
    }
  }
  let count = 0
  for (let p = 0; p < hidden.length; p++) {
    if (!hidden[p]) continue
    count++
    for (const img of images) img.data.set([128, 128, 128, 255], p * 4)
  }
  return count
}

mkdirSync(DIFF, { recursive: true })
const webFiles = new Set(pngs(WEB))
const appFiles = new Set(pngs(APP))
const compared = []
const missing = []

for (const file of [...new Set([...webFiles, ...appFiles])].sort()) {
  const s = parse(file)
  if (!webFiles.has(file) || !appFiles.has(file)) {
    const side = webFiles.has(file) ? "app" : "web"
    missing.push({ ...s, missing: side, reason: reasonOf(side, s) ?? "not shot" })
    continue
  }
  const web = PNG.sync.read(readFileSync(join(WEB, file)))
  const app = PNG.sync.read(readFileSync(join(APP, file)))
  const width = Math.max(web.width, app.width)
  const height = Math.max(web.height, app.height)
  // Different sizes: the uncovered part counts as different (magenta on the web, green in the app).
  const a = onCanvas(web, width, height, [255, 0, 255])
  const b = onCanvas(app, width, height, [0, 255, 0])
  const masked = applyMasks(s, [a, b], width, height)
  const diff = new PNG({ width, height })
  const different = pixelmatch(a.data, b.data, diff.data, width, height, { threshold: THRESHOLD, alpha: 0.15 })
  writeFileSync(join(DIFF, file), PNG.sync.write(diff))
  const mismatch = (different / Math.max(1, width * height - masked)) * 100
  const limit = s.phone ? PASS_PHONE : PASS_DESKTOP
  compared.push({
    ...s,
    mismatch: Number(mismatch.toFixed(3)),
    limit,
    pass: mismatch < limit,
    sizes: web.width === app.width && web.height === app.height ? null : `web ${web.width}×${web.height}, app ${app.width}×${app.height}`,
    note: skipped.app.find((r) => r.route === s.route && r.viewport === s.viewport && r.theme === s.theme && r.shot)?.reason ?? null,
  })
}

compared.sort((x, y) => y.mismatch - x.mismatch)
const passed = compared.filter((c) => c.pass).length
writeFileSync(join(DIR, "report.json"), JSON.stringify({ generated: new Date().toISOString(), passed, compared, missing }, null, 2))

const esc = (s) => String(s ?? "").replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c])
const row = (c) => `
<section class="shot ${c.pass ? "pass" : "fail"}" data-theme="${c.theme}" data-viewport="${c.viewport}">
  <header>
    <span class="badge">${c.pass ? "pass" : "fail"}</span>
    <strong>${esc(c.route)}</strong> <span class="dim">${c.viewport} · ${c.theme}</span>
    <span class="pct">${c.mismatch.toFixed(2)} %</span> <span class="dim">limit ${c.limit} %</span>
    ${c.sizes ? `<span class="warn">size differs: ${esc(c.sizes)}</span>` : ""}
    ${c.note ? `<span class="warn">${esc(c.note)}</span>` : ""}
  </header>
  <div class="trio">
    <figure><figcaption>web</figcaption><a href="web/${c.file}"><img loading="lazy" src="web/${c.file}" alt="web ${esc(c.file)}"></a></figure>
    <figure><figcaption>app</figcaption><a href="app/${c.file}"><img loading="lazy" src="app/${c.file}" alt="app ${esc(c.file)}"></a></figure>
    <figure><figcaption>diff</figcaption><a href="diff/${c.file}"><img loading="lazy" src="diff/${c.file}" alt="diff ${esc(c.file)}"></a></figure>
  </div>
</section>`

const html = `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Screen parity</title>
<style>
:root { --bg: #f5f5f7; --card: #fff; --fg: #1d1d1f; --dim: #6e6e73; --line: #d2d2d7; --pass: #1a7f37; --fail: #cf222e; --warn: #9a6700; }
@media (prefers-color-scheme: dark) { :root { --bg: #111214; --card: #1c1c1e; --fg: #f5f5f7; --dim: #98989d; --line: #38383a; --pass: #3fb950; --fail: #f85149; --warn: #d29922; } }
* { box-sizing: border-box; }
body { margin: 0; padding: 16px; background: var(--bg); color: var(--fg); font: 14px/1.4 -apple-system, system-ui, sans-serif; }
h1 { font-size: 20px; margin: 0 0 4px; }
.dim { color: var(--dim); }
.bar { position: sticky; top: 0; z-index: 1; background: var(--bg); padding: 8px 0 12px; display: flex; flex-wrap: wrap; gap: 8px 16px; align-items: center; border-bottom: 1px solid var(--line); margin-bottom: 16px; }
.bar select, .bar label { font: inherit; color: inherit; }
.shot { background: var(--card); border: 1px solid var(--line); border-radius: 10px; padding: 12px; margin-bottom: 16px; }
.shot header { display: flex; flex-wrap: wrap; gap: 6px 12px; align-items: baseline; margin-bottom: 10px; }
.badge { font-size: 12px; font-weight: 600; text-transform: uppercase; padding: 1px 8px; border-radius: 99px; color: #fff; }
.pass .badge { background: var(--pass); } .fail .badge { background: var(--fail); }
.pct { font-variant-numeric: tabular-nums; font-weight: 600; }
.warn { color: var(--warn); }
.trio { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 8px; }
figure { margin: 0; } figcaption { color: var(--dim); font-size: 12px; margin-bottom: 4px; }
img { width: 100%; height: auto; display: block; border: 1px solid var(--line); background: repeating-conic-gradient(#8882 0 25%, transparent 0 50%) 0 0 / 16px 16px; }
table { border-collapse: collapse; width: 100%; background: var(--card); border: 1px solid var(--line); border-radius: 10px; }
td, th { text-align: left; padding: 6px 10px; border-bottom: 1px solid var(--line); vertical-align: top; }
@media (max-width: 700px) { .trio { grid-template-columns: 1fr; } }
</style></head><body>
<h1>Screen parity: web vs app</h1>
<p class="dim">${new Date().toLocaleString()} · ${compared.length} compared, <strong>${passed} pass</strong>, ${compared.length - passed} fail, ${missing.length} not compared · threshold ${THRESHOLD}, pass under ${PASS_DESKTOP} % desktop / ${PASS_PHONE} % phone</p>
<div class="bar">
  <label><input type="checkbox" id="failing"> failing only</label>
  <label>theme <select id="theme"><option value="">all</option><option>light</option><option>dark</option></select></label>
  <label>viewport <select id="viewport"><option value="">all</option>${Object.keys(viewports).map((v) => `<option>${v}</option>`).join("")}</select></label>
  <a href="#missing">${missing.length} not compared</a>
</div>
${compared.map(row).join("\n")}
<h2 id="missing">Not compared</h2>
${missing.length ? `<table><tr><th>screen</th><th>missing on</th><th>why</th></tr>${missing.map((m) => `<tr><td>${esc(m.route)} <span class="dim">${m.viewport} · ${m.theme}</span></td><td>${m.missing}</td><td>${esc(m.reason)}</td></tr>`).join("")}</table>` : `<p class="dim">Every screen was shot on both sides.</p>`}
<script>
const f = document.getElementById("failing"), t = document.getElementById("theme"), v = document.getElementById("viewport")
const apply = () => document.querySelectorAll(".shot").forEach((s) => {
  s.hidden = (f.checked && s.classList.contains("pass")) || (t.value && s.dataset.theme !== t.value) || (v.value && s.dataset.viewport !== v.value)
})
for (const el of [f, t, v]) el.addEventListener("change", apply)
</script>
</body></html>
`
writeFileSync(join(DIR, "report.html"), html)
console.log(`parity: ${compared.length} compared, ${passed} pass, ${compared.length - passed} fail, ${missing.length} not compared`)
for (const c of compared.slice(0, 10)) console.log(`  ${c.pass ? "pass" : "FAIL"} ${c.mismatch.toFixed(2).padStart(6)} %  ${c.file}`)
console.log(`report: ${join(DIR, "report.html")}`)
