# Handoff: Auto-Life (the engine)

Written 2026-12-24. Read this first if you are a model or person picking the work up cold.

**Which branch to start from:** `handoff`. Finished work goes from there to `main`, see "Branches and pull requests". Nothing is waiting to be merged.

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

The owner's rule, 2026-12-25: **`handoff` is the place to work from. Finished work goes from `handoff` to `main`.**

- **Local models build this project from now on.** Claude joins only when the owner asks.
- **Working:** make a branch from `handoff` for each task. Merge it into `handoff` yourself and push, with no need to wait for
  anyone. Half-done work may sit there, but it must not break the build or the tests. Never force-push `handoff`.
- **Finished** means the whole task is done and its tests pass. Then open a pull request into `main`. **The owner merges it.** Never
  push to `main`, never merge into it yourself, and never go around the review rule.
- **Keep half-done work out of that pull request.** Do not open it from `handoff` itself, because that would bring everything in
  `handoff` along. Make a clean branch and copy over only the finished task's commits:

  ```bash
  git fetch origin
  git log --oneline --no-merges origin/main..origin/handoff   # find the task's commits
  git checkout -b finished/<task> origin/main
  git cherry-pick -x <commit> <commit>                       # oldest first
  git diff --stat origin/main                                 # only this task's files may show
  ```

  Run the tests again on this branch, then push it. If a commit does not apply because it needs other unfinished work, finish
  that work first. To make this easy, name the task in every commit message, and put changes to this file in commits
  of their own.
- **After the owner merges,** bring `handoff` level: `git checkout handoff && git pull && git merge origin/main`, then push.
- No checks run on GitHub here: run the tests and put the result in the pull request.

## What to do next

No task is open here. New engine work comes from the kit's list (`HANDOFF.md` in
[auto-life-ttrpg](https://github.com/Wizard815/auto-life-ttrpg)): when the kit needs something the engine lacks, add it here in
a generic way, then re-pin the kit.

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
