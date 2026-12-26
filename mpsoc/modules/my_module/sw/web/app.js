"use strict";

(function () {
  let counterRegister = null;
  let initialized = false;

  function byId(id) {
    return document.getElementById(id);
  }

  function setCounterMessage(ctx, text, kind) {
    const message = byId("counter-message");
    if (!message) return;
    message.textContent = text;
    message.className = "message-area" + (kind ? " " + kind : "");
  }

  function updateCounter(payload) {
    const address = byId("counter-address");
    const value = byId("counter-value");
    const decimal = byId("counter-decimal");
    if (!address || !value || !decimal) return;

    const regs = payload.registers || [];
    const reg = regs.find(
      (item) => item.kind === "counter" || item.index === payload.counter_index
    );
    if (!reg) {
      counterRegister = null;
      address.textContent = "-";
      value.textContent = "-";
      decimal.textContent = "-";
      return;
    }
    counterRegister = reg;
    address.textContent = reg.address_hex;
    value.textContent = reg.value_hex;
    decimal.textContent = String(reg.value);
  }

  async function loadCounter(ctx) {
    const loadButton = byId("counter-load-button");
    const loadInput = byId("counter-load");
    if (!loadButton || !loadInput) return;

    if (!counterRegister) {
      setCounterMessage(
        ctx,
        "Counter register is not available in this bitstream/device tree.",
        "error"
      );
      return;
    }

    let value;
    try {
      value = ctx.parseValue(loadInput.value);
    } catch (err) {
      setCounterMessage(ctx, "Counter: " + err.message, "error");
      return;
    }

    loadButton.disabled = true;
    try {
      const payload = await ctx.writeRegister(counterRegister.index, value);
      const reg = payload.register;
      counterRegister = reg;
      updateCounter({ registers: [reg], counter_index: reg.index });
      setCounterMessage(
        ctx,
        "COUNTER loaded " + payload.loaded_hex + "; read back " + reg.value_hex,
        "ok"
      );
    } catch (err) {
      setCounterMessage(ctx, "Counter: " + err.message, "error");
    } finally {
      loadButton.disabled = false;
    }
  }

  function init(ctx) {
    if (initialized) return;
    initialized = true;
    const loadButton = byId("counter-load-button");
    const readButton = byId("counter-read-button");
    const loadInput = byId("counter-load");
    if (loadButton) {
      loadButton.addEventListener("click", () => loadCounter(ctx));
    }
    if (readButton) {
      readButton.addEventListener("click", () => ctx.refresh());
    }
    if (loadInput) {
      loadInput.addEventListener("keydown", (event) => {
        if (event.key === "Enter") {
          loadCounter(ctx);
        }
      });
    }
  }

  function register() {
    if (!window.MpsocUI) return;
    window.MpsocUI.register({
      init,
      onRefresh(ctx, payload) {
        updateCounter(payload);
      },
      onWrite(ctx, reg) {
        if (!counterRegister || !reg || reg.index !== counterRegister.index) return;
        counterRegister = reg;
        updateCounter({ registers: [reg], counter_index: reg.index });
      },
    });
  }

  register();
})();
