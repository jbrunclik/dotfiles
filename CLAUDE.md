# dotfiles

macOS dotfiles, Catppuccin Mocha everywhere. This repo is **public**: no secrets,
hostnames, or employer-specific detail in tracked files.

## Layout

- `lib/links.sh` — the symlink manifest (`LINKS`) plus `REQUIRED_BINS`,
  `LOCAL_FILES`, the macOS settings (`DEFAULTS`) and the Dock's contents
  (`DOCK`). `install.sh` and
  `drift.sh` both source it. It also sources `links.sh` from the private
  overlay (`~/src/dotfiles-private`, a private repo; `install.sh` clones it
  with gh when missing) when present:
  `PRIVATE_LINKS` for work config and personal hosts. A new `*.local` file
  worth carrying between machines goes there, never in this repo. Secrets
  never go in either repo.
- `install.sh` — Brewfile, symlinks, macOS `defaults`, Finder default apps,
  Claude Code bootstrap, VS Code extensions. `drift.sh` reports divergence.
  It takes no options (`--help` just prints usage) and is safe to rerun.
- `thaw-layout` — the menu bar layout in `config/thaw/layout`, compared with
  and applied to Thaw.
- `brew-autoupdate` (weekly, launchd: `config/launchd/`; `drift.sh` runs after it) and `dotfiles-update`
  (on demand: Neovim plugins with rollback, mise, App Store, casks).
- `Formula/` — this repo as a Homebrew tap (`jbrunclik/dotfiles`, tapped
  from its local path): patched formulae, now borders. Homebrew sees a
  formula change only once committed, then `brew update`.
- `config/<tool>/` — per-tool config; most files are symlinked into place, so
  editing the repo file changes the live config.
- `GUIDE.md` — user-facing reference for every shortcut and workaround.
  `README.md` — what's included and how to install.

## After every change: keep everything in step

A change isn't done until everything derived from it is updated, in the same
commit. Go through what applies:

- **Any behavior** (shortcut, remap, setting, workaround, new tool): `GUIDE.md`,
  plus `README.md` when it changes what's included or what `install.sh` does.
  Document the non-obvious part — why it works this way and what to watch out
  for — not only the key.
- **A Hyper binding added, moved or renamed** (Hammerspoon `bindHyper` or a
  Karabiner rule): the on-screen cheatsheet follows by itself; then run
  `keyboardio-layers --apply` (the Model 100's lit Hyper layer is generated
  from the same data) and `keyboardio-backup`, and commit the backup. A new
  cheatsheet section or app needs a color in `keyboardio-layers`
  (`SECTION_COLORS`, `APP_COLORS`, `KARABINER_COLORS`; 16 colors max) and a
  row in the GUIDE's color table.
- **Anything changed in Chrysalis** (keymap, macros, colors): quit Chrysalis,
  run `keyboardio-backup`, commit. If the base layer changed, rerun
  `keyboardio-layers --apply` first — the Hyper layer is built from it.
- **Printed cheatsheet and README images**: after Hyper bindings or the GUIDE's
  keyboard tables change, run `hyper-cheatsheet --readme` (refreshes the two
  images in `docs/`, commit them) and tell the user to rerun `hyper-cheatsheet`
  and reprint.
- **README.md is the GitHub storefront**: keep its Highlights and tables true
  when a headline feature appears, changes or goes away.
- **A new app with a menu bar icon**: decide its Thaw section; if not Hidden
  (the default), drag it on each display and Update that display's profile,
  then `thaw-layout --capture` on the Dell. Capture puts a new icon in
  `~/.config/thaw/layout.local`; move its line to `config/thaw/layout` only
  if it isn't work-only.
- **A new tool**: the public `Brewfile`, or `~/Brewfile.local` for work or
  machine-only tools (never MDM-installed apps); `REQUIRED_BINS` too if a config
  shells out to it.
- **A macOS setting**: `DEFAULTS` in `lib/links.sh`, and apply it on this
  machine.
- **Last**: `./drift.sh` is clean.

## Conventions

- A tool that a config shells out to goes in both `Brewfile` and
  `REQUIRED_BINS` in `lib/links.sh`. CI asserts they agree.
- macOS settings worth keeping go in `DEFAULTS` in `lib/links.sh`, next to
  the existing ones: `install.sh` writes them, `drift.sh` checks them. Apply
  them on this machine too.
- `~/.gitconfig` is a symlink to the tracked `gitconfig`, so
  `git config --global` and `git maintenance start` write into the repo.
  Machine-local git config goes in `~/.gitconfig.local`, name, email and
  signing key in `~/.gitconfig.identity` (private overlay); check `gitconfig`
  diffs for absolute `/Users/...` paths before committing.
- Everything we build ourselves (panels, notices, menu bar items, scripts'
  output, generated images) uses Catppuccin Mocha: exact palette values, never
  a hand-mixed near miss. Panels and notices are Surface 0 glass; translucent
  white and black are fine for highlights, hairlines and shadows. Exceptions:
  the menu bar band's black over the notch, the keyboard LEDs (saturated, see GUIDE), and the printed
  cheatsheet (Latte, for white paper).
- Text in a key cap, badge or bar is centred by what's drawn, not by its line
  box: in a panel's page call `centerCaps` (`keycaps.js`) after rendering, and
  measure a screenshot rather than judge by eye.
- Hyper is Cmd+Option+Ctrl+Shift. Before binding a Hyper chord, check
  `GUIDE.md` for what's taken. macOS reserves `Hyper+,` `Hyper+.` `Hyper+/`
  (sysdiagnose); only Karabiner can use them.

## Tool gotchas

