# skos

A Mac app that runs a full Linux desktop in a window. The Linux system is downloaded from GitHub, and everything you change is saved in your own private disk file on your Mac, which grows as you use it.

This folder is a ready-made workspace for an AI coding agent (such as **opencode**). You do not need to write any code.

## How to use it (3 steps)
1. **Unzip** this folder anywhere on your Apple Silicon Mac (for example Documents).
2. **Open Terminal**, go into the folder, and start the agent:
   ```
   cd "$HOME/Documents/skos"
   opencode
   ```
   (If opencode is not installed yet, see https://opencode.ai — install it, then connect an AI provider inside it with `/connect`.)
3. **Type one word and press Enter:**
   ```
   BUILD
   ```

The agent reads `AGENTS.md`, follows `docs/02-MASTER-PLAN.md`, and builds everything. If it needs something only you can do (a macOS popup, a GitHub sign-in), it stops and gives you a short numbered list. Do those steps, then type `BUILD` again; it continues where it stopped.

Type `/status` at any time for a plain-English progress summary.

## What is inside
| Item | Purpose |
|---|---|
| `AGENTS.md` | The agent's instructions, including the BUILD trigger |
| `STATUS.md`, `DECISIONS.md` | Progress and decisions (the agent keeps these updated) |
| `docs/` | Vision, architecture, step-by-step plan, overlay design, performance notes, references, risks, testing |
| `Package.swift`, `Sources/`, `Tests/` | Draft Swift code for the Mac app (never compiled yet; the agent finishes it) |
| `base-image/`, `.github/workflows/` | Draft scripts that build the Linux image on GitHub |
| `scripts/`, `packaging/` | Check, build, sign and package the app |
| `.opencode/commands/` | Shortcuts: `/build`, `/status`, `/verify` |

## Good to know
- Code home: https://github.com/arafsk/skos (the agent will check the repo exists and push to it; it may ask you to sign in to GitHub once).
- Apple Silicon Macs only (M1 or newer), macOS 13 or newer.
- The first real run downloads several GB. The agent will tell you before big downloads.
- Everything in this zip was prepared in advance and has not been compiled or run; the first phases of the plan are about proving and fixing it.
