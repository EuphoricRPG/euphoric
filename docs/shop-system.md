# Shops

Shops are data-driven and live in `data/shops.json`. Any NPC whose data has a
`SHOP` field can open one. In Eldoria, Halric runs the armory and Maela runs
the reagent counter.

## Data

```json
{
  "eldoria_armory": {
    "name": "Halric's Forge",
    "keeper": "Halric",
    "greeting": "Steel for the road...",
    "sell_rate": 0.5,
    "can_sell": true,
    "stock": ["chain_mail", "large_shield"]
  }
}
```

- `stock` holds item ids from `data/items.json`; buy prices come from each
  item's `price`.
- `sell_rate` controls what the shop pays for bag items. The armory pays half
  the list price (minimum one gold); keys and zero-price items are not sold.
- `can_sell` controls whether the Sell tab is available. The reagent shop sells
  reagents only and does not buy used gear.
- The Sell side uses the shared party bag. Equipped items are not listed until
  they are unequipped.

## NPC and dialog

Give a shopkeeper a `SHOP` field:

```json
"SHOP": "eldoria_armory"
```

Talking to them shows a trade hint. Typing `SHOP`, `TRADE`, `BUY`, `SELL`,
`WARES`, `STOCK`, `ARMORY`, or `REAGENT` closes the keyword dialog and opens
the shop window. `BUY`/`SHOP` starts on the buy tab; `SELL` starts on the sell
tab when the shop allows selling.

## Controls

- Up/Down: choose an item
- Enter: buy or sell
- Tab: switch between buy and sell at shops that allow selling
- Esc or I: leave

## Map

Eldoria's central market building has two rooms. Halric keeps the west room
(the armory) and Maela the east room (reagents). Each room has a fixed
shopkeeper position and a world-space sign over its door, so both shops are
reachable from the city gate.
