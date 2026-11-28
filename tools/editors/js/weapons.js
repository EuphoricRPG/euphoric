/* Weapons editor — edits the "weapons" section of data/items.json. */
window.Forge = window.Forge || {};

Forge.WeaponsEditor = (() => {
  const UI = Forge.UI;
  let root;
  let items = Forge.Store.items;
  let selectedId = null;
  let filter = "";
  let listEl;
  let formEl;
  let searchEl;
  let headingEl;
  let statusEl;
  let previewEl;
  let countEl;

  const weaponEntries = () =>
    items.weapons && typeof items.weapons === "object" ? Object.entries(items.weapons) : [];

  const selectedWeapon = () => (items.weapons || {})[selectedId] || null;

  const ensureSelection = () => {
    const ids = weaponEntries().map(([id]) => id);
    if (!ids.includes(selectedId)) selectedId = ids[0] || null;
  };

  const template = () => `
    <section class="tool-view" data-tool-view="weapons">
      <div class="editor-grid">
        <aside class="sidebar">
          <div class="sidebar__head">
            <div>
              <p class="eyebrow">Equipment</p>
              <h1>Weapons</h1>
            </div>
            <span class="count-badge" data-count>0</span>
          </div>
          <button class="button button--gold button--wide" type="button" data-add>
            ${UI.icon("plus")} New weapon
          </button>
          <label class="search-field">
            <span class="search-field__icon">${UI.icon("search")}</span>
            <input type="search" placeholder="Filter weapons…" autocomplete="off" data-search>
          </label>
          <div class="sidebar__scroll" data-list></div>
          <div class="sidebar__foot">
            <button class="button button--ghost button--wide" type="button" data-import>
              ${UI.icon("upload")} Import items.json
            </button>
            <p>Armor, helms, shields, and every other item category are preserved on export.</p>
          </div>
        </aside>

        <div class="workspace">
          <header class="toolbar">
            <div class="toolbar__title">
              <p class="eyebrow">Weapon editor</p>
              <h2 data-heading>Select a weapon</h2>
            </div>
            <div class="toolbar__actions">
              <button class="button button--ghost" type="button" data-view>
                ${UI.icon("scroll")} View JSON
              </button>
              <button class="button button--gold" type="button" data-export>
                ${UI.icon("download")} Download items.json
              </button>
            </div>
          </header>

          <div class="workspace__scroll">
            <div class="weapon-layout">
              <div class="panel weapon-form-panel" data-form-host></div>
              <aside class="weapon-preview" data-preview></aside>
            </div>
          </div>

          <footer class="statusbar">
            <span class="statusbar__state" data-status></span>
            <span class="statusbar__hint">Changes live in the browser until you export.</span>
          </footer>
        </div>
      </div>
    </section>`;

  const addItemMarkup = (id, weapon) => {
    const damage = Number(weapon.damage) || 0;
    const range = Number(weapon.range) || 1;
    return `
      <button class="list-item ${id === selectedId ? "is-selected" : ""}" type="button" data-id="${UI.esc(id)}">
        <span class="list-item__glyph">${UI.icon("sword")}</span>
        <span class="list-item__body">
          <span class="list-item__name">${UI.esc(weapon.name || id)}</span>
          <span class="list-item__meta">${UI.esc(id)}</span>
        </span>
        <span class="list-item__side">
          <span class="mini-stat"><b>${damage}</b> dmg</span>
          <span class="mini-stat">${range} rng</span>
        </span>
      </button>`;
  };

  const renderList = () => {
    const all = weaponEntries();
    const term = filter.trim().toLowerCase();
    const visible = all.filter(([id, weapon]) => {
      if (!term) return true;
      return id.toLowerCase().includes(term) || String(weapon.name || "").toLowerCase().includes(term);
    });

    countEl.textContent = all.length;
    if (!all.length) {
      listEl.innerHTML = `<div class="empty-state empty-state--compact">
        <span class="empty-state__icon">${UI.icon("sword")}</span>
        <p>No weapons yet.</p>
        <button class="button button--ghost button--small" type="button" data-add-inline>Add one</button>
      </div>`;
      return;
    }

    listEl.innerHTML = visible.length
      ? visible.map(([id, weapon]) => addItemMarkup(id, weapon)).join("")
      : `<div class="empty-state empty-state--compact"><p>Nothing matches “${UI.esc(filter)}”.</p></div>`;
  };

  const renderForm = () => {
    const weapon = selectedWeapon();
    if (!weapon) {
      formEl.innerHTML = `<div class="empty-state empty-state--tall">
        <span class="empty-state__icon">${UI.icon("sword")}</span>
        <h3>No weapon selected</h3>
        <p>Create a weapon or import an existing <code>items.json</code> to begin.</p>
        <button class="button button--gold" type="button" data-add-inline>New weapon</button>
      </div>`;
      headingEl.textContent = "No weapon selected";
      return;
    }

    const defense = Number(weapon.defense) || 0;
    formEl.innerHTML = `
      <div class="panel__head">
        <div>
          <p class="eyebrow">Definition</p>
          <h3>${UI.esc(weapon.name || selectedId)}</h3>
        </div>
        <span class="badge badge--gold">weapon</span>
      </div>
      <form class="form-body" data-form autocomplete="off">
        <section class="form-section">
          <div class="form-section__head">
            <h4>Identity</h4>
            <p>The key is how combat and shops refer to this weapon.</p>
          </div>
          <div class="form-grid form-grid--3">
            <label class="field">
              <span class="field__label">Identifier</span>
              <input class="input input--mono" data-field="id" value="${UI.esc(selectedId)}" spellcheck="false">
              <span class="field__hint">Unique, lowercase key.</span>
            </label>
            <label class="field">
              <span class="field__label">Display name</span>
              <input class="input" data-field="name" value="${UI.esc(weapon.name || "")}" placeholder="Weapon name">
              <span class="field__hint">Shown in shops and inventory.</span>
            </label>
            <label class="field">
              <span class="field__label">Price <span class="field__unit">gp</span></span>
              <input class="input" type="number" min="0" step="1" data-field="price" value="${Number(weapon.price) || 0}">
              <span class="field__hint">0 makes it unsellable.</span>
            </label>
          </div>
          <label class="field field--description">
            <span class="field__label">Description</span>
            <textarea class="textarea textarea--compact" rows="3" data-field="description" placeholder="What does this weapon look like, and what is its story?">${UI.esc(weapon.description || "")}</textarea>
            <span class="field__hint">Shown in shops, inventory, and the weapon field notes.</span>
          </label>
        </section>

        <section class="form-section">
          <div class="form-section__head">
            <h4>Combat profile</h4>
            <p>Damage is added to the wielder's attack roll.</p>
          </div>
          <div class="stat-input-grid">
            <label class="stat-input">
              <span class="stat-input__label">Damage</span>
              <input class="stat-input__value" type="number" min="0" step="1" data-field="damage" value="${Number(weapon.damage) || 0}">
              <span class="stat-input__hint">Base damage bonus</span>
            </label>
            <label class="stat-input">
              <span class="stat-input__label">Range</span>
              <input class="stat-input__value" type="number" min="1" step="1" data-field="range" value="${Number(weapon.range) || 1}">
              <span class="stat-input__hint">Tiles reachable</span>
            </label>
            <label class="stat-input">
              <span class="stat-input__label">Defense</span>
              <input class="stat-input__value" type="number" min="0" step="1" data-field="defense" value="${defense}">
              <span class="stat-input__hint">Optional armor bonus</span>
            </label>
          </div>

          <div class="toggle-grid">
            <label class="toggle">
              <input type="checkbox" data-field="two_handed" ${weapon.two_handed ? "checked" : ""}>
              <span class="toggle__track" aria-hidden="true"><span></span></span>
              <span class="toggle__copy">
                <strong>Two-handed</strong>
                <small>Occupies both weapon slots.</small>
              </span>
            </label>
            <label class="toggle">
              <input type="checkbox" data-field="consumable" ${weapon.consumable ? "checked" : ""}>
              <span class="toggle__track" aria-hidden="true"><span></span></span>
              <span class="toggle__copy">
                <strong>Consumable</strong>
                <small>Destroyed after a single use.</small>
              </span>
            </label>
          </div>
        </section>

        <div class="form-actions">
          <button class="button button--ghost button--small" type="button" data-duplicate>
            ${UI.icon("duplicate")} Duplicate
          </button>
          <button class="button button--danger-ghost button--small" type="button" data-delete>
            ${UI.icon("trash")} Delete weapon
          </button>
        </div>
      </form>`;
    headingEl.textContent = weapon.name || selectedId;
  };

  const renderPreview = () => {
    const weapon = selectedWeapon();
    if (!weapon) {
      previewEl.innerHTML = `
        <div class="preview-empty">
          <div class="preview-empty__sigil">${UI.icon("sword")}</div>
          <p>Weapon field notes appear here.</p>
        </div>`;
      return;
    }
    const all = weaponEntries().map(([, entry]) => Number(entry.damage) || 0);
    const maxDamage = Math.max(1, ...all);
    const damage = Number(weapon.damage) || 0;
    const range = Number(weapon.range) || 1;
    const defense = Number(weapon.defense) || 0;
    const price = Number(weapon.price) || 0;
    const pct = Math.max(2, Math.min(100, (damage / maxDamage) * 100));

    previewEl.innerHTML = `
      <div class="preview-emblem">${UI.icon("sword")}</div>
      <p class="eyebrow">Field notes</p>
      <h3 class="preview-title">${UI.esc(weapon.name || selectedId)}</h3>
      <p class="preview-description">${UI.esc(weapon.description || "No description has been written for this weapon yet.")}</p>
      <div class="tag-row">
        <span class="badge">${defense ? "Armored" : "Standard"}</span>
        ${weapon.two_handed ? '<span class="badge badge--gold">Two-handed</span>' : ""}
        ${weapon.consumable ? '<span class="badge badge--red">Consumable</span>' : ""}
        ${range > 1 ? '<span class="badge">Ranged</span>' : ""}
      </div>
      <div class="damage-meter">
        <div class="damage-meter__head">
          <span>Damage</span>
          <strong>${damage}</strong>
        </div>
        <div class="meter"><span style="width:${pct}%"></span></div>
        <div class="damage-meter__foot"><span>0</span><span>Strongest ${maxDamage}</span></div>
      </div>
      <dl class="fact-list">
        <div><dt>Damage</dt><dd>${damage}</dd></div>
        <div><dt>Range</dt><dd>${range} ${range === 1 ? "tile" : "tiles"}</dd></div>
        <div><dt>Defense</dt><dd>+${defense}</dd></div>
        <div><dt>Price</dt><dd>${price} <span>gp</span></dd></div>
      </dl>
      <div class="preview-callout">
        ${UI.icon("spark")}
        <p>Exporting writes <code>items.json</code> with this weapon inside the <code>weapons</code> category.</p>
      </div>`;
  };

  const renderStatus = () => {
    const weapon = selectedWeapon();
    if (!weapon) {
      statusEl.innerHTML = `<span class="status-dot status-dot--idle"></span>${weaponEntries().length ? "Choose a weapon to edit" : "No weapons in document"}`;
      return;
    }
    const problems = [];
    if (!String(weapon.name || "").trim()) problems.push("display name is empty");
    if (!/^[a-z0-9_]+$/.test(selectedId)) problems.push("identifier is not a valid key");
    if (Number(weapon.range) < 1) problems.push("range must be at least 1");
    if (problems.length) {
      statusEl.innerHTML = `<span class="status-dot status-dot--warn"></span>${UI.esc(problems.join(" · "))}`;
    } else {
      statusEl.innerHTML = `<span class="status-dot status-dot--ok"></span>${weaponEntries().length} weapon${weaponEntries().length === 1 ? "" : "s"} ready to export`;
    }
  };

  const renderAll = () => {
    ensureSelection();
    renderList();
    renderForm();
    renderPreview();
    renderStatus();
  };

  const emitItems = () => Forge.Store.emit("items:changed", items);

  const select = (id) => {
    if (!items.weapons?.[id]) return;
    selectedId = id;
    renderAll();
  };

  const addWeapon = () => {
    items.weapons = items.weapons || {};
    const id = UI.uniqueId("new_weapon", Object.keys(items.weapons));
    items.weapons[id] = {
      name: "New Weapon",
      description: "A newly forged weapon awaiting its story.",
      damage: 1,
      range: 1,
      slot: "weapon",
      price: 0,
      two_handed: false
    };
    selectedId = id;
    filter = "";
    if (searchEl) searchEl.value = "";
    emitItems();
    renderAll();
    formEl.querySelector('[data-field="name"]')?.focus();
    formEl.querySelector('[data-field="name"]')?.select();
    UI.toast("New weapon added.", "success");
  };

  const duplicateWeapon = () => {
    const weapon = selectedWeapon();
    if (!weapon) return;
    const id = UI.uniqueId(`${selectedId}_copy`, Object.keys(items.weapons));
    const copy = UI.clone(weapon);
    copy.name = `${weapon.name || selectedId} Copy`;
    items.weapons[id] = copy;
    selectedId = id;
    emitItems();
    renderAll();
    UI.toast("Weapon duplicated.", "success");
  };

  const deleteWeapon = async () => {
    const weapon = selectedWeapon();
    if (!weapon) return;
    const confirmed = await UI.confirm({
      title: "Delete weapon?",
      message: `“${weapon.name || selectedId}” will be removed from the export. This cannot be undone.`,
      confirmLabel: "Delete weapon",
      danger: true
    });
    if (!confirmed) return;
    delete items.weapons[selectedId];
    selectedId = Object.keys(items.weapons)[0] || null;
    emitItems();
    renderAll();
    UI.toast("Weapon deleted.", "success");
  };

  const commitId = (input) => {
    const oldId = selectedId;
    const nextId = UI.slugify(input.value, oldId);
    if (nextId === oldId) {
      input.value = oldId;
      return;
    }
    if (items.weapons[nextId]) {
      UI.toast(`The identifier “${nextId}” is already in use.`, "error");
      input.value = oldId;
      return;
    }
    const entries = Object.entries(items.weapons).map(([id, value]) =>
      id === oldId ? [nextId, value] : [id, value]
    );
    items.weapons = Object.fromEntries(entries);
    selectedId = nextId;
    emitItems();
    renderAll();
    UI.toast(`Renamed to “${nextId}”.`, "success");
  };

  const setField = (field, input) => {
    const weapon = selectedWeapon();
    if (!weapon) return;
    switch (field) {
      case "id":
        return;
      case "name":
        weapon.name = input.value;
        headingEl.textContent = weapon.name || selectedId;
        break;
      case "description":
        weapon.description = input.value;
        break;
      case "price":
        weapon.price = UI.intValue(input.value, 0, 0);
        break;
      case "damage":
        weapon.damage = UI.intValue(input.value, 0, 0);
        break;
      case "range":
        weapon.range = Math.max(1, UI.intValue(input.value, 1, 1));
        break;
      case "defense": {
        const value = UI.intValue(input.value, 0, 0);
        if (value > 0) weapon.defense = value;
        else delete weapon.defense;
        break;
      }
      case "two_handed":
        weapon.two_handed = input.checked;
        break;
      case "consumable":
        if (input.checked) weapon.consumable = true;
        else delete weapon.consumable;
        break;
      default:
        break;
    }
    emitItems();
    renderList();
    renderPreview();
    renderStatus();
    const title = formEl.querySelector(".panel__head h3");
    if (title) title.textContent = weapon.name || selectedId;
  };

  const exportItems = () => {
    UI.downloadJSON("items.json", items);
    UI.toast("items.json downloaded.", "success");
  };

  const importItems = () => {
    UI.pickJSON((data, file) => {
      if (
        !data ||
        typeof data !== "object" ||
        Array.isArray(data) ||
        !data.weapons ||
        typeof data.weapons !== "object" ||
        Array.isArray(data.weapons)
      ) {
        UI.toast("Expected an items file with a top-level “weapons” object.", "error");
        return;
      }
      const count = Object.keys(data.weapons).length;
      UI.confirm({
        title: "Import item data?",
        message: `Load ${count} weapon${count === 1 ? "" : "s"} from ${file.name}? This replaces the current weapons document.`,
        confirmLabel: "Import"
      }).then((confirmed) => {
        if (!confirmed) return;
        items = data;
        Forge.Store.replaceItems(data);
        selectedId = Object.keys(items.weapons)[0] || null;
        filter = "";
        if (searchEl) searchEl.value = "";
        renderAll();
        UI.toast(`Imported ${count} weapons from ${file.name}.`, "success");
      });
    });
  };

  const bind = () => {
    root.querySelector("[data-add]").addEventListener("click", addWeapon);
    root.querySelector("[data-import]").addEventListener("click", importItems);
    root.querySelector("[data-export]").addEventListener("click", exportItems);
    root.querySelector("[data-view]").addEventListener("click", () =>
      UI.jsonPreview("Weapons — items.json", "items.json", items)
    );

    listEl.addEventListener("click", (event) => {
      if (event.target.closest("[data-add-inline]")) {
        addWeapon();
        return;
      }
      const item = event.target.closest("[data-id]");
      if (item) select(item.dataset.id);
    });

    searchEl.addEventListener("input", () => {
      filter = searchEl.value;
      renderList();
    });

    formEl.addEventListener("click", (event) => {
      if (event.target.closest("[data-add-inline]")) addWeapon();
      else if (event.target.closest("[data-duplicate]")) duplicateWeapon();
      else if (event.target.closest("[data-delete]")) deleteWeapon();
    });

    formEl.addEventListener("input", (event) => {
      const input = event.target.closest("[data-field]");
      if (!input || !formEl.contains(input)) return;
      setField(input.dataset.field, input);
    });

    formEl.addEventListener("change", (event) => {
      const input = event.target.closest("[data-field]");
      if (!input) return;
      if (input.dataset.field === "id") {
        commitId(input);
        return;
      }
      if (["price", "damage", "range", "defense"].includes(input.dataset.field)) {
        const weapon = selectedWeapon();
        if (!weapon) return;
        const key = input.dataset.field;
        if (key === "defense") input.value = Number(weapon.defense) || 0;
        else input.value = Number(weapon[key]) || 0;
      }
    });
  };

  const mount = (container) => {
    root = container;
    items = Forge.Store.items;
    root.innerHTML = template();
    listEl = root.querySelector("[data-list]");
    formEl = root.querySelector("[data-form-host]");
    searchEl = root.querySelector("[data-search]");
    headingEl = root.querySelector("[data-heading]");
    statusEl = root.querySelector("[data-status]");
    previewEl = root.querySelector("[data-preview]");
    countEl = root.querySelector("[data-count]");
    bind();
    ensureSelection();
    renderAll();
    return { refresh: renderAll };
  };

  return { mount };
})();
