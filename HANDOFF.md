# Handoff: Auto-Life (the engine)

Written 2026-12-24. Read this first if you are a model or person picking the work up cold.

**Which branch to start from:** `handoff`. Pull requests go into `handoff` too, see "Branches and pull requests". `main` holds what the owner has approved. Nothing is waiting to be merged.

## What this is

A living-world simulation for Godot 4.7 in plain GDScript: towns, prices, factions, wars, people, news. It is generic;
every world comes from a data file. Two things use it: games, and the tabletop kit
[auto-life-ttrpg](https://github.com/Wizard815/auto-life-ttrpg), which pins one commit of this repo.

| Where | What |
|---|---|
| `addons/auto_life_world/life_world.gd` | The hub. Holds the state and runs the modules in a fixed order |
| `addons/auto_life_world/life_*.gd` | One file per module (economy, factions, people, gossip, weather and so on) |
| `docs/` | Start with `01-how-it-works.md`, `02-data-format.md`, `03-using-in-a-game.md` |
| `worlds/continent/`, `data/`, `demo/` | Demo worlds and the demo scene |
| `tools/` | World makers, the Azgaar map importer, `life_dice.mjs` (the dice in JavaScript) |

## Check

`bash test_local.sh` runs the tests on a local copy. It expects Godot 4.7.2 in the path written at its top; edit that
line for another machine. `node tools/life_dice.mjs --check` checks the dice.

## Branches and pull requests

The owner's rule, 2026-12-25:

- **Start from `handoff`.** Make a new branch from it and open your pull request into `handoff`, not `main`.
- **Claude merges, local models do not.** Claude merges pull requests into `handoff`, and the next work builds on that.
- **`main` gets only what the owner has approved.** Claude takes an approved pull request there, then brings `handoff` level
  with `main` again. `handoff` can hold work that is not approved yet, so approving one pull request does not move the rest of
  it: Claude carries over only that pull request's own commits. Keep each pull request to one change, so this stays easy.
- Never push straight to `handoff` or `main`, and never go around the review rule.
- No checks run on GitHub here: run the tests and put the result in the pull request.

## Old branches, not to be merged

`dnd` and `claude/project-thread-ttuy3y` hold the first version of the tabletop kit. The engine fixes in them are in
main (commit 1c47e88) and the kit moved to its own repo. The owner chose to delete `claude/project-thread-ttuy3y`.

## Rules and traps

- No tabletop code in the engine. The kit plugs in through `add_module`, `has_module` and `allows`.
- **Stored money is whole units, 100 to a coin.** World data, prices and rewards are in coins. Convert with
  `to_units()` and `coins()`, and change balances with `add_money()` or `pay()`.
- Dice are `LifeRng`, never Godot's own generator, so a seed gives the same world everywhere.
- After a change here, the kit must be re-pinned and tested: `bash tools/check_upstream.sh --repin` in the kit repo.
- License PolyForm Shield. This repo is public: no keys, home addresses, paths or a real campaign's lore.
