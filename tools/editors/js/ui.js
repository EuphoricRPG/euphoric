/* Small dependency-free UI toolkit shared by the three editors. */
window.Forge = window.Forge || {};

Forge.UI = (() => {
  const icons = {
    sword: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M14.5 3.5 20 3l-.5 5.5L9 19l-4 1 1-4L16.5 5.5"/><path d="m13 7 4 4M6 16l2 2"/></svg>',
    branch: '<svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="6" cy="5" r="2.2"/><circle cx="18" cy="5" r="2.2"/><circle cx="12" cy="19" r="2.2"/><path d="M8.2 5h1.6c1.5 0 2.2.7 2.2 2.2V9c0 1.5.7 2.2 2.2 2.2h1.6M8.2 5h3.6c1.5 0 2.2.7 2.2 2.2V9c0 1.5-.7 2.2-2.2 2.2H12v5"/></svg>',
    monster: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 20v-5l3-2V8l3-3 4 2 4-2 2 3v5l-2 2v5l-4-2-3 2-3-2-4 2Z"/><circle cx="9" cy="10" r="1"/><circle cx="15" cy="10" r="1"/></svg>',
    plus: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14M5 12h14"/></svg>',
    download: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3v12M7 10l5 5 5-5M4 20h16"/></svg>',
    upload: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 16V4M7 9l5-5 5 5M4 20h16"/></svg>',
    trash: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7h16M9 7V4h6v3M7 7l1 13h8l1-13M10 11v5M14 11v5"/></svg>',
    duplicate: '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="8" y="8" width="12" height="12" rx="2"/><path d="M16 8V6a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v8a2 2 0 0 0 2 2h2"/></svg>',
    copy: '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="8" y="8" width="12" height="12" rx="2"/><path d="M16 8V6a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v8a2 2 0 0 0 2 2h2"/></svg>',
    close: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m6 6 12 12M18 6 6 18"/></svg>',
    search: '<svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="10.5" cy="10.5" r="6.5"/><path d="m16 16 5 5"/></svg>',
    image: '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="8.5" cy="9" r="1.5"/><path d="m4 18 5-5 3 3 2-2 6 5"/></svg>',
    check: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m4 12 5 5L20 6"/></svg>',
    alert: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3 2.5 20h19L12 3Z"/><path d="M12 9v5M12 17.5v.5"/></svg>',
    arrow: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 12h16M14 6l6 6-6 6"/></svg>',
    chevron: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m8 10 4 4 4-4"/></svg>',
    settings: '<svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="3"/><path d="M19 12a7 7 0 0 0-.1-1l2-1.5-2-3.4-2.4 1a7 7 0 0 0-1.7-1L14.5 3h-5l-.3 2.6a7 7 0 0 0-1.7 1l-2.4-1-2 3.4L5 11a7 7 0 0 0 0 2l-2 1.5 2 3.4 2.4-1a7 7 0 0 0 1.7 1l.3 2.6h5l.3-2.6a7 7 0 0 0 1.7-1l2.4 1 2-3.4L19 13a7 7 0 0 0 .1-1Z"/></svg>',
    scroll: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 4h12v14H6z"/><path d="M9 8h6M9 12h6M9 16h3"/></svg>',
    clock: '<svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="8.5"/><path d="M12 7v5l3.5 2"/></svg>',
    chest: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 10h16v9H4zM3 10l2-5h14l2 5M10 10v9M14 10v9"/><path d="M10 14h4"/></svg>',
    trophy: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M7 4h10v5a5 5 0 0 1-10 0V4Z"/><path d="M7 6H3v2a4 4 0 0 0 5 4M17 6h4v2a4 4 0 0 1-5 4M12 14v4M8 21h8M9 18h6"/></svg>',
    spark: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 2l1.7 6.3L20 10l-6.3 1.7L12 18l-1.7-6.3L4 10l6.3-1.7L12 2Z"/></svg>'
  };

  const esc = (value) =>
    String(value ?? "")
      .replaceAll("&", "&amp;")
      .replaceAll("<", "&lt;")
      .replaceAll(">", "&gt;")
      .replaceAll('"', "&quot;")
      .replaceAll("'", "&#039;");

  const clone = (value) => JSON.parse(JSON.stringify(value));

  const icon = (name) => icons[name] || "";

  const slugify = (value, fallback = "untitled") => {
    const slug = String(value ?? "")
      .toLowerCase()
      .trim()
      .replace(/[^a-z0-9]+/g, "_")
      .replace(/^_+|_+$/g, "")
      .replace(/_+/g, "_");
    return slug || fallback;
  };

  const uniqueId = (base, existing) => {
    const safe = slugify(base);
    if (!existing.includes(safe)) return safe;
    let index = 2;
    while (existing.includes(`${safe}_${index}`)) index += 1;
    return `${safe}_${index}`;
  };

  const resolveAssetPath = (path) => {
    if (!path) return "";
    if (path.startsWith("res://")) {
      return new URL(`../../${path.slice("res://".length)}`, document.baseURI).href;
    }
    if (/^(https?:|data:|file:|\/)/i.test(path)) return path;
    return path;
  };

  const downloadJSON = (filename, data) => {
    const blob = new Blob([`${JSON.stringify(data, null, 2)}\n`], {
      type: "application/json"
    });
    const url = URL.createObjectURL(blob);
    const anchor = document.createElement("a");
    anchor.href = url;
    anchor.download = filename;
    document.body.appendChild(anchor);
    anchor.click();
    anchor.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  };

  const readJSONFile = (file, onLoad, onError) => {
    if (!file) return;
    const reader = new FileReader();
    reader.onload = () => {
      try {
        const data = JSON.parse(String(reader.result));
        onLoad(data, file);
      } catch (error) {
        onError?.(error);
        toast(`Could not parse ${file.name}: ${error.message}`, "error");
      }
    };
    reader.onerror = () => {
      onError?.(reader.error);
      toast(`Could not read ${file.name}.`, "error");
    };
    reader.readAsText(file);
  };

  const pickJSON = (onLoad) => {
    const input = document.createElement("input");
    input.type = "file";
    input.accept = ".json,application/json";
    input.hidden = true;
    document.body.appendChild(input);
    input.addEventListener("change", () => {
      readJSONFile(input.files?.[0], (data, file) => onLoad(data, file));
      input.remove();
    });
    input.click();
  };

  let toastTimer = null;
  const toast = (message, tone = "info") => {
    const root = document.getElementById("toast-root");
    if (!root) return;
    root.innerHTML = `<div class="toast toast--${esc(tone)}"><span class="toast__mark"></span><span>${esc(message)}</span></div>`;
    root.classList.add("is-visible");
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => root.classList.remove("is-visible"), 3400);
  };

  const modal = ({ title, subtitle = "", body = "", footer = "", wide = false, onClose }) => {
    const root = document.getElementById("modal-root");
    const backdrop = document.createElement("div");
    backdrop.className = "modal-backdrop";
    backdrop.innerHTML = `
      <div class="modal ${wide ? "modal--wide" : ""}" role="dialog" aria-modal="true" aria-labelledby="modal-title">
        <header class="modal__head">
          <div>
            <p class="eyebrow">${esc(subtitle)}</p>
            <h2 id="modal-title">${esc(title)}</h2>
          </div>
          <button class="icon-button" type="button" data-modal-close aria-label="Close">${icon("close")}</button>
        </header>
        <div class="modal__body">${body}</div>
        ${footer ? `<footer class="modal__foot">${footer}</footer>` : ""}
      </div>`;
    root.appendChild(backdrop);
    document.body.classList.add("has-modal");

    const close = () => {
      backdrop.remove();
      if (!root.children.length) document.body.classList.remove("has-modal");
      document.removeEventListener("keydown", onKey);
      onClose?.();
    };
    const onKey = (event) => {
      if (event.key === "Escape") close();
    };
    document.addEventListener("keydown", onKey);
    backdrop.addEventListener("click", (event) => {
      if (event.target === backdrop || event.target.closest("[data-modal-close]")) close();
    });
    return { root: backdrop, close };
  };

  const confirm = ({ title, message, confirmLabel = "Confirm", danger = false }) =>
    new Promise((resolve) => {
      let settled = false;
      const instance = modal({
        title,
        subtitle: "Please confirm",
        body: `<p class="modal-copy">${esc(message)}</p>`,
        footer: `<button class="button button--ghost" type="button" data-cancel>Cancel</button>
          <button class="button ${danger ? "button--danger" : "button--gold"}" type="button" data-confirm>${esc(confirmLabel)}</button>`,
        onClose: () => {
          if (!settled) resolve(false);
        }
      });
      instance.root.querySelector("[data-cancel]").addEventListener("click", () => {
        settled = true;
        instance.close();
        resolve(false);
      });
      instance.root.querySelector("[data-confirm]").addEventListener("click", () => {
        settled = true;
        instance.close();
        resolve(true);
      });
    });

  const jsonPreview = (title, filename, data) => {
    const text = `${JSON.stringify(data, null, 2)}\n`;
    const instance = modal({
      title,
      subtitle: "JSON preview",
      wide: true,
      body: `<pre class="json-preview" data-json-preview></pre>`,
      footer: `<button class="button button--ghost" type="button" data-close>Close</button>
        <button class="button button--ghost" type="button" data-copy>${icon("copy")}Copy</button>
        <button class="button button--gold" type="button" data-download>${icon("download")}Download ${esc(filename)}</button>`
    });
    instance.root.querySelector("[data-json-preview]").textContent = text;
    instance.root.querySelector("[data-close]").addEventListener("click", instance.close);
    instance.root.querySelector("[data-copy]").addEventListener("click", async () => {
      try {
        await navigator.clipboard.writeText(text);
        toast("JSON copied to the clipboard.", "success");
      } catch {
        toast("Clipboard access was blocked. Select and copy the text instead.", "error");
      }
    });
    instance.root.querySelector("[data-download]").addEventListener("click", () => {
      downloadJSON(filename, data);
      toast(`${filename} downloaded.`, "success");
    });
  };

  const setBusy = (button, busy, label) => {
    if (!button) return;
    if (busy) {
      button.dataset.label = button.innerHTML;
      button.disabled = true;
      button.innerHTML = `<span class="spinner"></span>${esc(label || "Working…")}`;
    } else {
      button.disabled = false;
      if (button.dataset.label) button.innerHTML = button.dataset.label;
    }
  };

  const initials = (name) =>
    String(name ?? "")
      .split(/\s+/)
      .filter(Boolean)
      .slice(0, 2)
      .map((part) => part[0]?.toUpperCase() || "")
      .join("") || "?";

  const clamp = (value, min, max) => Math.min(max, Math.max(min, value));

  const intValue = (value, fallback = 0, min = 0, max = Number.MAX_SAFE_INTEGER) => {
    const number = Number.parseInt(value, 10);
    if (!Number.isFinite(number)) return fallback;
    return clamp(number, min, max);
  };

  return {
    icon,
    esc,
    clone,
    slugify,
    uniqueId,
    resolveAssetPath,
    downloadJSON,
    readJSONFile,
    pickJSON,
    toast,
    modal,
    confirm,
    jsonPreview,
    setBusy,
    initials,
    clamp,
    intValue
  };
})();
