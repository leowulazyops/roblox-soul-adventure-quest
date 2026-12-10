# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

A Roblox game ("Soul x Adventure Quest") written in Luau and synced into Roblox Studio with Rojo. It is at the template stage: the scripts in `src/` are still the Rojo placeholders.

## Toolchain and commands

Tools are pinned in `rokit.toml` and managed by [Rokit](https://github.com/rojo-rbx/rokit). Currently that is only Rojo 7.7.1. Add tools with `rokit add <tool>`.

- `rojo serve`: live-syncs `src/` into an open Studio session through the Rojo Studio plugin. This is the normal dev loop.
- `rojo build -o "Roblox soul x adventure quest.rbxlx"`: builds a place file from scratch. The output is gitignored.
- `rojo sourcemap -o sourcemap.json`: generates the sourcemap for luau-lsp. The output is gitignored.

The project has no linter, formatter, or test runner set up yet (no selene, StyLua, or TestEZ/Jest-Lua).

## Architecture

`default.project.json` is the single source of truth for where code lands in the Roblox DataModel:

| Filesystem    | DataModel location                            | Runs on               |
|---------------|-----------------------------------------------|-----------------------|
| `src/shared`  | `ReplicatedStorage.Shared`                    | Both (ModuleScripts)  |
| `src/server`  | `ServerScriptService.Server`                  | Server                |
| `src/client`  | `StarterPlayer.StarterPlayerScripts.Client`   | Client                |

Rojo file-naming conventions decide the instance type:
- `init.server.luau` turns its folder into a `Script`.
- `init.client.luau` turns its folder into a `LocalScript`.
- A plain `.luau` file becomes a `ModuleScript`.

Sibling files in `src/server` or `src/client` become children of that script. Require them with `require(script.ModuleName)`. Shared modules are required from `game:GetService("ReplicatedStorage").Shared`.

The project file also defines the Workspace `Baseplate` and the `Lighting`/`SoundService` properties. Change those in `default.project.json`, not in Studio, or the next sync or build will overwrite your change.

`Place1.rbxl` is a committed Studio place file. Anything built in Studio outside the paths Rojo manages, such as maps and models, lives only in that binary file, so text diffs do not show those changes.

## Roblox Studio MCP

A Roblox Studio MCP server is available. Per its instructions, before doing Roblox work, call `list_roblox_skills` and `get_best_practices` and prefer the current APIs they recommend. Examples: the Input Action System over ContextActionService, and the Audio API over `Sound`.
