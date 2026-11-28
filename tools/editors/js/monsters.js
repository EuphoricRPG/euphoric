/* Monster editor — edits data/enemies.json using STR / DEX / CON. */
window.Forge = window.Forge || {};

Forge.MonstersEditor = (() => {
  const UI = Forge.UI;
  const DEFAULTS = () => ({
    name: "New Monster",
    description: "A newly discovered creature awaiting a proper field note.",
    str: 3,
    dex: 1,
    con: 4,
    weapon: "sword",
    xp: 1,
    image: "",
    source: "Custom",
    category: "Custom"
  });

  let root;
  let enemies = Forge.Store.enemies;
  let selectedId = null;
  let filter = "";
  let sourceFilter = "all";
  let listEl;
  let formEl;
  let asideEl;
  let searchEl;
  let headingEl;
  let statusEl;
  let countEl;
  let unsubscribeItems = null;

  const entries = () => (enemies && typeof enemies === "object" ? Object.entries(enemies) : []);
  const selected = () => (enemies || {})[selectedId] || null;

  const statInt = (value, fallback, min = 0, max = 99) => {
    const parsed = Number.parseInt(value, 10);
    if (!Number.isFinite(parsed)) return fallback;
    return UI.clamp(parsed, min, max);
  };

  const conFromLegacy = (monster) => {
    const hpCon = Number(monster.hp) > 0 ? Math.round(Number(monster.hp) / 3) : 1;
    const defenseCon = Number(monster.defense) > 0 ? Number(monster.defense) * 3 : 1;
    return Math.max(1, hpCon, defenseCon);
  };

  const normalizeMonster = (raw, fallbackId) => {
    const monster = raw && typeof raw === "object" && !Array.isArray(raw) ? UI.clone(raw) : {};
    monster.str = statInt(monster.str ?? monster.attack, 3, 0);
    monster.dex = statInt(monster.dex, 0, 0);
    monster.con = statInt(monster.con, conFromLegacy(monster), 1);
    monster.name = String(monster.name || fallbackId || "Monster");
    monster.description = String(monster.description || "");
    monster.weapon = String(monster.weapon || "sword");
    monster.xp = statInt(monster.xp, 1, 0, 99999);
    monster.image = String(monster.image || "");
    monster.source = String(monster.source || "Custom");
    monster.category = String(monster.category || "Custom");
    monster.special = String(monster.special || "");
    // The new schema is canonical. Legacy combat fields are derived at runtime.
    delete monster.hp;
    delete monster.attack;
    delete monster.defense;
    return monster;
  };

  const derive = (monster) => {
    const con = statInt(monster?.con, 1, 1);
    const str = statInt(monster?.str, 0);
    const dex = statInt(monster?.dex, 0);
    return {
      hp: con * 3,
      attack: str,
      defense: Math.floor(con / 3),
      initiative: dex
    };
  };

  const ensureSelection = () => {
    const ids = entries().map(([id]) => id);
    if (!ids.includes(selectedId)) selectedId = ids[0] || null;
  };

  const weaponOptions = (current) => {
    const options = [];
    const seen = new Set();
    for (const [id, item] of Object.entries(Forge.Store.items?.weapons || {})) {
      seen.add(id);
      options.push({ id, label: item.name || id });
    }
    if (current && !seen.has(current)) options.push({ id: current, label: `${current} (missing item)` });
    return options;
  };

  const template = () => `
    <section class="tool-view" data-tool-view="monsters">
      <div class="editor-grid">
        <aside class="sidebar">
          <div class="sidebar__head">
            <div>
              <p class="eyebrow">Bestiary</p>
              <h1>Monsters</h1>
            </div>
            <span class="count-badge" data-count>0</span>
          </div>
          <button class="button button--gold button--wide" type="button" data-add>
            ${UI.icon("plus")} New monster
          </button>
          <label class="search-field">
            <span class="search-field__icon">${UI.icon("search")}</span>
            <input type="search" placeholder="Filter monsters…" autocomplete="off" data-search>
          </label>
          <div class="source-filters" role="group" aria-label="Filter by source">
            <button class="filter-chip is-active" type="button" data-source-filter="all">All</button>
            <button class="filter-chip" type="button" data-source-filter="u4">U4</button>
            <button class="filter-chip" type="button" data-source-filter="u5">U5</button>
            <button class="filter-chip" type="button" data-source-filter="custom">Custom</button>
          </div>
          <div class="sidebar__scroll" data-list></div>
          <div class="sidebar__foot">
            <button class="button button--ghost button--wide" type="button" data-import>
              ${UI.icon("upload")} Import enemies.json
            </button>
            <p>Complete Ultima IV and Ultima V bestiary plus the original Euphoric roster. Legacy HP / attack / defense values convert to STR, DEX, and CON.</p>
          </div>
        </aside>

        <div class="workspace">
          <header class="toolbar">
            <div class="toolbar__title">
              <p class="eyebrow">Monster editor</p>
              <h2 data-heading>Select a monster</h2>
            </div>
            <div class="toolbar__actions">
              <button class="button button--ghost" type="button" data-view>
                ${UI.icon("scroll")} View JSON
              </button>
              <button class="button button--gold" type="button" data-export>
                ${UI.icon("download")} Download enemies.json
              </button>
            </div>
          </header>

          <div class="workspace__scroll">
            <div class="monster-layout">
              <div class="panel monster-form-panel" data-form-host></div>
              <aside class="monster-aside" data-aside></aside>
            </div>
          </div>

          <footer class="statusbar">
            <span class="statusbar__state" data-status></span>
            <span class="statusbar__hint">STR feeds attack · CON feeds HP and defense · DEX feeds initiative.</span>
          </footer>
        </div>
      </div>
    </section>`;

  const matchesSource = (monster) => {
    if (sourceFilter === "all") return true;
    const source = String(monster.source || "");
    if (sourceFilter === "u4") return source === "Ultima IV";
    if (sourceFilter === "u5") return source === "Ultima V";
    return source === "Euphoric" || !source || source === "Custom";
  };

  const sourceLabel = (monster) => {
    const source = String(monster.source || "Custom");
    const category = String(monster.category || "Custom");
    return `${source} · ${category}`;
  };

  const renderList = () => {
    const all = entries();
    const term = filter.trim().toLowerCase();
    const visible = all.filter(([id, monster]) => {
      if (!matchesSource(monster)) return false;
      if (!term) return true;
      const haystack = [
        id,
        monster.name,
        monster.source,
        monster.category,
        monster.special,
        monster.description
      ]
        .join(" ")
        .toLowerCase();
      return haystack.includes(term);
    });
    countEl.textContent = all.length;

    if (!all.length) {
      listEl.innerHTML = `<div class="empty-state empty-state--compact">
        <span class="empty-state__icon">${UI.icon("monster")}</span>
        <p>No monsters yet.</p>
        <button class="button button--ghost button--small" type="button" data-add-inline>Add one</button>
      </div>`;
      return;
    }

    listEl.innerHTML = visible.length
      ? visible
          .map(([id, monster]) => {
            const combat = derive(monster);
            return `
              <button class="list-item list-item--portrait ${id === selectedId ? "is-selected" : ""}" type="button" data-id="${UI.esc(id)}">
                <span class="list-item__portrait">
                  <span class="portrait-fallback">${UI.esc(UI.initials(monster.name || id))}</span>
                  ${
                    monster.image
                      ? `<img src="${UI.esc(UI.resolveAssetPath(monster.image))}" alt="" loading="lazy" data-thumb>`
                      : ""
                  }
                </span>
                <span class="list-item__body">
                  <span class="list-item__name">${UI.esc(monster.name || id)}</span>
                  <span class="list-item__meta" title="${UI.esc(sourceLabel(monster))}">${UI.esc(sourceLabel(monster))}</span>
                </span>
                <span class="list-item__side">
                  <span class="mini-stat"><b>${combat.hp}</b> hp</span>
                  <span class="mini-stat">${combat.attack} atk</span>
                </span>
              </button>`;
          })
          .join("")
      : `<div class="empty-state empty-state--compact"><p>Nothing matches this filter.</p></div>`;

    listEl.querySelectorAll("img[data-thumb]").forEach((img) => {
      img.addEventListener("error", () => {
        img.style.display = "none";
      });
    });
  };

  const renderForm = () => {
    const monster = selected();
    if (!monster) {
      formEl.innerHTML = `<div class="empty-state empty-state--tall">
        <span class="empty-state__icon">${UI.icon("monster")}</span>
        <h3>No monster selected</h3>
        <p>Create a creature or import an existing <code>enemies.json</code> to begin.</p>
        <button class="button button--gold" type="button" data-add-inline>New monster</button>
      </div>`;
      headingEl.textContent = "No monster selected";
      return;
    }

    const combat = derive(monster);
    formEl.innerHTML = `
      <div class="panel__head">
        <div>
          <p class="eyebrow">Definition</p>
          <h3>${UI.esc(monster.name || selectedId)}</h3>
        </div>
        <div class="badge-cluster">
          <span class="badge badge--gold">monster</span>
          <span class="badge">${UI.esc(monster.source || "Custom")}</span>
          <span class="badge">${UI.esc(monster.category || "Custom")}</span>
        </div>
      </div>
      <form class="form-body" data-form autocomplete="off">
        <section class="form-section">
          <div class="form-section__head">
            <h4>Identity</h4>
            <p>How the bestiary and encounter tables refer to this creature.</p>
          </div>
          <div class="form-grid form-grid--2">
            <label class="field">
              <span class="field__label">Identifier</span>
              <input class="input input--mono" data-field="id" value="${UI.esc(selectedId)}" spellcheck="false">
              <span class="field__hint">Unique key used by encounters.</span>
            </label>
            <label class="field">
              <span class="field__label">Display name</span>
              <input class="input" data-field="name" value="${UI.esc(monster.name || "")}" placeholder="Monster name">
              <span class="field__hint">Shown above the combat sprite.</span>
            </label>
            <label class="field">
              <span class="field__label">Weapon</span>
              <select class="select" data-field="weapon">
                ${weaponOptions(monster.weapon)
                  .map(
                    (option) =>
                      `<option value="${UI.esc(option.id)}" ${option.id === monster.weapon ? "selected" : ""}>${UI.esc(option.label)}</option>`
                  )
                  .join("")}
              </select>
              <span class="field__hint">Determines attack range in combat.</span>
            </label>
            <label class="field">
              <span class="field__label">Experience <span class="field__unit">xp</span></span>
              <input class="input" type="number" min="0" max="99999" step="1" data-field="xp" value="${combatInt(monster.xp, 0)}">
              <span class="field__hint">Awarded when defeated.</span>
            </label>
          </div>
          <label class="field field--description">
            <span class="field__label">Description</span>
            <textarea class="textarea textarea--compact" rows="4" data-field="description" placeholder="Describe this creature's appearance, habits, and reputation.">${UI.esc(monster.description || "")}</textarea>
            <span class="field__hint">The lore shown in the bestiary and combat field notes.</span>
          </label>
          ${
            monster.special
              ? `<div class="source-note">
                  <span class="source-note__label">Bestiary note</span>
                  <p>${UI.esc(monster.special)}</p>
                </div>`
              : ""
          }
        </section>

        <section class="form-section">
          <div class="form-section__head">
            <h4>Ability scores</h4>
            <p>Three numbers that define how this monster fights and survives.</p>
          </div>
          <div class="stat-grid">
            ${statCard("str", "STR", "Strength", monster.str, "Attack power", "stat-card--ember")}
            ${statCard("dex", "DEX", "Dexterity", monster.dex, "Initiative modifier", "stat-card--wind")}
            ${statCard("con", "CON", "Constitution", monster.con, "Hit points and grit", "stat-card--iron")}
          </div>
          <div class="derived-strip">
            <div><span>Max HP</span><strong>${combat.hp}</strong><small>CON × 3</small></div>
            <div><span>Attack</span><strong>${combat.attack}</strong><small>STR</small></div>
            <div><span>Defense</span><strong>${combat.defense}</strong><small>CON ÷ 3</small></div>
            <div><span>Initiative</span><strong>+${combat.initiative}</strong><small>DEX</small></div>
          </div>
        </section>

        <div class="form-actions">
          <button class="button button--ghost button--small" type="button" data-duplicate>
            ${UI.icon("duplicate")} Duplicate
          </button>
          <button class="button button--danger-ghost button--small" type="button" data-delete>
            ${UI.icon("trash")} Delete monster
          </button>
        </div>
      </form>`;
    headingEl.textContent = monster.name || selectedId;
  };

  const combatInt = (value, fallback) => {
    const parsed = Number.parseInt(value, 10);
    return Number.isFinite(parsed) ? parsed : fallback;
  };

  const statCard = (field, short, label, value, hint, tone) => `
    <div class="stat-card ${tone}">
      <div class="stat-card__head">
        <span class="stat-card__short">${short}</span>
        <span class="stat-card__label">${label}</span>
      </div>
      <div class="stat-card__control">
        <input class="stat-card__number" type="number" min="${field === "con" ? 1 : 0}" max="99" step="1" data-field="${field}" value="${statInt(value, field === "con" ? 1 : 0, field === "con" ? 1 : 0)}">
      </div>
      <input class="range" type="range" min="${field === "con" ? 1 : 0}" max="50" step="1" data-field="${field}" value="${Math.min(50, statInt(value, field === "con" ? 1 : 0, field === "con" ? 1 : 0))}" aria-label="${label}">
      <p class="stat-card__hint">${hint}</p>
    </div>`;

  const renderAside = () => {
    const monster = selected();
    if (!monster) {
      asideEl.innerHTML = `<div class="preview-empty">
        <div class="preview-empty__sigil">${UI.icon("monster")}</div>
        <p>The creature's portrait and combat projection appear here.</p>
      </div>`;
      return;
    }
    const combat = derive(monster);
    asideEl.innerHTML = `
      <div class="sprite-card">
        <div class="sprite-frame" data-sprite-frame>
          <span class="sprite-frame__fallback" data-sprite-fallback>${UI.esc(UI.initials(monster.name || selectedId))}</span>
          ${monster.image ? `<img src="${UI.esc(UI.resolveAssetPath(monster.image))}" alt="Sprite preview for ${UI.esc(monster.name || selectedId)}" data-sprite-img>` : ""}
          <span class="sprite-frame__corner sprite-frame__corner--tl"></span>
          <span class="sprite-frame__corner sprite-frame__corner--tr"></span>
          <span class="sprite-frame__corner sprite-frame__corner--bl"></span>
          <span class="sprite-frame__corner sprite-frame__corner--br"></span>
        </div>
        <div class="sprite-card__head">
          <div>
            <p class="eyebrow">Sprite</p>
            <h3>${UI.esc(monster.name || selectedId)}</h3>
          </div>
          <button class="button button--ghost button--small" type="button" data-pick-sprite>
            ${UI.icon("image")} Choose
          </button>
        </div>
        <label class="field field--tight">
          <span class="field__label">Resource path</span>
          <input class="input input--mono input--small" data-field="image" value="${UI.esc(monster.image || "")}" placeholder="res://res/sprites/…" spellcheck="false">
        </label>
      </div>

      <div class="panel projection-card">
        <div class="panel__head panel__head--compact">
          <div>
            <p class="eyebrow">Derived values</p>
            <h3>Combat projection</h3>
          </div>
          <span class="badge">${UI.esc(monster.weapon || "unarmed")}</span>
        </div>
        <div class="projection-hero">
          <span>Max HP</span>
          <strong>${combat.hp}</strong>
          <div class="hp-pips" aria-hidden="true">${Array.from({ length: Math.min(12, Math.max(1, Math.ceil(combat.hp / 10))) }, () => "<i></i>").join("")}</div>
        </div>
        <div class="projection-grid">
          <div><span>Attack</span><strong>${combat.attack}</strong></div>
          <div><span>Defense</span><strong>${combat.defense}</strong></div>
          <div><span>Initiative</span><strong>+${combat.initiative}</strong></div>
          <div><span>XP reward</span><strong>${combatInt(monster.xp, 0)}</strong></div>
        </div>
        <div class="formula-note">
          ${UI.icon("spark")}
          <p>Combat reads these ability scores directly. Old files with <code>hp</code>, <code>attack</code>, or <code>defense</code> still load via runtime fallbacks.</p>
        </div>
      </div>`;
    wireSpritePreview();
  };

  const wireSpritePreview = () => {
    const img = asideEl.querySelector("[data-sprite-img]");
    const fallback = asideEl.querySelector("[data-sprite-fallback]");
    if (img) {
      img.addEventListener("load", () => {
        img.classList.add("is-loaded");
        fallback?.classList.add("is-hidden");
      });
      img.addEventListener("error", () => {
        img.remove();
        fallback?.classList.remove("is-hidden");
      });
    }
  };

  const renderStatus = () => {
    const monster = selected();
    if (!monster) {
      statusEl.innerHTML = `<span class="status-dot status-dot--idle"></span>${entries().length ? "Choose a monster to edit" : "No monsters in document"}`;
      return;
    }
    const problems = [];
    if (!String(monster.name || "").trim()) problems.push("display name is empty");
    if (!/^[a-z0-9_]+$/.test(selectedId)) problems.push("identifier is not a valid key");
    if (!monster.weapon) problems.push("no weapon assigned");
    if (problems.length) {
      statusEl.innerHTML = `<span class="status-dot status-dot--warn"></span>${UI.esc(problems.join(" · "))}`;
    } else {
      statusEl.innerHTML = `<span class="status-dot status-dot--ok"></span>${entries().length} monster${entries().length === 1 ? "" : "s"} ready to export`;
    }
  };

  const renderAll = () => {
    ensureSelection();
    renderList();
    renderForm();
    renderAside();
    renderStatus();
  };

  const select = (id) => {
    if (!enemies[id]) return;
    selectedId = id;
    renderAll();
  };

  const addMonster = () => {
    enemies = enemies || {};
    const id = UI.uniqueId("new_monster", Object.keys(enemies));
    const monster = DEFAULTS();
    monster.name = "New Monster";
    monster.image = "";
    enemies[id] = monster;
    selectedId = id;
    filter = "";
    if (searchEl) searchEl.value = "";
    renderAll();
    formEl.querySelector('[data-field="name"]')?.focus();
    formEl.querySelector('[data-field="name"]')?.select();
    UI.toast("New monster added.", "success");
  };

  const duplicateMonster = () => {
    const monster = selected();
    if (!monster) return;
    const id = UI.uniqueId(`${selectedId}_copy`, Object.keys(enemies));
    const copy = UI.clone(monster);
    copy.name = `${monster.name || selectedId} Copy`;
    enemies[id] = copy;
    selectedId = id;
    renderAll();
    UI.toast("Monster duplicated.", "success");
  };

  const deleteMonster = async () => {
    const monster = selected();
    if (!monster) return;
    const confirmed = await UI.confirm({
      title: "Delete monster?",
      message: `“${monster.name || selectedId}” will be removed from the bestiary. This cannot be undone.`,
      confirmLabel: "Delete monster",
      danger: true
    });
    if (!confirmed) return;
    delete enemies[selectedId];
    selectedId = Object.keys(enemies)[0] || null;
    renderAll();
    UI.toast("Monster deleted.", "success");
  };

  const commitId = (input) => {
    const oldId = selectedId;
    const nextId = UI.slugify(input.value, oldId);
    if (nextId === oldId) {
      input.value = oldId;
      return;
    }
    if (enemies[nextId]) {
      UI.toast(`The identifier “${nextId}” is already in use.`, "error");
      input.value = oldId;
      return;
    }
    const updated = Object.fromEntries(
      Object.entries(enemies).map(([id, value]) => (id === oldId ? [nextId, value] : [id, value]))
    );
    enemies = updated;
    Forge.Store.enemies = updated;
    selectedId = nextId;
    renderAll();
    UI.toast(`Renamed to “${nextId}”.`, "success");
  };

  const syncStatInputs = (field, value) => {
    root.querySelectorAll(`[data-field="${field}"]`).forEach((element) => {
      if (element.type === "number" || element.type === "range") element.value = value;
    });
  };

  const updateFormDerivedValues = () => {
    const monster = selected();
    if (!monster) return;
    const combat = derive(monster);
    const values = formEl.querySelectorAll(".derived-strip strong");
    if (values[0]) values[0].textContent = combat.hp;
    if (values[1]) values[1].textContent = combat.attack;
    if (values[2]) values[2].textContent = combat.defense;
    if (values[3]) values[3].textContent = `+${combat.initiative}`;
    const title = formEl.querySelector(".panel__head h3");
    if (title) title.textContent = monster.name || selectedId;
  };

  const updateAsideValues = () => {
    const monster = selected();
    if (!monster) return;
    const combat = derive(monster);
    const values = asideEl.querySelectorAll(".projection-hero strong, .projection-grid strong");
    if (values[0]) values[0].textContent = combat.hp;
    if (values[1]) values[1].textContent = combat.attack;
    if (values[2]) values[2].textContent = combat.defense;
    if (values[3]) values[3].textContent = `+${combat.initiative}`;
    if (values[4]) values[4].textContent = combatInt(monster.xp, 0);
    const pips = asideEl.querySelector(".hp-pips");
    if (pips) {
      pips.innerHTML = Array.from(
        { length: Math.min(12, Math.max(1, Math.ceil(combat.hp / 10))) },
        () => "<i></i>"
      ).join("");
    }
    const weaponBadge = asideEl.querySelector(".projection-card .badge");
    if (weaponBadge) weaponBadge.textContent = monster.weapon || "unarmed";
    const title = asideEl.querySelector(".sprite-card__head h3");
    if (title) title.textContent = monster.name || selectedId;
    const fallback = asideEl.querySelector("[data-sprite-fallback]");
    if (fallback) fallback.textContent = UI.initials(monster.name || selectedId);
  };

  const setField = (field, input) => {
    const monster = selected();
    if (!monster) return;
    switch (field) {
      case "id":
        return;
      case "name":
        monster.name = input.value;
        headingEl.textContent = monster.name || selectedId;
        break;
      case "description":
        monster.description = input.value;
        renderStatus();
        return;
      case "str":
        monster.str = statInt(input.value, 0, 0);
        syncStatInputs("str", monster.str);
        break;
      case "dex":
        monster.dex = statInt(input.value, 0, 0);
        syncStatInputs("dex", monster.dex);
        break;
      case "con":
        monster.con = statInt(input.value, 1, 1);
        syncStatInputs("con", monster.con);
        break;
      case "xp":
        monster.xp = statInt(input.value, 0, 0, 99999);
        break;
      case "weapon":
        monster.weapon = input.value;
        break;
      case "image":
        monster.image = input.value;
        updateSpriteFromField();
        break;
      default:
        break;
    }
    renderList();
    renderStatus();
    updateFormDerivedValues();
    updateAsideValues();
  };

  const updateSpriteFromField = () => {
    const monster = selected();
    if (!monster) return;
    const frame = asideEl.querySelector("[data-sprite-frame]");
    if (!frame) return;
    frame.querySelector("img")?.remove();
    const fallback = frame.querySelector("[data-sprite-fallback]");
    fallback?.classList.remove("is-hidden");
    if (monster.image) {
      const img = document.createElement("img");
      img.src = UI.resolveAssetPath(monster.image);
      img.alt = `Sprite preview for ${monster.name || selectedId}`;
      img.dataset.spriteImg = "";
      frame.insertBefore(img, fallback);
      wireSpritePreview();
    }
    renderList();
  };

  const exportEnemies = () => {
    UI.downloadJSON("enemies.json", enemies);
    UI.toast("enemies.json downloaded.", "success");
  };

  const importEnemies = () => {
    UI.pickJSON((data, file) => {
      if (!data || typeof data !== "object" || Array.isArray(data)) {
        UI.toast("Expected an enemies JSON object keyed by monster id.", "error");
        return;
      }
      const ids = Object.keys(data).filter((id) => data[id] && typeof data[id] === "object");
      if (!ids.length) {
        UI.toast("The enemies file did not contain any monster entries.", "error");
        return;
      }
      const count = ids.length;
      UI.confirm({
        title: "Import bestiary?",
        message: `Load ${count} monster${count === 1 ? "" : "s"} from ${file.name}? Legacy combat stats will be converted to STR / DEX / CON.`,
        confirmLabel: "Import"
      }).then((confirmed) => {
        if (!confirmed) return;
        const normalized = {};
        for (const id of ids) normalized[id] = normalizeMonster(data[id], id);
        enemies = normalized;
        Forge.Store.enemies = normalized;
        selectedId = Object.keys(enemies)[0] || null;
        filter = "";
        if (searchEl) searchEl.value = "";
        renderAll();
        UI.toast(`Imported ${count} monsters from ${file.name}.`, "success");
      });
    });
  };

  const openSpritePicker = () => {
    const monster = selected();
    if (!monster) return;
    let term = "";
    const all = Forge.spriteManifest || [];
    const instance = UI.modal({
      title: "Choose a sprite",
      subtitle: "Sprite library",
      wide: true,
      body: `
        <div class="sprite-picker">
          <label class="search-field search-field--modal">
            <span class="search-field__icon">${UI.icon("search")}</span>
            <input type="search" placeholder="Search ${all.length} sprites…" autocomplete="off" data-sprite-search>
          </label>
          <p class="sprite-picker__count" data-sprite-count></p>
          <div class="sprite-grid" data-sprite-grid></div>
        </div>`,
      footer: `<button class="button button--ghost" type="button" data-close>Cancel</button>`
    });
    instance.root.querySelector("[data-close]").addEventListener("click", instance.close);
    const grid = instance.root.querySelector("[data-sprite-grid]");
    const count = instance.root.querySelector("[data-sprite-count]");
    const search = instance.root.querySelector("[data-sprite-search]");

    const render = () => {
      const needle = term.trim().toLowerCase();
      const results = all.filter((path) => path.toLowerCase().includes(needle));
      count.textContent = `${results.length} sprite${results.length === 1 ? "" : "s"}${
        term ? ` matching “${term}”` : ""
      }`;
      grid.innerHTML = results.length
        ? results
            .map((path) => {
              const stem = path.split("/").pop()?.replace(/\.png$/i, "") || path;
              return `<button class="sprite-choice ${path === monster.image ? "is-selected" : ""}" type="button" data-sprite-path="${UI.esc(path)}" title="${UI.esc(path)}">
                <span class="sprite-choice__thumb"><img src="${UI.esc(UI.resolveAssetPath(path))}" alt="" loading="lazy"></span>
                <span class="sprite-choice__name">${UI.esc(stem)}</span>
              </button>`;
            })
            .join("")
        : `<div class="empty-state empty-state--compact"><p>No sprite matches that search.</p></div>`;
    };

    grid.addEventListener("click", (event) => {
      const choice = event.target.closest("[data-sprite-path]");
      if (!choice) return;
      monster.image = choice.dataset.spritePath;
      const field = asideEl.querySelector('[data-field="image"]');
      if (field) field.value = monster.image;
      updateSpriteFromField();
      instance.close();
      UI.toast("Sprite updated.", "success");
    });

    search.addEventListener("input", () => {
      term = search.value;
      render();
    });
    render();
    setTimeout(() => search.focus(), 50);
  };

  const bind = () => {
    root.querySelector("[data-add]").addEventListener("click", addMonster);
    root.querySelector("[data-import]").addEventListener("click", importEnemies);
    root.querySelector("[data-export]").addEventListener("click", exportEnemies);
    root.querySelector("[data-view]").addEventListener("click", () =>
      UI.jsonPreview("Monsters — enemies.json", "enemies.json", enemies)
    );

    listEl.addEventListener("click", (event) => {
      if (event.target.closest("[data-add-inline]")) {
        addMonster();
        return;
      }
      const item = event.target.closest("[data-id]");
      if (item) select(item.dataset.id);
    });

    searchEl.addEventListener("input", () => {
      filter = searchEl.value;
      renderList();
    });

    root.addEventListener("click", (event) => {
      const sourceButton = event.target.closest("[data-source-filter]");
      if (sourceButton) {
        sourceFilter = sourceButton.dataset.sourceFilter;
        root.querySelectorAll("[data-source-filter]").forEach((button) => {
          button.classList.toggle("is-active", button === sourceButton);
        });
        renderList();
        return;
      }
      if (event.target.closest("[data-add-inline]")) addMonster();
      else if (event.target.closest("[data-duplicate]")) duplicateMonster();
      else if (event.target.closest("[data-delete]")) deleteMonster();
      else if (event.target.closest("[data-pick-sprite]")) openSpritePicker();
    });

    root.addEventListener("input", (event) => {
      const input = event.target.closest("[data-field]");
      if (input) setField(input.dataset.field, input);
    });

    root.addEventListener("change", (event) => {
      const input = event.target.closest("[data-field]");
      if (!input) return;
      if (input.dataset.field === "id") {
        commitId(input);
      } else if (["str", "dex", "con", "xp"].includes(input.dataset.field)) {
        const monster = selected();
        if (monster) input.value = monster[input.dataset.field] ?? 0;
      }
    });

    unsubscribeItems = Forge.Store.on("items:changed", () => {
      if (!selected()) return;
      renderForm();
    });
  };

  const mount = (container) => {
    root = container;
    enemies = Forge.Store.enemies;
    root.innerHTML = template();
    listEl = root.querySelector("[data-list]");
    formEl = root.querySelector("[data-form-host]");
    asideEl = root.querySelector("[data-aside]");
    searchEl = root.querySelector("[data-search]");
    headingEl = root.querySelector("[data-heading]");
    statusEl = root.querySelector("[data-status]");
    countEl = root.querySelector("[data-count]");
    bind();
    ensureSelection();
    renderAll();
    return {
      refresh: renderAll,
      destroy: () => {
        unsubscribeItems?.();
      }
    };
  };

  return { mount };
})();
