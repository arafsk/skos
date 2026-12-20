# DECISIONS (agent: add a dated line for every real decision, incl. what you checked)

- Default engine: our own Swift app on Apple's Virtualization.framework + guest-side overlay (see docs/01-ARCHITECTURE.md, "Option A").
- Fallback engine: wrap/fork UTM with a QEMU qcow2 backing file (Option B). Switch only if Option A fails acceptance tests in Phase 3.
- First distro: Ubuntu 24.04 LTS ARM64 (it ships an `overlayroot` package that matches our design).
- Base image hosting: GitHub Releases, split into parts under 2 GB each.
- Project name: skos (app, folder, repo, data folder). Bundle id: com.arafsk.skos. Swift targets: `skos` (app), `SkosCore` (library).
- GitHub repo (decided by owner): https://github.com/arafsk/skos.git  (owner `arafsk`, repo `skos`). The repo may not exist yet: check with `gh repo view arafsk/skos`; if missing, create it (needs gh sign-in -> NEEDS HUMAN).
- Release tags: `base-*` = Linux base images; `v*` = app releases. Never use GitHub's "latest release" shortcut for base images; list releases and pick the newest `base-*` tag.
- Licence for app code: NOT DECIDED YET — recommend Apache-2.0 (matches UTM); confirm with owner.
