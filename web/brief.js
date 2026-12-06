"use strict";
const API = "/crunchco/api";
const $ = (id) => document.getElementById(id);
const fmt = (n, d = 0) => (n === null || n === undefined || n === "") ? "\u2013" : Number(n).toLocaleString("en-US", { maximumFractionDigits: d, minimumFractionDigits: d });
const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

async function getJSON(path, opts) {
  const res = await fetch(API + path, opts);
  const body = await res.json().catch(() => ({}));
  return { ok: res.ok, status: res.status, body };
}

function renderDecisions(list) {
  $("decisions").innerHTML = list.map((d) => `
    <article class="decision">
      <div class="area">${esc(d.area)}</div>
      <div class="headline">${esc(d.headline)}</div>
      <p>${esc(d.detail)}</p>
    </article>`).join("");
}

function renderKpis(kpis) {
  $("kpis").innerHTML = kpis.map((k) => {
    const pct = k.valueType === "percentage" || k.name === "CrunchCoHumidityPeak72h";
    const value = k.value === "" || k.value === undefined ? "\u2013" : fmt(k.value, k.valueType === "percentage" ? 1 : 0) + (pct ? "%" : "");
    const state = k.state || "none";
    return `<div class="kpi state-${state}" title="${esc(k.name)} \u00b7 watch ${esc(k.watch)} \u00b7 warn ${esc(k.warn)}">
      <div class="label">${esc(k.label)}</div>
      <div class="value">${value}</div>
      <div class="state state-${state}">${state === "none" ? "" : state}</div></div>`;
  }).join("");
}

function renderSuppliers(s, callFirst) {
  $("suppliers").querySelector("tbody").innerHTML = s.ranking.map((r) => `
    <tr class="${r.name === callFirst ? "flag" : ""}"><td>${esc(r.name)}${r.name === callFirst ? " <span class=\"hint\">call first</span>" : ""}</td>
    <td class="num">${fmt(r.onTimePct, 1)}%</td>
    <td class="num">${fmt(r.recentLatePct, 1)}%</td>
    <td class="num">${esc(r.inTransitAtRisk)}</td>
    <td class="num">${fmt(r.leadTimeMedian)} / ${fmt(r.leadTimeP90)} d</td></tr>`).join("");
  $("atrisk-count").textContent = `(${s.atRisk.length})`;
  $("atrisk").querySelector("tbody").innerHTML = s.atRisk.map((a) => `
    <tr><td>${esc(a.supplier)}</td><td>${esc(a.items)}</td><td class="nw">${esc(a.committed)}</td><td class="nw">${esc(a.eta)}</td><td class="num">${esc(a.daysLate)}</td>
    <td>${a.issueUid ? `<button type="button" class="small" data-issue="${esc(a.issueUid)}" data-comment="Chased ${esc(a.supplier)} about shipment ${esc(a.shipmentId.slice(0, 8))}">Chased</button>` : "<span class=\"hint\">no open issue</span>"}</td></tr>`).join("");
}

function renderLots(lots, asOf) {
  const blocked = Object.fromEntries(lots.blocked.map((b) => [b.item, b.quantity]));
  $("picks").querySelector("tbody").innerHTML = lots.picks
    .slice().sort((a, b) => (a.lot?.daysLeft ?? 1e9) - (b.lot?.daysLeft ?? 1e9))
    .map((p) => `<tr><td>${esc(p.itemName)} <span class="hint">${esc(p.item)}</span></td>
      <td>${p.lot ? esc(p.lot.lotId.slice(0, 8)) : "<em>none shippable</em>"}</td>
      <td class="nw">${p.lot ? esc(String(p.lot.expirationDate).slice(0, 10)) : "\u2013"}</td>
      <td class="num">${p.lot ? esc(p.lot.daysLeft) : "\u2013"}</td>
      <td class="num">${fmt(blocked[p.item] || 0)}</td></tr>`).join("");
  const sel = $("lot-item");
  sel.innerHTML = lots.picks.map((p) => `<option value="${esc(p.item)}">${esc(p.item)} \u00b7 ${esc(p.itemName)}</option>`).join("");
  $("lot-asof").value = asOf;
  $("risk").querySelector("tbody").innerHTML = lots.risk.map((r) => `
    <tr><td>${esc(r.itemName)}</td><td>${esc(r.lotId.slice(0, 8))}</td><td class="nw">${esc(r.expirationDate)}</td>
    <td class="num">${esc(r.daysLeft)}</td><td class="num">${fmt(r.quantity)}</td></tr>`).join("");
}

