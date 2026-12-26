"use strict";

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
  counterAddress: document.getElementById("counter-address"),
  counterValue: document.getElementById("counter-value"),
  counterDecimal: document.getElementById("counter-decimal"),
  counterLoad: document.getElementById("counter-load"),
  counterLoadButton: document.getElementById("counter-load-button"),
  counterReadButton: document.getElementById("counter-read-button"),
  counterMessage: document.getElementById("counter-message"),
};

const rowByIndex = new Map();
let refreshTimer = null;
let counterRegister = null;

function setMessage(text, kind) {
  els.message.textContent = text;
  els.message.className = "message-area" + (kind ? " " + kind : "");
}

function setStatus(text, kind) {
  els.status.textContent = text;
  els.status.className = "status-pill" + (kind ? " " + kind : "");
}

function hex32(value) {
  return "0x" + (Number(value) >>> 0).toString(16).padStart(8, "0");
}

function parseValue(text) {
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
      writeRegister(reg.index, input);
    }
  });
  newValue.appendChild(input);

  const action = document.createElement("td");
  if (reg.writable) {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "btn";
    button.textContent = "Write";
    button.addEventListener("click", () => writeRegister(reg.index, input));
    action.appendChild(button);
  } else {
    action.className = "readonly-tag";
    action.textContent = "read-only";
  }

  tr.append(name, offset, address, current, newValue, action);
  els.rows.appendChild(tr);
  rowByIndex.set(reg.index, { tr, reg, current, input });
}

function updateRow(reg) {
  const existing = rowByIndex.get(reg.index);
  if (!existing) return;
  existing.reg = reg;
  existing.current.textContent = reg.value_hex;
  existing.current.classList.toggle("magic-bad", reg.index === 0 && reg.value_hex !== "0x4d50534f");
  if (document.activeElement !== existing.input && existing.input.dataset.dirty !== "1") {
    existing.input.value = reg.value_hex;
  }
}

function renderRegisters(payload) {
  const regs = payload.registers || [];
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
  } else {
    for (const reg of regs) {
      updateRow(reg);
    }
  }
  for (const reg of regs) {
    updateRow(reg);
  }
}

function updateInfo(payload) {
  els.base.textContent = payload.base_hex;
  els.count.textContent = String(payload.count);
  els.magic.textContent = payload.magic_read_hex;
  els.magic.classList.toggle("magic-bad", !payload.magic_ok);
  els.source.textContent = payload.source;
}

function setCounterMessage(text, kind) {
  els.counterMessage.textContent = text;
  els.counterMessage.className = "message-area" + (kind ? " " + kind : "");
}

function updateCounter(payload) {
  const regs = payload.registers || [];
  const reg = regs.find((item) => item.kind === "counter" || item.index === payload.counter_index);
  if (!reg) {
    counterRegister = null;
    els.counterAddress.textContent = "-";
    els.counterValue.textContent = "-";
    els.counterDecimal.textContent = "-";
    return;
  }
  counterRegister = reg;
  els.counterAddress.textContent = reg.address_hex;
  els.counterValue.textContent = reg.value_hex;
  els.counterDecimal.textContent = String(reg.value);
}

async function refresh() {
  try {
    const payload = await apiFetch("/api/registers");
    updateInfo(payload);
    renderRegisters(payload);
    updateCounter(payload);
    setStatus(payload.magic_ok ? "connected" : "ID mismatch", payload.magic_ok ? "ok" : "error");
    if (!payload.magic_ok) {
      setMessage(
        "Register 0 read " + payload.magic_read_hex + ", expected " + payload.magic_hex +
          ". Check the PL bitstream and device tree.",
        "error"
      );
    }
  } catch (err) {
    setStatus("disconnected", "error");
    setMessage(err.message, "error");
  }
}

async function writeRegister(index, input) {
  let value;
  try {
    value = parseValue(input.value);
  } catch (err) {
    setMessage("Register " + index + ": " + err.message, "error");
    return;
  }
  input.disabled = true;
  try {
    const payload = await apiFetch("/api/registers/" + index, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ value }),
    });
    const reg = payload.register;
    input.dataset.dirty = "";
    input.value = reg.value_hex;
    updateRow(reg);
    setMessage(reg.name + " wrote " + reg.value_hex + " at " + reg.address_hex, "ok");
  } catch (err) {
    setMessage("Register " + index + ": " + err.message, "error");
  } finally {
    input.disabled = false;
  }
}

async function loadCounter() {
  if (!counterRegister) {
    setCounterMessage("Counter register is not available in this bitstream/device tree.", "error");
    return;
  }
  let value;
  try {
    value = parseValue(els.counterLoad.value);
  } catch (err) {
    setCounterMessage("Counter: " + err.message, "error");
    return;
  }
  els.counterLoadButton.disabled = true;
  try {
    const payload = await apiFetch("/api/registers/" + counterRegister.index, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ value }),
    });
    const reg = payload.register;
    counterRegister = reg;
    updateRow(reg);
    els.counterAddress.textContent = reg.address_hex;
    els.counterValue.textContent = reg.value_hex;
    els.counterDecimal.textContent = String(reg.value);
    setCounterMessage(
      "COUNTER loaded " + payload.loaded_hex + "; read back " + reg.value_hex,
      "ok"
    );
  } catch (err) {
    setCounterMessage("Counter: " + err.message, "error");
  } finally {
    els.counterLoadButton.disabled = false;
  }
}

function configureAutoRefresh() {
  if (refreshTimer) {
    clearInterval(refreshTimer);
    refreshTimer = null;
  }
  if (els.autoRefresh.checked) {
    refreshTimer = setInterval(refresh, 1000);
  }
}

els.refresh.addEventListener("click", refresh);
els.autoRefresh.addEventListener("change", configureAutoRefresh);
els.counterLoadButton.addEventListener("click", loadCounter);
els.counterReadButton.addEventListener("click", refresh);
els.counterLoad.addEventListener("keydown", (event) => {
  if (event.key === "Enter") {
    loadCounter();
  }
});

refresh();
