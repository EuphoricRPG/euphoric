/* Application shell: mounts each editor once and handles tab navigation. */
window.Forge = window.Forge || {};

Forge.App = (() => {
  const UI = Forge.UI;
  const EDITORS = [
    { id: "weapons", factory: Forge.WeaponsEditor },
    { id: "dialogs", factory: Forge.DialogsEditor },
    { id: "monsters", factory: Forge.MonstersEditor }
  ];
  const instances = new Map();
  const pages = new Map();
  let activeId = null;
  const host = () => document.getElementById("tool-host");

  const setActive = (id, { updateHash = true } = {}) => {
    if (!EDITORS.some((editor) => editor.id === id)) id = EDITORS[0].id;
    if (activeId === id) {
      instances.get(id)?.refresh?.();
      return;
    }
    activeId = id;
    for (const [pageId, page] of pages) {
      const active = pageId === id;
      page.hidden = !active;
      page.classList.toggle("is-active", active);
    }
    for (const tab of document.querySelectorAll("[data-tool]")) {
      const active = tab.dataset.tool === id;
      tab.setAttribute("aria-selected", String(active));
      tab.tabIndex = active ? 0 : -1;
    }
    instances.get(id)?.refresh?.();
    if (updateHash && location.hash !== `#${id}`) {
      history.replaceState(null, "", `#${id}`);
    }
    window.scrollTo({ top: 0, behavior: "instant" });
    document.title = `Euphoric · ${id === "dialogs" ? "Dialog Trees" : id[0].toUpperCase() + id.slice(1)}`;
  };

  const mountEditors = () => {
    const container = host();
    for (const editor of EDITORS) {
      const page = document.createElement("div");
      page.className = "tool-page";
      page.dataset.page = editor.id;
      page.hidden = true;
      page.setAttribute("role", "tabpanel");
      page.setAttribute("aria-label", editor.id[0].toUpperCase() + editor.id.slice(1));
      container.appendChild(page);
      pages.set(editor.id, page);
      try {
        const instance = editor.factory.mount(page);
        instances.set(editor.id, instance);
      } catch (error) {
        console.error(`Failed to mount ${editor.id} editor`, error);
        page.innerHTML = `<div class="mount-error">
          <p class="eyebrow">Editor failed to load</p>
          <h2>${UI.esc(editor.id)} editor could not start</h2>
          <pre>${UI.esc(error?.stack || error?.message || String(error))}</pre>
        </div>`;
      }
    }
  };

  const bindNav = () => {
    for (const tab of document.querySelectorAll("[data-tool]")) {
      tab.addEventListener("click", () => setActive(tab.dataset.tool));
    }

    for (const iconHost of document.querySelectorAll("[data-icon]")) {
      iconHost.innerHTML = UI.icon(iconHost.dataset.icon);
    }

    document.querySelector("[data-home]")?.addEventListener("click", (event) => {
      event.preventDefault();
      setActive("weapons");
    });

    window.addEventListener("hashchange", () => {
      setActive(location.hash.slice(1) || "weapons");
    });

    document.addEventListener("keydown", (event) => {
      if (event.metaKey || event.ctrlKey || event.altKey) return;
      const target = event.target;
      if (target.matches("input, textarea, select, [contenteditable=true]")) return;
      if (event.key === "1" || event.key === "2" || event.key === "3") {
        event.preventDefault();
        setActive(EDITORS[Number(event.key) - 1].id);
      }
    });
  };

  const init = () => {
    mountEditors();
    bindNav();
    const initial = location.hash.slice(1);
    setActive(EDITORS.some((editor) => editor.id === initial) ? initial : "weapons");
    window.Forge.app = {
      activate: setActive,
      store: Forge.Store,
      editors: instances
    };
  };

  return { init, setActive };
})();

document.addEventListener("DOMContentLoaded", () => Forge.App.init());
