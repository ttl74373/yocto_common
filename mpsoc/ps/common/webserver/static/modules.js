"use strict";

(async function () {
  const list = document.getElementById("module-list");
  const status = document.getElementById("connection-status");
  const message = document.getElementById("message");

  function setError(text) {
    status.textContent = "disconnected";
    status.className = "status-pill error";
    message.textContent = text;
    message.className = "message-area error";
  }

  try {
    const response = await fetch("/api/modules");
    const payload = await response.json();
    if (!response.ok || !payload.ok) {
      throw new Error(payload.error || "failed to load modules");
    }

    status.textContent = "connected";
    status.className = "status-pill ok";
    list.textContent = "";

    for (const module of payload.modules || []) {
      const card = document.createElement("a");
      card.className = "module-card";
      card.href = module.url;

      const title = document.createElement("strong");
      title.className = "module-card-title";
      title.textContent = module.title || module.name;

      const name = document.createElement("span");
      name.className = "module-card-name mono";
      name.textContent = module.name;

      const description = document.createElement("span");
      description.className = "module-card-description";
      description.textContent = module.description || "";

      const state = document.createElement("span");
      state.className = "module-card-state " + (module.available ? "ok" : "error");
      state.textContent = module.available
        ? "available"
        : "unavailable" + (module.error ? ": " + module.error : "");

      card.append(title, name, description, state);
      list.appendChild(card);
    }

    if (!(payload.modules || []).length) {
      const empty = document.createElement("p");
      empty.className = "empty";
      empty.textContent = "No modules found.";
      list.appendChild(empty);
    }
  } catch (err) {
    setError(err.message);
  }
})();