- **Karabiner** reformats `karabiner.json` on save, and `~/.config/karabiner`
  is a directory link because it replaces file symlinks. After hand edits,
  reload with
  `launchctl kickstart -k gui/$(id -u)/org.pqrs.service.agent.Karabiner-Console-User-Server`,
  then commit the file as Karabiner rewrote it.
- **Hammerspoon** reloads itself when a `.lua` file in `config/hammerspoon/`
  is saved. Query live state with `hs -c '<lua>'`; don't run `hs -c 'hs.reload()'`
  in the foreground, it hangs. In scripts, give `hs` `</dev/null` — it reads
  commands from stdin when that isn't a terminal and otherwise waits forever. Never memoize window state — derive it from live
  positions (the one exception: Hyper+Down's `lastMove`, used only to
  restore). Use `notice(icon, text)` (`notice.lua`, never plain `hs.alert`) only for
  state feedback (mute, errors), not routine actions. `init.lua` has
  the bindings, windows, apps, launcher and cheatsheet; every other part is a
  file of its own (`zoom.lua`, `audio.lua`, `resourcemonitor.lua`…) that gets
  what it needs as arguments. Keep it so: past Lua's limit of 200 locals in a
  file nothing loads. Edit a copy first, since every save goes live.
  A one-shot timer is `after(sec, fn)`, or `hs.timer.doAfter` with its result
  kept: one nothing refers to can be garbage-collected before it fires (the
  mock does that too).
  Bind Hyper keys with `bindHyper(key, section, id, description, fn)` (it binds by
  physical key code, so shortcuts survive the Czech layout; `id` is the
  action's fixed name in the usage log — a new one per action, never renamed). Look apps up
  with `getApp`/`launchApp` and add them to `BUNDLE_IDS` — never
  `hs.application.get("name")`, which can return a helper process (Zoom's
  "zoom.us Sidebar Web Content"). Write
  Karabiner rule descriptions as `[App: ]Hyper+<keys> → <action>`: the
  hold-Hyper cheatsheet is generated from both.
- **Thaw** keeps the layout in `config/thaw/layout` (the Dell/default
  layout); per-display profiles override it. Never `thaw-layout --apply` on
  the MacBook — it overwrites that profile until the next display switch.
  Thaw won't move an icon into Visible from a collapsed section, nor
  reorder icons within a section (`--apply` sets sections only): ask the
  user to drag, Profiles → Update, then `--capture`. The profile's
  `itemOrder` is the truth; `savedSectionOrder` lags. Update a profile only
  while on its display. An icon ID
  containing a UUID trips gitleaks: add that exact value to
  `.gitleaks.toml`, never a broader pattern.
- **Ghostty** doesn't watch its config: Cmd+Shift+, (or the Ghostty >
  Reload Configuration menu) before testing in a new tab. Validate with
  `/Applications/Ghostty.app/Contents/MacOS/ghostty +validate-config`.

## Verifying changes

A PostToolUse hook (`.claude/hooks/check-config.sh`) validates each edited file
— shellcheck, JSON, Lua syntax, Karabiner lint, Ghostty config. Beyond that:

- `./drift.sh` — symlinks, packages, required binaries, local files.
  `--quick` skips the slow checks while iterating; run it in full before
  committing.
- `lua tests/hammerspoon/run.lua` — the real `init.lua` under a fake `hs`
  (`mock.lua`): window keys pressed against fake windows and screens
  (`windows_test.lua`), audio setups switched as fake devices come and go
  (`audio_test.lua`), the Studio layer's Shelly requests (`studio_test.lua`),
  Slack parked on your own DM (`slack_test.lua`), the border hidden during
  Mission Control (`missioncontrol_test.lua`), the launcher's keys, panel
  and unread mail (`launcher_test.lua`), the notices' icons (`notice_test.lua`),
  the hold-Hyper overlay (`cheatsheet_test.lua`), the window and meeting
  picker (`picker_test.lua`), the Claude sessions on Hyper+F (`claude_test.lua`), where
  each link opens (`urlrouter_test.lua`), Zoom mute bursts against a Zoom that shows each
  toggle late (`zoommute_test.lua`), the menu bar resource monitor's
  colours, swap dot, mic/camera pills and click panel from fake CPU,
  memory, sysctl readings, a fake Zoom and fake cameras
  (`resourcemonitor_test.lua`), and the Hyper layer
  checked for collisions, the
  cheatsheet description form and a GUIDE.md row per key
  (`bindings_test.lua`). Run it after changing Hammerspoon, `karabiner.json`
  or GUIDE.md; the hook doesn't, as it never executes repo code. A
  window-key change gets a test; check a new one fails without the change
  (`HS_CONFIG` etc. point it at a broken copy).
- `python3 tests/second_opinion_test.py` — the `/second-opinion` skill's
  `ask.py` against fake providers: what it redacts, refuses and spends
  (`ASK_PY` points it at a broken copy). Run it after changing the script.
- CI (`.github/workflows/ci.yml`) runs gitleaks over the whole history, shellcheck, Python/Lua/JSON/YAML/TOML
  syntax, the Hammerspoon tests and the Brewfile ↔ `REQUIRED_BINS` check on
  every push; its macOS job links into an empty `$HOME` twice and typechecks
  the Swift helpers. A new shell script goes in the Shellcheck step's list
  (and the hook's), a new Python one in the syntax step's.
- Keyboard and GUI behavior can't be exercised from a shell: apply it, check
  the tool's log or state, then ask the user to press the keys.

## Commits

One commit per finished, verified change, with docs in the same commit.
Messages start with the area (`Karabiner:`, `install.sh:`, `Docs:`) and the
body explains why. Push only when asked.
