/* Dialog tree editor — visual branching, condition checks, JSON export. */
window.Forge = window.Forge || {};

Forge.DialogsEditor = (() => {
  const UI = Forge.UI;
  const VALID_OPS = [">=", ">", "==", "<=", "<", "!="];
  const TIME_RE = /^([01]\d|2[0-3]):[0-5]\d$/;
  const CARD_W = 264;
  const CARD_H = 172;
  const COL_GAP = 104;
  const ROW_GAP = 34;

  let root;
  let doc = Forge.Store.dialogs;
  let currentTreeId = null;
  let selectedNodeId = null;
  let treeFilter = "";
  let sidebarListEl;
  let sidebarSearchEl;
  let sidebarCountEl;
  let graphHostEl;
  let inspectorEl;
  let headingEl;
  let toolbarMetaEl;
  let issueButtonEl;
  let statusEl;
  let treeSettingsBtn;
  let viewBtn;
  let exportBtn;
  let unsubscribeItems = null;

  const treeEntries = () =>
    doc?.dialogs && typeof doc.dialogs === "object" ? Object.entries(doc.dialogs) : [];

  const currentTree = () => (doc?.dialogs || {})[currentTreeId] || null;
  const currentNode = () => {
    const tree = currentTree();
    return tree?.nodes?.[selectedNodeId] || null;
  };

  const defaultCondition = (type) => {
    if (type === "time") return { type: "time", from: "20:00", to: "05:00" };
    if (type === "achievement") return { type: "achievement", id: "", state: "unlocked" };
    return { type: "inventory", item: "", op: ">=", count: 1 };
  };

  const normalizeCondition = (raw) => {
    if (!raw || typeof raw !== "object") return null;
    if (raw.type === "inventory") {
      return {
        type: "inventory",
        item: String(raw.item || ""),
        op: VALID_OPS.includes(raw.op) ? raw.op : ">=",
        count: Math.max(0, Number.parseInt(raw.count, 10) || 0)
      };
    }
    if (raw.type === "time") {
      return { type: "time", from: String(raw.from || "20:00"), to: String(raw.to || "05:00") };
    }
    if (raw.type === "achievement") {
      return {
        type: "achievement",
        id: String(raw.id || ""),
        state: raw.state === "locked" ? "locked" : "unlocked"
      };
    }
    return null;
  };

  const isNodeLike = (value) =>
    value && typeof value === "object" && !Array.isArray(value) && ("text" in value || "options" in value || "choices" in value);

  const normalizeTree = (raw, fallbackId) => {
    const source = raw && typeof raw === "object" && !Array.isArray(raw) ? UI.clone(raw) : {};
    let nodesSource = {};
    let startId = "";

    if (source.nodes && typeof source.nodes === "object" && !Array.isArray(source.nodes)) {
      nodesSource = source.nodes;
      startId = typeof source.start === "string" ? source.start : "";
    } else {
      // Legacy scheme: node ids live at the top level and "start" is a node
      // object rather than a node id. This matches the old data/dialogs.json.
      for (const [key, value] of Object.entries(source)) {
        if (isNodeLike(value)) nodesSource[key] = value;
      }
      if (typeof source.start === "string") startId = source.start;
      else if (isNodeLike(source.start)) {
        const matchingKey = Object.keys(nodesSource).find((key) => source[key] === source.start);
        startId = matchingKey || (nodesSource.start ? "start" : "");
      }
    }

    const nodes = {};
    for (const [nodeId, rawNode] of Object.entries(nodesSource)) {
      if (!rawNode || typeof rawNode !== "object" || Array.isArray(rawNode)) continue;
      const node = UI.clone(rawNode);
      node.speaker = String(rawNode.speaker || "");
      node.text = String(rawNode.text || "");
      const rawOptions = Array.isArray(rawNode.options)
        ? rawNode.options
        : Array.isArray(rawNode.choices)
          ? rawNode.choices
          : [];
      node.options = rawOptions
        .filter((option) => option && typeof option === "object" && !Array.isArray(option))
        .map((rawOption) => {
          const option = {
            text: String(rawOption.text || ""),
            goto: null,
            conditions: []
          };
          const target = rawOption.goto ?? rawOption.next;
          option.goto = typeof target === "string" && target ? target : null;
          option.conditions = (Array.isArray(rawOption.conditions) ? rawOption.conditions : [])
            .map(normalizeCondition)
            .filter(Boolean);
          return option;
        });
      nodes[nodeId] = node;
    }

    const firstId = Object.keys(nodes)[0] || "";
    if (!nodes[startId] && firstId) startId = firstId;
    return {
      name: String(source.name || source.title || fallbackId || "Untitled Dialogue"),
      npc: String(source.npc || ""),
      start: startId,
      nodes
    };
  };

  const normalizeDocument = (raw) => {
    if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
      throw new Error("Expected a JSON object.");
    }
    let dialogSource = null;
    if (raw.dialogs && typeof raw.dialogs === "object" && !Array.isArray(raw.dialogs)) {
      dialogSource = raw.dialogs;
    } else if (raw.start && (raw.nodes || typeof raw.start === "object")) {
      const id = UI.slugify(raw.name || "imported_dialog");
      dialogSource = { [id]: raw };
    } else {
      const values = Object.values(raw);
      const looksLikeTrees =
        values.length > 0 &&
        values.every(
          (value) =>
            value &&
            typeof value === "object" &&
            !Array.isArray(value) &&
            value.start &&
            (value.nodes || typeof value.start === "object")
        );
      if (looksLikeTrees) dialogSource = raw;
    }
    if (!dialogSource || typeof dialogSource !== "object") {
      throw new Error("Expected a file with a top-level “dialogs” object.");
    }
    const dialogs = {};
    for (const [id, tree] of Object.entries(dialogSource)) {
      if (!tree || typeof tree !== "object" || Array.isArray(tree)) continue;
      dialogs[id] = normalizeTree(tree, id);
    }
    if (!Object.keys(dialogs).length) throw new Error("No dialogue trees were found in that file.");
    return { version: 1, dialogs };
  };

  const ensureCurrent = () => {
    const entries = treeEntries();
    if (!entries.some(([id]) => id === currentTreeId)) {
      currentTreeId = entries[0]?.[0] || null;
      selectedNodeId = currentTree()?.start || Object.keys(currentTree()?.nodes || {})[0] || null;
    }
    const tree = currentTree();
    if (tree && selectedNodeId && !tree.nodes?.[selectedNodeId]) {
      selectedNodeId = tree.start && tree.nodes?.[tree.start] ? tree.start : Object.keys(tree.nodes || {})[0] || null;
    }
  };

  const treeStats = (tree) => {
    const nodes = Object.values(tree?.nodes || {});
    const choices = nodes.reduce((sum, node) => sum + (node.options?.length || 0), 0);
    const checks = nodes.reduce(
      (sum, node) => sum + (node.options || []).reduce((inner, option) => inner + (option.conditions?.length || 0), 0),
      0
    );
    return { nodes: nodes.length, choices, checks };
  };

  const template = () => `
    <section class="tool-view" data-tool-view="dialogs">
      <div class="dialog-grid">
        <aside class="sidebar">
          <div class="sidebar__head">
            <div>
              <p class="eyebrow">Narrative</p>
              <h1>Dialog Trees</h1>
            </div>
            <span class="count-badge" data-count>0</span>
          </div>
          <button class="button button--gold button--wide" type="button" data-add-tree>
            ${UI.icon("plus")} New dialogue
          </button>
          <label class="search-field">
            <span class="search-field__icon">${UI.icon("search")}</span>
            <input type="search" placeholder="Filter dialogues…" autocomplete="off" data-tree-search>
          </label>
          <div class="sidebar__scroll" data-tree-list></div>
          <div class="sidebar__foot">
            <button class="button button--ghost button--wide" type="button" data-import-dialogs>
              ${UI.icon("upload")} Import dialogs.json
            </button>
            <p>Each choice can be gated by inventory, in-game time, or an achievement.</p>
          </div>
        </aside>

        <div class="workspace dialog-workspace">
          <header class="toolbar">
            <div class="toolbar__title">
              <p class="eyebrow" data-toolbar-meta>Dialog tree</p>
              <h2 data-heading>Dialogue</h2>
            </div>
            <div class="toolbar__actions">
              <button class="issues-pill" type="button" data-issues></button>
              <button class="button button--ghost button--small" type="button" data-tree-settings>
                ${UI.icon("settings")} Tree details
              </button>
              <button class="button button--ghost" type="button" data-view>
                ${UI.icon("scroll")} View JSON
              </button>
              <button class="button button--gold" type="button" data-export>
                ${UI.icon("download")} Download dialogs.json
              </button>
            </div>
          </header>

          <div class="dialog-main">
            <div class="graph-panel">
              <div class="graph-head">
                <div>
                  <p class="eyebrow">Dialogue map</p>
                  <div class="graph-legend">
                    <span><i class="legend-dot legend-dot--start"></i>Start</span>
                    <span><i class="legend-line"></i>Choice</span>
                    <span><i class="legend-line legend-line--checked"></i>Conditioned</span>
                  </div>
                </div>
                <button class="button button--ghost button--small" type="button" data-add-node>
                  ${UI.icon("plus")} Add node
                </button>
              </div>
              <div class="graph-scroll" data-graph-scroll></div>
            </div>
            <aside class="dialog-inspector" data-inspector></aside>
          </div>

          <footer class="statusbar">
            <span class="statusbar__state" data-status></span>
            <span class="statusbar__hint">Checks are ANDed. Empty targets end the dialogue.</span>
          </footer>
        </div>
      </div>
    </section>`;

  const renderSidebar = () => {
    const entries = treeEntries();
    sidebarCountEl.textContent = entries.length;
    const term = treeFilter.trim().toLowerCase();
    const visible = entries.filter(([id, tree]) => {
      if (!term) return true;
      return id.toLowerCase().includes(term) || String(tree.name || "").toLowerCase().includes(term);
    });

    if (!entries.length) {
      sidebarListEl.innerHTML = `<div class="empty-state empty-state--compact">
        <span class="empty-state__icon">${UI.icon("branch")}</span>
        <p>No dialogues yet.</p>
        <button class="button button--ghost button--small" type="button" data-add-tree-inline>Create one</button>
      </div>`;
      return;
    }

    sidebarListEl.innerHTML = visible.length
      ? visible
          .map(([id, tree]) => {
            const stats = treeStats(tree);
            return `<button class="list-item list-item--tree ${id === currentTreeId ? "is-selected" : ""}" type="button" data-tree-id="${UI.esc(id)}">
              <span class="list-item__glyph">${UI.icon("branch")}</span>
              <span class="list-item__body">
                <span class="list-item__name">${UI.esc(tree.name || id)}</span>
                <span class="list-item__meta">${stats.nodes} node${stats.nodes === 1 ? "" : "s"} · ${UI.esc(tree.npc || "no NPC")}</span>
              </span>
            </button>`;
          })
          .join("")
      : `<div class="empty-state empty-state--compact"><p>Nothing matches “${UI.esc(treeFilter)}”.</p></div>`;
  };

  const layoutTree = (tree) => {
    const ids = Object.keys(tree?.nodes || {});
    const depths = new Map();
    const queue = [];
    if (tree?.nodes?.[tree.start]) {
      depths.set(tree.start, 0);
      queue.push(tree.start);
    }
    while (queue.length) {
      const id = queue.shift();
      const node = tree.nodes[id];
      for (const option of node?.options || []) {
        if (!option.goto || !tree.nodes[option.goto] || depths.has(option.goto)) continue;
        depths.set(option.goto, (depths.get(id) || 0) + 1);
        queue.push(option.goto);
      }
    }
    const maxDepth = depths.size ? Math.max(...depths.values()) : -1;
    const orphanDepth = maxDepth + 1;
    for (const id of ids) {
      if (!depths.has(id)) depths.set(id, orphanDepth);
    }

    const groups = new Map();
    for (const id of ids) {
      const depth = depths.get(id) || 0;
      if (!groups.has(depth)) groups.set(depth, []);
      groups.get(depth).push(id);
    }
    const positions = {};
    const sortedDepths = [...groups.keys()].sort((a, b) => a - b);
    let maxY = 0;
    for (const depth of sortedDepths) {
      const idsAtDepth = groups.get(depth);
      idsAtDepth.forEach((id, index) => {
        const x = 32 + depth * (CARD_W + COL_GAP);
        const y = 32 + index * (CARD_H + ROW_GAP);
        positions[id] = { x, y, depth };
        maxY = Math.max(maxY, y + CARD_H);
      });
    }
    const maxDepthAtUse = sortedDepths.length ? sortedDepths[sortedDepths.length - 1] : 0;
    return {
      positions,
      depths,
      width: 64 + (maxDepthAtUse + 1) * CARD_W + maxDepthAtUse * COL_GAP,
      height: Math.max(300, maxY + 40),
      unreachable: new Set(ids.filter((id, index) => !depths.has(id) || (!tree.nodes[tree.start] && index >= 0)))
    };
  };

  const getUnreachable = (tree) => {
    const reachable = new Set();
    if (!tree?.nodes?.[tree.start]) return new Set(Object.keys(tree?.nodes || {}));
    const queue = [tree.start];
    reachable.add(tree.start);
    while (queue.length) {
      const id = queue.shift();
      for (const option of tree.nodes[id]?.options || []) {
        if (option.goto && tree.nodes[option.goto] && !reachable.has(option.goto)) {
          reachable.add(option.goto);
          queue.push(option.goto);
        }
      }
    }
    return new Set(Object.keys(tree.nodes).filter((id) => !reachable.has(id)));
  };

  const truncate = (value, length) => {
    const text = String(value || "");
    return text.length > length ? `${text.slice(0, length - 1)}…` : text;
  };

  const edgePath = (source, target, forward, duplicateIndex) => {
    const x1 = source.x + CARD_W;
    const y1 = source.y + CARD_H / 2;
    const x2 = target.x - 8;
    const y2 = target.y + CARD_H / 2;
    const offset = duplicateIndex * 18;
    const c1x = forward ? x1 + 72 : x1 + 110;
    const c2x = forward ? x2 - 72 : x2 - 110;
    const c1y = forward ? y1 + offset : y1 + 48 + offset;
    const c2y = forward ? y2 + offset : y2 + 48 + offset;
    return {
      d: `M ${x1} ${y1} C ${c1x} ${c1y}, ${c2x} ${c2y}, ${x2} ${y2}`,
      midX: (x1 + 3 * c1x + 3 * c2x + x2) / 8,
      midY: (y1 + 3 * c1y + 3 * c2y + y2) / 8
    };
  };

  const renderGraph = () => {
    const tree = currentTree();
    if (!tree) {
      graphHostEl.innerHTML = `<div class="empty-state empty-state--tall graph-empty">
        <span class="empty-state__icon">${UI.icon("branch")}</span>
        <h3>No dialogue selected</h3>
        <p>Create a dialogue tree or import <code>dialogs.json</code> to begin.</p>
        <button class="button button--gold" type="button" data-add-tree-inline>New dialogue</button>
      </div>`;
      return;
    }
    if (!Object.keys(tree.nodes || {}).length) {
      graphHostEl.innerHTML = `<div class="empty-state empty-state--tall graph-empty">
        <span class="empty-state__icon">${UI.icon("branch")}</span>
        <h3>This tree is empty</h3>
        <p>Add the first line of dialogue.</p>
        <button class="button button--gold" type="button" data-add-node-empty>Add node</button>
      </div>`;
      return;
    }

    const scrollLeft = graphHostEl.scrollLeft || 0;
    const scrollTop = graphHostEl.scrollTop || 0;
    const layout = layoutTree(tree);
    const unreachable = getUnreachable(tree);
    const seenPairs = new Map();
    const edges = [];
    for (const [sourceId, node] of Object.entries(tree.nodes)) {
      for (const option of node.options || []) {
        if (!option.goto || !tree.nodes[option.goto]) continue;
        const source = layout.positions[sourceId];
        const target = layout.positions[option.goto];
        if (!source || !target) continue;
        const pairKey = `${sourceId}->${option.goto}`;
        const duplicateIndex = seenPairs.get(pairKey) || 0;
        seenPairs.set(pairKey, duplicateIndex + 1);
        const path = edgePath(source, target, target.x > source.x, duplicateIndex);
        const checked = (option.conditions?.length || 0) > 0;
        edges.push(`<g class="graph-edge-group">
          <path class="graph-edge ${checked ? "is-conditioned" : ""}" d="${path.d}" marker-end="url(#arrow-${checked ? "checked" : "normal"})"></path>
          <text class="graph-edge-label ${checked ? "is-conditioned" : ""}" x="${path.midX}" y="${path.midY - 6}">${UI.esc(
            truncate(option.text || "Continue", 30)
          )}${checked ? ` · ${option.conditions.length}` : ""}</text>
          <title>${UI.esc(option.text || "Continue")}${checked ? ` (${option.conditions.length} check${option.conditions.length === 1 ? "" : "s"})` : ""}</title>
        </g>`);
      }
    }

    const nodeMarkup = Object.entries(tree.nodes)
      .map(([id, node]) => {
        const position = layout.positions[id];
        const isStart = id === tree.start;
        const isSelected = id === selectedNodeId;
        const isUnreachable = unreachable.has(id);
        const checkCount = (node.options || []).reduce(
          (sum, option) => sum + (option.conditions?.length || 0),
          0
        );
        return `<div class="graph-node ${isSelected ? "is-selected" : ""} ${isUnreachable ? "is-unreachable" : ""}"
            role="button" tabindex="0" data-node-id="${UI.esc(id)}" title="${UI.esc(id)}"
            style="left:${position.x}px;top:${position.y}px;width:${CARD_W}px;height:${CARD_H}px">
          <div class="graph-node__top">
            <span class="node-pill ${isStart ? "node-pill--start" : ""}">${isStart ? "Start" : "Node"}</span>
            ${isUnreachable ? `<span class="node-warning" title="Not reachable from the start node">${UI.icon("alert")}</span>` : ""}
            <span class="node-key">${UI.esc(id)}</span>
          </div>
          <p class="graph-node__speaker">${UI.esc(node.speaker || tree.npc || "Narrator")}</p>
          <p class="graph-node__text">${UI.esc(node.text || "No dialogue text yet.")}</p>
          <div class="graph-node__foot">
            <span>${(node.options || []).length} choice${(node.options || []).length === 1 ? "" : "s"}</span>
            ${checkCount ? `<span class="node-check-count">${UI.icon("spark")}${checkCount} check${checkCount === 1 ? "" : "s"}</span>` : ""}
          </div>
        </div>`;
      })
      .join("");

    graphHostEl.innerHTML = `<div class="graph-canvas" style="width:${layout.width}px;height:${layout.height}px">
        <div class="graph-grid" aria-hidden="true"></div>
        <svg class="graph-edges" width="${layout.width}" height="${layout.height}" aria-hidden="true">
          <defs>
            <marker id="arrow-normal" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse">
              <path d="M 0 0 L 10 5 L 0 10 z" class="edge-arrow"></path>
            </marker>
            <marker id="arrow-checked" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse">
              <path d="M 0 0 L 10 5 L 0 10 z" class="edge-arrow edge-arrow--checked"></path>
            </marker>
          </defs>
          ${edges.join("")}
        </svg>
        ${nodeMarkup}
      </div>`;
    graphHostEl.scrollLeft = scrollLeft;
    graphHostEl.scrollTop = scrollTop;
  };

  const itemOptions = () =>
    Forge.Store.flattenItems()
      .sort((a, b) => a.id.localeCompare(b.id))
      .map(
        (item) =>
          `<option value="${UI.esc(item.id)}" label="${UI.esc(item.name || item.id)} (${UI.esc(item.category)})"></option>`
      )
      .join("");

  const achievementOptions = () => {
    const values = new Set(Forge.seed.achievements || []);
    for (const tree of Object.values(doc.dialogs || {})) {
      for (const node of Object.values(tree.nodes || {})) {
        for (const option of node.options || []) {
          for (const condition of option.conditions || []) {
            if (condition.type === "achievement" && condition.id) values.add(condition.id);
          }
        }
      }
    }
    return [...values]
      .sort()
      .map((id) => `<option value="${UI.esc(id)}"></option>`)
      .join("");
  };

  const dataListMarkup = () => `
    <datalist id="dialog-item-ids">${itemOptions()}</datalist>
    <datalist id="dialog-achievement-ids">${achievementOptions()}</datalist>`;

  const conditionMarkup = (condition, optionIndex, conditionIndex) => {
    let fields = "";
    let label = "";
    if (condition.type === "inventory") {
      label = "Inventory";
      fields = `
        <label class="cond-field cond-field--item">
          <span>Item</span>
          <input class="input input--small input--mono" list="dialog-item-ids" data-cond-field="item" data-option-index="${optionIndex}" data-cond-index="${conditionIndex}" value="${UI.esc(condition.item || "")}" placeholder="item_id" spellcheck="false">
        </label>
        <label class="cond-field cond-field--op">
          <span>Has</span>
          <select class="select select--small" data-cond-field="op" data-option-index="${optionIndex}" data-cond-index="${conditionIndex}">
            <option value="&gt;=" ${condition.op === ">=" ? "selected" : ""}>at least</option>
            <option value="&gt;" ${condition.op === ">" ? "selected" : ""}>more than</option>
            <option value="==" ${condition.op === "==" ? "selected" : ""}>exactly</option>
            <option value="&lt;=" ${condition.op === "<=" ? "selected" : ""}>at most</option>
            <option value="&lt;" ${condition.op === "<" ? "selected" : ""}>fewer than</option>
            <option value="!=" ${condition.op === "!=" ? "selected" : ""}>not equal to</option>
          </select>
        </label>
        <label class="cond-field cond-field--count">
          <span>Count</span>
          <input class="input input--small" type="number" min="0" step="1" data-cond-field="count" data-option-index="${optionIndex}" data-cond-index="${conditionIndex}" value="${condition.count ?? 1}">
        </label>`;
    } else if (condition.type === "time") {
      label = "Time";
      fields = `
        <span class="cond-static">In-game time is between</span>
        <label class="cond-field cond-field--time">
          <span>From</span>
          <input class="input input--small" type="time" data-cond-field="from" data-option-index="${optionIndex}" data-cond-index="${conditionIndex}" value="${UI.esc(condition.from || "20:00")}">
        </label>
        <span class="cond-static">and</span>
        <label class="cond-field cond-field--time">
          <span>To</span>
          <input class="input input--small" type="time" data-cond-field="to" data-option-index="${optionIndex}" data-cond-index="${conditionIndex}" value="${UI.esc(condition.to || "05:00")}">
        </label>
        <span class="cond-hint">Wraps past midnight.</span>`;
    } else {
      label = "Achievement";
      fields = `
        <label class="cond-field cond-field--item">
          <span>Achievement</span>
          <input class="input input--small input--mono" list="dialog-achievement-ids" data-cond-field="id" data-option-index="${optionIndex}" data-cond-index="${conditionIndex}" value="${UI.esc(condition.id || "")}" placeholder="achievement_id" spellcheck="false">
        </label>
        <label class="cond-field cond-field--op">
          <span>Is</span>
          <select class="select select--small" data-cond-field="state" data-option-index="${optionIndex}" data-cond-index="${conditionIndex}">
            <option value="unlocked" ${condition.state !== "locked" ? "selected" : ""}>unlocked</option>
            <option value="locked" ${condition.state === "locked" ? "selected" : ""}>locked</option>
          </select>
        </label>`;
    }
    return `<div class="condition-row condition-row--${condition.type}">
      <div class="condition-row__head">
        <span class="condition-mark">${UI.icon(
          condition.type === "inventory" ? "chest" : condition.type === "time" ? "clock" : "trophy"
        )}</span>
        <select class="select select--bare" data-cond-type data-option-index="${optionIndex}" data-cond-index="${conditionIndex}" aria-label="Condition type">
          <option value="inventory" ${condition.type === "inventory" ? "selected" : ""}>Inventory check</option>
          <option value="time" ${condition.type === "time" ? "selected" : ""}>Time check</option>
          <option value="achievement" ${condition.type === "achievement" ? "selected" : ""}>Achievement check</option>
        </select>
        <span class="condition-label">${label}</span>
        <button class="icon-button icon-button--tiny" type="button" data-remove-cond data-option-index="${optionIndex}" data-cond-index="${conditionIndex}" title="Remove check" aria-label="Remove check">${UI.icon("close")}</button>
      </div>
      <div class="condition-row__fields">${fields}</div>
    </div>`;
  };

  const optionMarkup = (option, optionIndex, tree) => {
    const checks = option.conditions?.length || 0;
    return `<div class="choice-card">
      <div class="choice-card__head">
        <span class="choice-index">${String(optionIndex + 1).padStart(2, "0")}</span>
        <span class="choice-state">${checks ? `${checks} check${checks === 1 ? "" : "s"}` : "Always available"}</span>
        <button class="icon-button icon-button--tiny" type="button" data-remove-option data-option-index="${optionIndex}" title="Remove choice" aria-label="Remove choice">${UI.icon("trash")}</button>
      </div>
      <label class="field field--tight">
        <span class="field__label">Player choice</span>
        <input class="input" data-option-text data-option-index="${optionIndex}" value="${UI.esc(option.text || "")}" placeholder="What does the player say?">
      </label>
      <div class="choice-target-row">
        <label class="field field--tight field--grow">
          <span class="field__label">Goes to</span>
          <select class="select" data-option-target data-option-index="${optionIndex}">
            <option value="" ${!option.goto ? "selected" : ""}>— End dialogue —</option>
            ${Object.keys(tree.nodes || {})
              .map(
                (id) =>
                  `<option value="${UI.esc(id)}" ${option.goto === id ? "selected" : ""}>${UI.esc(id)}</option>`
              )
              .join("")}
          </select>
        </label>
        <button class="icon-button icon-button--bordered" type="button" data-option-new data-option-index="${optionIndex}" title="Create a new node and link it" aria-label="Create a new node and link it">${UI.icon("plus")}</button>
      </div>
      <div class="checks-block">
        <div class="checks-block__head">
          <span>Conditions</span>
          <div class="check-add-row">
            <button class="chip-button" type="button" data-add-cond="inventory" data-option-index="${optionIndex}">${UI.icon("chest")} Inventory</button>
            <button class="chip-button" type="button" data-add-cond="time" data-option-index="${optionIndex}">${UI.icon("clock")} Time</button>
            <button class="chip-button" type="button" data-add-cond="achievement" data-option-index="${optionIndex}">${UI.icon("trophy")} Achievement</button>
          </div>
        </div>
        ${
          checks
            ? `<div class="condition-list">${option.conditions
                .map((condition, conditionIndex) => conditionMarkup(condition, optionIndex, conditionIndex))
                .join("")}</div>
               <p class="condition-footnote">All checks must pass for this choice to appear.</p>`
            : `<p class="checks-empty">No checks. This choice is always visible.</p>`
        }
      </div>
    </div>`;
  };

  const treeSettingsMarkup = (tree) => {
    const stats = treeStats(tree);
    return `
      <div class="inspector-head">
        <div>
          <p class="eyebrow">Tree settings</p>
          <h3>${UI.esc(tree.name || currentTreeId)}</h3>
        </div>
        <span class="badge badge--gold">${stats.nodes} node${stats.nodes === 1 ? "" : "s"}</span>
      </div>
      <div class="inspector-scroll">
        <section class="inspector-section">
          <div class="field-stack">
            <label class="field">
              <span class="field__label">Display name</span>
              <input class="input" data-tree-field="name" value="${UI.esc(tree.name || "")}" placeholder="Dialogue title">
            </label>
            <label class="field">
              <span class="field__label">NPC identifier</span>
              <input class="input input--mono" data-tree-field="npc" value="${UI.esc(tree.npc || "")}" placeholder="alvo" spellcheck="false">
              <span class="field__hint">Optional link to an NPC or scene actor.</span>
            </label>
            <label class="field">
              <span class="field__label">Tree identifier</span>
              <input class="input input--mono" data-tree-id-input value="${UI.esc(currentTreeId)}" spellcheck="false">
              <span class="field__hint">Unique key in <code>dialogs.json</code>.</span>
            </label>
            <label class="field">
              <span class="field__label">Start node</span>
              <select class="select" data-tree-field="start">
                ${Object.keys(tree.nodes || {})
                  .map(
                    (id) =>
                      `<option value="${UI.esc(id)}" ${tree.start === id ? "selected" : ""}>${UI.esc(id)}</option>`
                  )
                  .join("")}
              </select>
            </label>
          </div>
        </section>
        <section class="inspector-section">
          <h4>Tree summary</h4>
          <div class="summary-grid">
            <div><strong>${stats.nodes}</strong><span>Nodes</span></div>
            <div><strong>${stats.choices}</strong><span>Choices</span></div>
            <div><strong>${stats.checks}</strong><span>Checks</span></div>
          </div>
        </section>
        <div class="danger-zone">
          <p>Deleting a tree removes it from the export immediately.</p>
          <button class="button button--danger-ghost button--small" type="button" data-delete-tree>
            ${UI.icon("trash")} Delete tree
          </button>
        </div>
      </div>`;
  };

  const nodeInspectorMarkup = (tree, node) => {
    const isStart = tree.start === selectedNodeId;
    const options = node.options || [];
    return `
      <div class="inspector-head">
        <div>
          <p class="eyebrow">Node</p>
          <h3>${UI.esc(selectedNodeId)}</h3>
        </div>
        <div class="inspector-head__actions">
          ${
            isStart
              ? `<span class="badge badge--gold">Start</span>`
              : `<button class="button button--ghost button--tiny" type="button" data-set-start>${UI.icon("check")} Set start</button>`
          }
          <button class="icon-button icon-button--danger" type="button" data-delete-node title="Delete node" aria-label="Delete node">${UI.icon("trash")}</button>
        </div>
      </div>
      <div class="inspector-scroll">
        <div class="field-stack">
          <label class="field">
            <span class="field__label">Node key</span>
            <input class="input input--mono input--small" data-node-key value="${UI.esc(selectedNodeId)}" spellcheck="false">
          </label>
          <label class="field">
            <span class="field__label">Speaker</span>
            <input class="input" data-node-field="speaker" value="${UI.esc(node.speaker || "")}" placeholder="Alvo">
          </label>
          <label class="field">
            <span class="field__label">Dialogue line</span>
            <textarea class="textarea" rows="5" data-node-field="text" placeholder="What is said…">${UI.esc(node.text || "")}</textarea>
          </label>
        </div>

        <section class="choices-section">
          <div class="choices-section__head">
            <div>
              <h4>Choices</h4>
              <p>${options.length ? `${options.length} outgoing branch${options.length === 1 ? "" : "es"}` : "A node with no choices ends the conversation."}</p>
            </div>
            <button class="button button--ghost button--small" type="button" data-add-option>${UI.icon("plus")} Add choice</button>
          </div>
          <div class="choice-list">
            ${options.map((option, index) => optionMarkup(option, index, tree)).join("")}
          </div>
        </section>

        <div class="inspector-callout">
          ${UI.icon("spark")}
          <p>Checks are attached to choices. Inventory checks accept any item ID; time checks wrap across midnight.</p>
        </div>
      </div>
      ${dataListMarkup()}`;
  };

  const renderInspector = () => {
    const tree = currentTree();
    if (!tree) {
      inspectorEl.innerHTML = `<div class="empty-state empty-state--tall">
        <span class="empty-state__icon">${UI.icon("branch")}</span>
        <h3>No dialogue selected</h3>
        <p>Select or create a dialogue tree to inspect its nodes.</p>
        <button class="button button--gold" type="button" data-add-tree-inline>New dialogue</button>
      </div>`;
      return;
    }
    const node = currentNode();
    inspectorEl.innerHTML = node ? nodeInspectorMarkup(tree, node) : treeSettingsMarkup(tree);
  };

  const validateTree = (tree) => {
    const issues = [];
    if (!tree) return issues;
    const nodeIds = new Set(Object.keys(tree.nodes || {}));
    if (!nodeIds.size) issues.push({ severity: "error", text: "The tree has no nodes." });
    if (!tree.start) issues.push({ severity: "error", text: "The tree has no start node." });
    else if (!nodeIds.has(tree.start)) issues.push({ severity: "error", text: `Start node “${tree.start}” does not exist.` });
    if (!String(tree.name || "").trim()) issues.push({ severity: "warning", text: "The tree has no display name." });

    for (const [id, node] of Object.entries(tree.nodes || {})) {
      if (!String(node.text || "").trim()) {
        issues.push({ severity: "warning", nodeId: id, text: `Node “${id}” has no dialogue text.` });
      }
      for (const [index, option] of (node.options || []).entries()) {
        if (!String(option.text || "").trim()) {
          issues.push({
            severity: "warning",
            nodeId: id,
            text: `Choice ${index + 1} in “${id}” has no player text.`
          });
        }
        if (option.goto && !nodeIds.has(option.goto)) {
          issues.push({
            severity: "error",
            nodeId: id,
            text: `Choice ${index + 1} in “${id}” points to missing node “${option.goto}”.`
          });
        }
        for (const [conditionIndex, condition] of (option.conditions || []).entries()) {
          if (condition.type === "inventory" && !String(condition.item || "").trim()) {
            issues.push({
              severity: "error",
              nodeId: id,
              text: `Inventory check ${conditionIndex + 1} in “${id}” needs an item ID.`
            });
          }
          if (condition.type === "time") {
            if (!TIME_RE.test(condition.from || "") || !TIME_RE.test(condition.to || "")) {
              issues.push({
                severity: "error",
                nodeId: id,
                text: `Time check ${conditionIndex + 1} in “${id}” needs valid HH:MM values.`
              });
            } else if (condition.from === condition.to) {
              issues.push({
                severity: "warning",
                nodeId: id,
                text: `Time check ${conditionIndex + 1} in “${id}” has the same start and end time.`
              });
            }
          }
          if (condition.type === "achievement" && !String(condition.id || "").trim()) {
            issues.push({
              severity: "error",
              nodeId: id,
              text: `Achievement check ${conditionIndex + 1} in “${id}” needs an achievement ID.`
            });
          }
        }
      }
    }

    if (tree.start && nodeIds.has(tree.start)) {
      for (const id of getUnreachable(tree)) {
        issues.push({
          severity: "warning",
          nodeId: id,
          text: `Node “${id}” is not reachable from the start node.`
        });
      }
    }
    return issues;
  };

  const issueSummary = () => {
    const issues = validateTree(currentTree());
    const errors = issues.filter((issue) => issue.severity === "error").length;
    return { issues, errors, warnings: issues.length - errors };
  };

  const renderToolbar = () => {
    const tree = currentTree();
    headingEl.textContent = tree ? tree.name || currentTreeId : "Dialog trees";
    toolbarMetaEl.textContent = tree
      ? `Dialog tree${tree.npc ? ` · ${tree.npc}` : ""}`
      : "Narrative editor";
    treeSettingsBtn.disabled = !tree;
    viewBtn.disabled = !tree;
    exportBtn.disabled = !tree;
    const addNodeButton = root.querySelector("[data-add-node]");
    if (addNodeButton) addNodeButton.disabled = !tree;
    if (!tree) {
      issueButtonEl.innerHTML = `${UI.icon("alert")} No tree selected`;
      issueButtonEl.classList.remove("is-ok");
      issueButtonEl.disabled = true;
      return;
    }
    const { issues, errors, warnings } = issueSummary();
    const count = issues.length;
    issueButtonEl.disabled = false;
    issueButtonEl.classList.toggle("is-ok", count === 0);
    issueButtonEl.innerHTML = count
      ? `${UI.icon(errors ? "alert" : "alert")} ${errors ? `${errors} error${errors === 1 ? "" : "s"}` : `${warnings} warning${warnings === 1 ? "" : "s"}`}`
      : `${UI.icon("check")} Valid tree`;
  };

  const renderStatus = () => {
    const tree = currentTree();
    if (!tree) {
      statusEl.innerHTML = `<span class="status-dot status-dot--idle"></span>${treeEntries().length ? "Choose a dialogue" : "No dialogues in document"}`;
      return;
    }
    const stats = treeStats(tree);
    const { issues, errors } = issueSummary();
    statusEl.innerHTML = `<span class="status-dot ${errors ? "status-dot--warn" : "status-dot--ok"}"></span>${
      issues.length
        ? `${issues.length} validation issue${issues.length === 1 ? "" : "s"} · `
        : "All checks pass · "
    }${stats.nodes} node${stats.nodes === 1 ? "" : "s"} · ${stats.choices} choice${stats.choices === 1 ? "" : "s"} · ${stats.checks} check${stats.checks === 1 ? "" : "s"}`;
  };

  const renderAll = () => {
    ensureCurrent();
    renderSidebar();
    renderToolbar();
    renderGraph();
    renderInspector();
    renderStatus();
  };

  const selectTree = (id) => {
    if (!doc.dialogs?.[id]) return;
    currentTreeId = id;
    const tree = currentTree();
    selectedNodeId = tree?.start || Object.keys(tree?.nodes || {})[0] || null;
    renderAll();
  };

  const selectNode = (id) => {
    const tree = currentTree();
    if (!tree?.nodes?.[id]) return;
    selectedNodeId = id;
    renderGraph();
    renderInspector();
    renderStatus();
  };

  const uniqueNodeId = (base) => {
    const tree = currentTree();
    return UI.uniqueId(base || "node", Object.keys(tree?.nodes || {}));
  };

  const addTree = () => {
    doc.dialogs = doc.dialogs || {};
    const id = UI.uniqueId("new_dialogue", Object.keys(doc.dialogs));
    doc.dialogs[id] = {
      name: "Untitled Dialogue",
      npc: "npc",
      start: "start",
      nodes: {
        start: {
          speaker: "NPC",
          text: "A new conversation begins here.",
          options: []
        }
      }
    };
    currentTreeId = id;
    selectedNodeId = "start";
    treeFilter = "";
    if (sidebarSearchEl) sidebarSearchEl.value = "";
    renderAll();
    UI.toast("New dialogue tree created.", "success");
  };

  const addNode = (linkFromOption = null) => {
    const tree = currentTree();
    if (!tree) return;
    const id = uniqueNodeId("node");
    tree.nodes[id] = {
      speaker: tree.npc || "Narrator",
      text: "A new line of dialogue.",
      options: []
    };
    if (linkFromOption !== null) {
      const node = currentNode();
      const option = node?.options?.[linkFromOption];
      if (option) option.goto = id;
    }
    selectedNodeId = id;
    renderAll();
    setTimeout(() => {
      inspectorEl.querySelector('[data-node-field="text"]')?.focus();
    }, 0);
    UI.toast(linkFromOption !== null ? "Node created and linked." : "Node added.", "success");
  };

  const deleteNode = async () => {
    const tree = currentTree();
    const node = currentNode();
    if (!tree || !node) return;
    const id = selectedNodeId;
    const confirmed = await UI.confirm({
      title: "Delete node?",
      message: `“${id}” and its choices will be removed. Any choices pointing to it will end instead.`,
      confirmLabel: "Delete node",
      danger: true
    });
    if (!confirmed) return;
    delete tree.nodes[id];
    for (const other of Object.values(tree.nodes)) {
      for (const option of other.options || []) {
        if (option.goto === id) option.goto = null;
      }
    }
    if (tree.start === id) tree.start = Object.keys(tree.nodes)[0] || "";
    selectedNodeId = tree.start || Object.keys(tree.nodes)[0] || null;
    renderAll();
    UI.toast("Node deleted.", "success");
  };

  const deleteTree = async () => {
    const tree = currentTree();
    if (!tree) return;
    const confirmed = await UI.confirm({
      title: "Delete dialogue tree?",
      message: `“${tree.name || currentTreeId}” and all of its nodes will be removed. This cannot be undone.`,
      confirmLabel: "Delete tree",
      danger: true
    });
    if (!confirmed) return;
    delete doc.dialogs[currentTreeId];
    const next = treeEntries()[0];
    currentTreeId = next?.[0] || null;
    selectedNodeId = next?.[1]?.start || Object.keys(next?.[1]?.nodes || {})[0] || null;
    renderAll();
    UI.toast("Dialogue tree deleted.", "success");
  };

  const addOption = () => {
    const node = currentNode();
    if (!node) return;
    node.options = node.options || [];
    node.options.push({ text: "New choice", goto: null, conditions: [] });
    renderInspector();
    renderGraph();
    renderStatus();
    const choices = inspectorEl.querySelectorAll("[data-option-text]");
    const last = choices[choices.length - 1];
    last?.focus();
    last?.select();
  };

  const removeOption = (index) => {
    const node = currentNode();
    if (!node?.options?.[index]) return;
    node.options.splice(index, 1);
    renderInspector();
    renderGraph();
    renderStatus();
    renderToolbar();
  };

  const addCondition = (optionIndex, type) => {
    const node = currentNode();
    const option = node?.options?.[optionIndex];
    if (!option) return;
    option.conditions = option.conditions || [];
    option.conditions.push(defaultCondition(type));
    renderInspector();
    renderGraph();
    renderStatus();
    renderToolbar();
  };

  const removeCondition = (optionIndex, conditionIndex) => {
    const node = currentNode();
    const option = node?.options?.[optionIndex];
    if (!option?.conditions?.[conditionIndex]) return;
    option.conditions.splice(conditionIndex, 1);
    renderInspector();
    renderGraph();
    renderStatus();
    renderToolbar();
  };

  const commitNodeKey = (input) => {
    const tree = currentTree();
    if (!tree) return;
    const oldId = selectedNodeId;
    const nextId = UI.slugify(input.value, oldId);
    if (nextId === oldId) {
      input.value = oldId;
      return;
    }
    if (tree.nodes[nextId]) {
      UI.toast(`The node key “${nextId}” is already in use.`, "error");
      input.value = oldId;
      return;
    }
    tree.nodes = Object.fromEntries(
      Object.entries(tree.nodes).map(([id, value]) => (id === oldId ? [nextId, value] : [id, value]))
    );
    if (tree.start === oldId) tree.start = nextId;
    for (const node of Object.values(tree.nodes)) {
      for (const option of node.options || []) {
        if (option.goto === oldId) option.goto = nextId;
      }
    }
    selectedNodeId = nextId;
    renderAll();
    UI.toast(`Node renamed to “${nextId}”.`, "success");
  };

  const commitTreeId = (input) => {
    const oldId = currentTreeId;
    if (!oldId) return;
    const nextId = UI.slugify(input.value, oldId);
    if (nextId === oldId) {
      input.value = oldId;
      return;
    }
    if (doc.dialogs[nextId]) {
      UI.toast(`The tree key “${nextId}” is already in use.`, "error");
      input.value = oldId;
      return;
    }
    doc.dialogs = Object.fromEntries(
      Object.entries(doc.dialogs).map(([id, value]) => (id === oldId ? [nextId, value] : [id, value]))
    );
    currentTreeId = nextId;
    renderAll();
    UI.toast(`Dialogue renamed to “${nextId}”.`, "success");
  };

  const conditionTarget = (event) => {
    const optionIndex = Number.parseInt(event.target.dataset.optionIndex, 10);
    const conditionIndex = Number.parseInt(event.target.dataset.condIndex, 10);
    const option = currentNode()?.options?.[optionIndex];
    const condition = option?.conditions?.[conditionIndex];
    return { optionIndex, conditionIndex, option, condition };
  };

  const handleInput = (event) => {
    const target = event.target;
    if (target.matches("select")) return;

    if (target.matches("[data-tree-field]")) {
      const tree = currentTree();
      if (!tree) return;
      const field = target.dataset.treeField;
      if (field === "name") {
        tree.name = target.value;
        renderSidebar();
        renderToolbar();
      } else if (field === "npc") {
        tree.npc = target.value;
        renderToolbar();
      }
      return;
    }

    if (target.matches("[data-node-field]")) {
      const node = currentNode();
      if (!node) return;
      node[target.dataset.nodeField] = target.value;
      return;
    }

    if (target.matches("[data-option-text]")) {
      const node = currentNode();
      const option = node?.options?.[Number.parseInt(target.dataset.optionIndex, 10)];
      if (option) option.text = target.value;
      return;
    }

    if (target.matches("[data-cond-field]")) {
      const { condition, conditionIndex } = conditionTarget(event);
      if (!condition) return;
      const field = target.dataset.condField;
      if (field === "count") condition.count = Math.max(0, Number.parseInt(target.value, 10) || 0);
      else condition[field] = target.value;
      if (condition.type === "time") renderToolbar();
      return;
    }
  };

  const handleChange = (event) => {
    const target = event.target;

    if (target.matches("[data-tree-id-input]")) {
      commitTreeId(target);
      return;
    }

    if (target.matches("[data-node-key]")) {
      commitNodeKey(target);
      return;
    }

    if (target.matches("[data-tree-field]")) {
      const tree = currentTree();
      if (!tree) return;
      if (target.dataset.treeField === "start") {
        tree.start = target.value;
        renderAll();
        UI.toast("Start node updated.", "success");
      }
      return;
    }

    if (target.matches("[data-option-target]")) {
      const node = currentNode();
      const option = node?.options?.[Number.parseInt(target.dataset.optionIndex, 10)];
      if (!option) return;
      option.goto = target.value || null;
      renderGraph();
      renderStatus();
      renderToolbar();
      return;
    }

    if (target.matches("[data-cond-type]")) {
      const { option, conditionIndex, optionIndex } = conditionTarget(event);
      if (!option?.conditions?.[conditionIndex]) return;
      option.conditions[conditionIndex] = defaultCondition(target.value);
      renderInspector();
      renderGraph();
      renderStatus();
      renderToolbar();
      return;
    }

    if (target.matches("[data-cond-field]")) {
      const { condition } = conditionTarget(event);
      if (!condition) return;
      const field = target.dataset.condField;
      if (field === "count") condition.count = Math.max(0, Number.parseInt(target.value, 10) || 0);
      else condition[field] = target.value;
      renderGraph();
      renderStatus();
      renderToolbar();
      return;
    }

    if (target.matches("[data-node-field], [data-option-text]")) {
      renderGraph();
      renderStatus();
    }
  };

  const handleClick = (event) => {
    const treeItem = event.target.closest("[data-tree-id]");
    if (treeItem) {
      selectTree(treeItem.dataset.treeId);
      return;
    }
    const nodeCard = event.target.closest("[data-node-id]");
    if (nodeCard && nodeCard.classList.contains("graph-node")) {
      selectNode(nodeCard.dataset.nodeId);
      return;
    }
    if (event.target.closest("[data-add-tree], [data-add-tree-inline]")) {
      addTree();
      return;
    }
    if (event.target.closest("[data-add-node], [data-add-node-empty]")) {
      addNode();
      return;
    }
    if (event.target.closest("[data-tree-settings]")) {
      selectedNodeId = null;
      renderInspector();
      renderGraph();
      return;
    }
    if (event.target.closest("[data-add-option]")) {
      addOption();
      return;
    }
    if (event.target.closest("[data-remove-option]")) {
      removeOption(Number.parseInt(event.target.closest("[data-remove-option]").dataset.optionIndex, 10));
      return;
    }
    if (event.target.closest("[data-add-cond]")) {
      const button = event.target.closest("[data-add-cond]");
      addCondition(Number.parseInt(button.dataset.optionIndex, 10), button.dataset.addCond);
      return;
    }
    if (event.target.closest("[data-remove-cond]")) {
      const button = event.target.closest("[data-remove-cond]");
      removeCondition(
        Number.parseInt(button.dataset.optionIndex, 10),
        Number.parseInt(button.dataset.condIndex, 10)
      );
      return;
    }
    if (event.target.closest("[data-option-new]")) {
      addNode(Number.parseInt(event.target.closest("[data-option-new]").dataset.optionIndex, 10));
      return;
    }
    if (event.target.closest("[data-set-start]")) {
      const tree = currentTree();
      if (!tree || !selectedNodeId) return;
      tree.start = selectedNodeId;
      renderAll();
      UI.toast("Start node updated.", "success");
      return;
    }
    if (event.target.closest("[data-delete-node]")) {
      deleteNode();
      return;
    }
    if (event.target.closest("[data-delete-tree]")) {
      deleteTree();
      return;
    }
    if (event.target.closest("[data-issues]")) {
      openIssues();
      return;
    }
    if (event.target.closest("[data-import-dialogs]")) {
      importDialogs();
      return;
    }
    if (event.target.closest("[data-view]")) {
      previewJSON();
      return;
    }
    if (event.target.closest("[data-export]")) {
      exportDialogs();
      return;
    }
  };

  const handleKeydown = (event) => {
    if ((event.key === "Enter" || event.key === " ") && event.target.matches(".graph-node")) {
      event.preventDefault();
      selectNode(event.target.dataset.nodeId);
    }
  };

  const openIssues = () => {
    const { issues } = issueSummary();
    if (!issues.length) {
      UI.toast("No validation issues in this tree.", "success");
      return;
    }
    const instance = UI.modal({
      title: "Validation report",
      subtitle: `${issues.length} issue${issues.length === 1 ? "" : "s"}`,
      wide: true,
      body: `<div class="issue-list">${issues
        .map(
          (issue) => `<div class="issue-row issue-row--${issue.severity}">
            <span class="issue-icon">${UI.icon(issue.severity === "error" ? "alert" : "clock")}</span>
            <span>${UI.esc(issue.text)}</span>
          </div>`
        )
        .join("")}</div>`,
      footer: `<button class="button button--ghost" type="button" data-close>Close</button>`
    });
    instance.root.querySelector("[data-close]").addEventListener("click", instance.close);
  };

  const exportPayload = () => ({ version: 1, dialogs: doc.dialogs });

  const previewJSON = () => {
    if (!currentTree()) return;
    UI.jsonPreview("Dialog trees — dialogs.json", "dialogs.json", exportPayload());
  };

  const exportDialogs = () => {
    if (!currentTree()) return;
    const { errors } = issueSummary();
    if (errors) {
      UI.toast("Fix the validation errors before exporting.", "error");
      openIssues();
      return;
    }
    UI.downloadJSON("dialogs.json", exportPayload());
    UI.toast("dialogs.json downloaded.", "success");
  };

  const importDialogs = () => {
    UI.pickJSON((data, file) => {
      let normalized;
      try {
        normalized = normalizeDocument(data);
      } catch (error) {
        UI.toast(error.message, "error");
        return;
      }
      const count = Object.keys(normalized.dialogs).length;
      UI.confirm({
        title: "Import dialogue data?",
        message: `Load ${count} dialogue tree${count === 1 ? "" : "s"} from ${file.name}? This replaces the current document.`,
        confirmLabel: "Import"
      }).then((confirmed) => {
        if (!confirmed) return;
        doc = normalized;
        Forge.Store.dialogs = normalized;
        currentTreeId = Object.keys(normalized.dialogs)[0] || null;
        const tree = currentTree();
        selectedNodeId = tree?.start || Object.keys(tree?.nodes || {})[0] || null;
        treeFilter = "";
        if (sidebarSearchEl) sidebarSearchEl.value = "";
        renderAll();
        UI.toast(`Imported ${count} dialogue trees from ${file.name}.`, "success");
      });
    });
  };

  const bind = () => {
    sidebarSearchEl.addEventListener("input", () => {
      treeFilter = sidebarSearchEl.value;
      renderSidebar();
    });

    root.addEventListener("input", handleInput);
    root.addEventListener("change", handleChange);
    root.addEventListener("click", handleClick);
    root.addEventListener("keydown", handleKeydown);

    unsubscribeItems = Forge.Store.on("items:changed", () => {
      if (root.querySelector("[data-inspector]")) renderInspector();
    });
  };

  const mount = (container) => {
    root = container;
    doc = Forge.Store.dialogs;
    root.innerHTML = template();
    sidebarListEl = root.querySelector("[data-tree-list]");
    sidebarSearchEl = root.querySelector("[data-tree-search]");
    sidebarCountEl = root.querySelector("[data-count]");
    graphHostEl = root.querySelector("[data-graph-scroll]");
    inspectorEl = root.querySelector("[data-inspector]");
    headingEl = root.querySelector("[data-heading]");
    toolbarMetaEl = root.querySelector("[data-toolbar-meta]");
    issueButtonEl = root.querySelector("[data-issues]");
    statusEl = root.querySelector("[data-status]");
    treeSettingsBtn = root.querySelector("[data-tree-settings]");
    viewBtn = root.querySelector("[data-view]");
    exportBtn = root.querySelector("[data-export]");
    bind();
    ensureCurrent();
    const tree = currentTree();
    if (tree && !selectedNodeId) selectedNodeId = tree.start || Object.keys(tree.nodes || {})[0] || null;
    renderAll();
    return {
      refresh: () => {
        doc = Forge.Store.dialogs;
        renderAll();
      },
      destroy: () => unsubscribeItems?.()
    };
  };

  return { mount };
})();
