"use strict";

const MODULE = window.MPSOC_MODULE || {};
const API_BASE = MODULE.apiBase || "/api";

const els = {
  status: document.getElementById("connection-status"),
  base: document.getElementById("info-base"),
  count: document.getElementById("info-count"),
  magic: document.getElementById("info-magic"),
  source: document.getElementById("info-source"),
  rows: document.getElementById("register-rows"),
  message: document.getElementById("message"),
  refresh: document.getElementById("refresh-button"),
  autoRefresh: document.getElementById("auto-refresh"),
};

const rowByIndex = new Map();
const uiHooks = [];
let refreshTimer = null;
let lastPayload = null;
let currentMagicHex = null;

function setMessage(text, kind) {
  if (!els.message) return;
  els.message.textContent = text;
  els.message.className = "message-area" + (kind ? " " + kind : "");
}

function setStatus(text, kind) {
  if (!els.status) return;
  els.status.textContent = text;
  els.status.className = "status-pill" + (kind ? " " + kind : "");
}

function hex32(value) {
  return "0x" + (Number(value) >>> 0).toString(16).padStart(8, "0");
}

function parseValue(text) {
  if (typeof text === "number") {
    if (!Number.isInteger(text) || text < 0 || text > 0xffffffff) {
      throw new Error("value must fit in 32 bits");
    }
    return text >>> 0;
  }
  const trimmed = String(text).trim();
  if (!trimmed) {
    throw new Error("enter a register value");
  }
  let value;
  if (/^0x[0-9a-f]+$/i.test(trimmed)) {
    value = parseInt(trimmed.slice(2), 16);
  } else if (/^[0-9]+$/.test(trimmed)) {
    value = parseInt(trimmed, 10);
  } else {
    throw new Error("use decimal (1234) or hex (0x1234abcd)");
  }
  if (!Number.isFinite(value) || value < 0 || value > 0xffffffff) {
    throw new Error("value must fit in 32 bits");
  }
  return value >>> 0;
}

async function apiFetch(url, options) {
  const response = await fetch(url, options);
  let payload = null;
  try {
    payload = await response.json();
  } catch (_err) {
    payload = null;
  }
  if (!response.ok || !payload || payload.ok === false) {
    const message =
      (payload && payload.error) || "request failed with HTTP " + response.status;
    throw new Error(message);
  }
  return payload;
}

function makeCell(text, className) {
  const td = document.createElement("td");
  if (className) td.className = className;
  td.textContent = text;
  return td;
}

function createRow(reg) {
  const tr = document.createElement("tr");
  tr.dataset.index = String(reg.index);

  const name = makeCell(reg.name, "mono reg-name");
  const offset = makeCell("0x" + reg.offset.toString(16).padStart(2, "0"), "mono");
  const address = makeCell(reg.address_hex, "mono");
  const current = makeCell(reg.value_hex, "mono current-value");
  const newValue = document.createElement("td");
  const input = document.createElement("input");
  input.type = "text";
  input.value = reg.value_hex;
  input.setAttribute("aria-label", "new value for " + reg.name);
  input.spellcheck = false;
  input.disabled = !reg.writable;
  input.addEventListener("input", () => {
    input.dataset.dirty = "1";
  });
  input.addEventListener("keydown", (event) => {
    if (event.key === "Enter" && reg.writable) {
      submitRowWrite(reg.index, input);
    }
  });
  newValue.appendChild(input);

  const action = document.createElement("td");
  if (reg.writable) {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "btn";
    button.textContent = "Write";
    button.addEventListener("click", () => submitRowWrite(reg.index, input));
    action.appendChild(button);
  } else {
    action.className = "readonly-tag";
    action.textContent = "read-only";
  }

  tr.append(name, offset, address, current, newValue, action);
  els.rows.appendChild(tr);
  rowByIndex.set(reg.index, { tr, reg, current, input });
}

function updateRow(reg, magicHex) {
  const existing = rowByIndex.get(reg.index);
  if (!existing) return;
  existing.reg = reg;
  existing.current.textContent = reg.value_hex;
  existing.current.classList.toggle(
    "magic-bad",
    reg.index === 0 && magicHex && reg.value_hex !== magicHex
  );
  if (document.activeElement !== existing.input && existing.input.dataset.dirty !== "1") {
    existing.input.value = reg.value_hex;
  }
}

