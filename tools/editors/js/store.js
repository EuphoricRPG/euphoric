/* Shared in-memory document store. Each editor owns one document. */
window.Forge = window.Forge || {};

Forge.Store = (() => {
  const clone = (value) => JSON.parse(JSON.stringify(value));
  const listeners = new Map();

  const store = {
    items: clone(Forge.seed.items),
    enemies: clone(Forge.seed.enemies),
    dialogs: clone(Forge.seed.dialogs),

    on(event, handler) {
      if (!listeners.has(event)) listeners.set(event, new Set());
      listeners.get(event).add(handler);
      return () => listeners.get(event)?.delete(handler);
    },

    emit(event, payload) {
      for (const handler of listeners.get(event) || []) {
        try {
          handler(payload);
        } catch (error) {
          console.error(`Store listener failed for "${event}"`, error);
        }
      }
    },

    replaceItems(items) {
      store.items = items;
      store.emit("items:changed", items);
    },

    flattenItems() {
      const rows = [];
      for (const [category, entries] of Object.entries(store.items || {})) {
        if (!entries || typeof entries !== "object" || Array.isArray(entries)) continue;
        for (const [id, data] of Object.entries(entries)) {
          if (!data || typeof data !== "object" || Array.isArray(data)) continue;
          rows.push({ id, category, ...data });
        }
      }
      return rows;
    },

    weaponIds() {
      return Object.keys(store.items?.weapons || {});
    },

    itemIds() {
      return store.flattenItems().map((item) => item.id);
    }
  };

  return store;
})();