async function lookupLot(ev) {
  ev?.preventDefault();
  const q = new URLSearchParams({ item: $("lot-item").value, asOf: $("lot-asof").value, minDays: $("lot-min").value });
  const { body } = await getJSON("/lots/next?" + q);
  const box = $("lot-result");
  if (body.lot) {
    box.className = "lot-result";
    box.innerHTML = `Pack lot <strong>${esc(body.lot.lotId)}</strong> of ${esc(body.itemName)}: ${fmt(body.lot.quantity)} units, expires <strong>${esc(String(body.lot.expirationDate).slice(0, 10))}</strong> (${esc(body.lot.daysLeft)} days after ${esc(body.asOf)}). Skipped ${esc(body.skipped.length)} lot(s) that are expired or expire before ${esc(body.cutoff)}.`;
  } else {
    box.className = "lot-result none";
    box.textContent = body.error ? body.error : `No shippable lot of ${body.itemName || body.item}: all ${body.skipped?.length ?? 0} lot(s) in stock are expired or expire before ${body.cutoff}.`;
  }
}

function renderHumidity(h) {
  const zone = h.zones?.[0];
  $("hum-summary").innerHTML = h.issue
    ? `<div class="alert"><strong>SCO issue open:</strong> ${esc(h.issue.description)}. Damp from ${esc(h.issue.data.from)} to ${esc(h.issue.data.to)} (${esc(h.issue.data.hours)} h at or above ${esc(h.warn)}% RH). ${esc(h.issue.data.sensitiveLots)} humidity-sensitive lots in the building.${zone ? ` Walk <strong>${esc(zone.name)}</strong> first.` : ""} <button type="button" class="small" data-issue="${esc(h.issue.uid)}" data-comment="Dock doors and dehumidifiers checked, sensitive lots moved">Checked</button></div>`
    : `<div class="calm">Peak ${fmt(h.peak)}% RH in the next 72 hours, below the ${esc(h.warn)}% warning threshold.</div>`;
  $("hum-zones").innerHTML = h.zones?.length ? `<div class="zones">${h.zones.map((z) => `<div class="zone">${esc(z.name)}: <strong>${fmt(z.peakRH, 1)}%</strong> indoor peak</div>`).join("")}</div>` : "";
  drawChart(h);
  const live = h.source && h.source.indexOf("mock") < 0;
  $("hum-source").textContent = h.source ? `source: ${h.source}` : "";
  $("weather-credit").innerHTML = live ? `<a href="https://open-meteo.com/">Weather data by Open-Meteo.com</a> (CC BY 4.0)` : "offline stand-in with the Open-Meteo JSON shape";
}

function drawChart(h) {
  const svg = $("hum-chart"), W = 600, H = 200, L = 36, R = 8, T = 10, B = 26;
  const pts = h.series || [];
  if (!pts.length) { svg.innerHTML = `<text x="20" y="100">No readings yet</text>`; return; }
  const x = (i) => L + (i / Math.max(1, pts.length - 1)) * (W - L - R);
  const y = (v) => T + (1 - v / 100) * (H - T - B);
  const line = pts.map((p, i) => `${i ? "L" : "M"}${x(i).toFixed(1)},${y(p.rh).toFixed(1)}`).join("");
  const days = pts.map((p, i) => [p.t.slice(5, 10), i]).filter(([, i]) => pts[i].t.slice(11, 13) === "00");
  svg.innerHTML = `
    ${[0, 25, 50, 75, 100].map((v) => `<line x1="${L}" x2="${W - R}" y1="${y(v)}" y2="${y(v)}" stroke="#e2ded4"/><text x="4" y="${y(v) + 4}" font-size="10" fill="#5f6b76">${v}%</text>`).join("")}
    <line x1="${L}" x2="${W - R}" y1="${y(Number(h.warn))}" y2="${y(Number(h.warn))}" stroke="#b83232" stroke-dasharray="4 3"/>
    <text x="${W - R - 4}" y="${y(Number(h.warn)) - 4}" font-size="10" text-anchor="end" fill="#b83232">warning ${Number(h.warn)}%</text>
    <line x1="${L}" x2="${W - R}" y1="${y(Number(h.watch))}" y2="${y(Number(h.watch))}" stroke="#b7791f" stroke-dasharray="2 3"/>
    <path d="${line}" fill="none" stroke="#1d5f8a" stroke-width="2"/>
    ${days.map(([d, i]) => `<text x="${x(i)}" y="${H - 8}" font-size="10" fill="#5f6b76" text-anchor="middle">${d}</text>`).join("")}`;
}