function renderRegisters(payload) {
  const regs = payload.registers || [];
  const magicHex = payload.magic_hex || null;
  const expected = new Set(regs.map((reg) => reg.index));
  let rebuild = rowByIndex.size !== regs.length;
  if (!rebuild) {
    for (const index of rowByIndex.keys()) {
      if (!expected.has(index)) {
        rebuild = true;
        break;
      }
    }
  }
  if (rebuild) {
    els.rows.textContent = "";
    rowByIndex.clear();
    for (const reg of regs) {
      createRow(reg);
    }
  }
  for (const reg of regs) {
    updateRow(reg, magicHex);
  }
}

function updateInfo(payload) {
  if (els.base) els.base.textContent = payload.base_hex;
  if (els.count) els.count.textContent = String(payload.count);
  if (els.magic) els.magic.textContent = payload.magic_read_hex;
  if (els.magic) els.magic.classList.toggle("magic-bad", !payload.magic_ok);
  if (els.source) els.source.textContent = payload.source;
}

function runHooks(name, ...args) {
  for (const hooks of uiHooks) {
    const callback = hooks && hooks[name];
    if (typeof callback === "function") {
      try {
        callback(uiContext, ...args);
      } catch (err) {
        setMessage("Module UI error: " + err.message, "error");
      }
    }
  }
}

async function refresh() {
  try {
    const payload = await apiFetch(`${API_BASE}/registers`);
    lastPayload = payload;
    currentMagicHex = payload.magic_hex || null;
    updateInfo(payload);
    renderRegisters(payload);
    setStatus(
      payload.magic_ok ? "connected" : "ID mismatch",
      payload.magic_ok ? "ok" : "error"
    );
    if (!payload.magic_ok) {
      setMessage(
        "Register 0 read " + payload.magic_read_hex + ", expected " + payload.magic_hex +
          ". Check the PL bitstream and device tree.",
        "error"
      );
    }
    runHooks("onRefresh", payload);
  } catch (err) {
    setStatus("disconnected", "error");
    setMessage(err.message, "error");
    runHooks("onError", err);
  }
}

async function writeRegister(index, rawValue) {
  const value = parseValue(rawValue);
  const payload = await apiFetch(`${API_BASE}/registers/${index}`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ value }),
  });
  const reg = payload.register;
  if (reg) {
    updateRow(reg, currentMagicHex);
    runHooks("onWrite", reg, payload);
  }
  return payload;
}

async function submitRowWrite(index, input) {
  let value;
  try {
    value = parseValue(input.value);
  } catch (err) {
    setMessage("Register " + index + ": " + err.message, "error");
    return;
  }
  input.disabled = true;
  try {
    const payload = await writeRegister(index, value);
    const reg = payload.register;
    input.dataset.dirty = "";
    input.value = reg.value_hex;
    setMessage(reg.name + " wrote " + reg.value_hex + " at " + reg.address_hex, "ok");
  } catch (err) {
    setMessage("Register " + index + ": " + err.message, "error");
  } finally {
    input.disabled = false;
  }
}

function configureAutoRefresh() {
  if (refreshTimer) {
    clearInterval(refreshTimer);
    refreshTimer = null;
  }
  if (els.autoRefresh && els.autoRefresh.checked) {
    refreshTimer = setInterval(refresh, 1000);
  }
}

function initPageNavigation() {
  const buttons = Array.from(document.querySelectorAll("[data-page-target]"));
  const pages = Array.from(document.querySelectorAll("[data-module-page]"));
  if (!pages.length) return;

  const pageIds = new Set(pages.map((page) => page.dataset.modulePage));
  let initial = MODULE.defaultPage || "registers";
  if (!pageIds.has(initial)) {
    initial = pages[0].dataset.modulePage;
  }

  function activate(pageId) {
    for (const page of pages) {
      page.hidden = page.dataset.modulePage !== pageId;
    }
    for (const button of buttons) {
      const active = button.dataset.pageTarget === pageId;
      button.classList.toggle("page-tab-active", active);
      button.setAttribute("aria-pressed", active ? "true" : "false");
    }
  }

  for (const button of buttons) {
    button.addEventListener("click", () => activate(button.dataset.pageTarget));
  }
  activate(initial);
}

const uiContext = {
  module: MODULE,
  parseValue,
  hex32,
  refresh,
  writeRegister,
  setMessage,
  setStatus,
  apiFetch,
  register(hooks) {
    if (!hooks) return;
    uiHooks.push(hooks);
    if (typeof hooks.init === "function") {
      hooks.init(uiContext);
    }
    if (lastPayload && typeof hooks.onRefresh === "function") {
      hooks.onRefresh(uiContext, lastPayload);
    }
  },
};

window.MpsocUI = uiContext;

if (els.refresh) {
  els.refresh.addEventListener("click", refresh);
}
if (els.autoRefresh) {
  els.autoRefresh.addEventListener("change", configureAutoRefresh);
}

initPageNavigation();
refresh();
