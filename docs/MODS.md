# Local mods

The published game does not load external JavaScript or enable mods through URL
parameters. A source build can opt in by importing trusted local modules in
`src/mods/local.js`. Mods run as regular systems, with the same access as game
code; review them before importing. Keep modded builds on a separate origin or
profile so that your normal save is not shared with them.

For example, create `src/mods/guild-log.js`:

```js
export default {
  name: 'mod:guild-log',
  init(G) {
    G.events.on('encounter:revealed', ({ faction, enemy }) => {
      if (faction === 'antiquarian') console.info(enemy.type);
    });
  },
};
```

Then replace the empty list in your local copy of `src/mods/local.js`:

```js
import guildLog from './guild-log.js';
export default [guildLog];
```

Run `npm ci` and `npm run serve`. Names must be unique and take the form
`mod:lowercase-id`. Systems initialize after the base systems, in list order.
Optional callbacks are `init(G)`, `start(G)`, `update(dt, rdt)` and
`lateUpdate(dt, rdt)`, with the same semantics as base systems. The combat events
`encounter:revealed` and `encounter:trapResolved` include the faction and enemy;
the trap event also carries the impact position and damage dealt. The unit of
`dt` and `rdt` is seconds. No mod is required for normal play.