function bars(el, rows, opts = {}) {
  const max = Math.max(1, ...rows.map((r) => Number(r.value) || 0));
  $(el).innerHTML = rows.slice(0, opts.limit || 12).map((r) => `
    <div class="bar"><span title="${esc(r.label)}">${esc(r.label)}</span>
    <span class="track"><span class="fill" style="width:${(100 * (Number(r.value) || 0) / max).toFixed(1)}%;display:block"></span></span>
    <span class="num">${opts.money ? "$" : ""}${fmt(r.value)}</span></div>`).join("") || `<p class="muted">None</p>`;
}

function renderOrders(o, asOf) {
  $("orders-summary").innerHTML = `<div class="${o.blocked ? "alert" : "calm"}"><strong>${esc(o.packable)} of ${esc(o.lateOrders)}</strong> late store orders can be packed today from shippable stock (lots with ${esc(o.minDays)}+ days of life). ${esc(o.blocked)} wait for a component.</div>`;
  $("waiting").querySelector("tbody").innerHTML = o.waiting.map((w) => {
    const m = w.missing.map((x) => `${esc(x.itemName)} (short ${fmt(x.short)})`).join(", ");
    const n = w.missing[0]?.nextInbound;
    const late = n && n.eta && n.eta < asOf ? " <span class=\"state-warning\">overdue</span>" : "";
    return `<tr><td>${esc(w.store)}</td><td class="nw">${esc(w.committedShip)}</td><td>${m}</td>
      <td>${n ? `${esc(n.supplier)}, ETA <span class="nw">${esc(n.eta)}</span>${late}` : "none on the road"}</td></tr>`;
  }).join("") || `<tr><td colspan="4">None</td></tr>`;
}

async function load() {
  const { ok, body } = await getJSON("/brief");
  if (!ok) { $("decisions").innerHTML = `<p class="muted">The brief is not available (${esc(body.summary || body.error || "API error")}). Run ./setup.sh and reload.</p>`; return; }
  $("asof").textContent = body.asOf;
  renderDecisions(body.decisions);
  renderKpis(body.kpis);
  renderSuppliers(body.suppliers, body.callFirst);
  renderLots(body.lots, body.asOf);
  renderHumidity(body.humidity);
  renderOrders(body.sales.lateOrders, body.asOf);
  bars("late-stores", body.sales.lateByStore.sort((a, b) => b.value - a.value));
  bars("revenue", body.sales.revenueByProduct.sort((a, b) => b.value - a.value), { money: true });
  bars("issues", body.issues.map((i) => ({ label: i.label || i.kpi, value: i.open })));
  lookupLot();
}

// "Chased" / "Checked" buttons close the SCO issue with a note of what Sam did
document.addEventListener("click", async (ev) => {
  const b = ev.target.closest("button[data-issue]");
  if (!b) return;
  b.disabled = true;
  const { ok } = await getJSON(`/issues/${encodeURIComponent(b.dataset.issue)}/close`, {
    method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ comment: b.dataset.comment }) });
  b.replaceWith(Object.assign(document.createElement("span"), { className: ok ? "state-ok" : "state-warning", textContent: ok ? "issue closed in SCO" : "could not close" }));
});
$("lot-form").addEventListener("submit", lookupLot);
$("hum-refresh").addEventListener("click", async (ev) => {
  ev.target.disabled = true; ev.target.textContent = "Running\u2026";
  const { body } = await getJSON("/humidity/refresh", { method: "POST" });
  if (body.series) renderHumidity(body);
  ev.target.disabled = false; ev.target.textContent = "Re-run weather ingest";
});
load();
