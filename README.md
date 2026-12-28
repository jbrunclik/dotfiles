# dotfiles

[![CI](https://github.com/jbrunclik/dotfiles/actions/workflows/ci.yml/badge.svg)](https://github.com/jbrunclik/dotfiles/actions/workflows/ci.yml)

A keyboard-first macOS setup, built around one **Hyper** key that works the
same on a MacBook and a Keyboardio Model 100. Catppuccin Mocha everywhere.

<img src="docs/model100.jpg" alt="Keyboardio Model 100 with the base layer's dim mauve-to-green gradient; Prog, Any and the butterfly key lit in their own colors" width="720">

## Highlights

- **One Hyper key, two keyboards.** Caps Lock on the MacBook, the thumb key
  on the Model 100 — Cmd+Option+Ctrl+Shift, a modifier no app uses. Shortcuts
  are bound to physical keys, so they stay put when switching to the Czech
  (QWERTZ) layout.
- **Windows and apps on one hand.** Hyper+Z/X/C/V tile a pair of apps side by
  side (press again to swap focus), Hyper+1–7 jump to an app,
  Hyper+Space then one letter
  reaches the rest (F Finder, V VS Code…; Shift+letter for "beside"),
  Hyper+A/S/D tile or maximize, and Hyper+R moves the split — one per
  screen, so every tiled window follows it. Messages and WhatsApp pop over the current layout and hide again
  (Hyper+T, Hyper+8); Zoom mutes from any app (Hyper+M, or one key on the Model 100),
  and Hyper+Return joins the meeting about to begin.
- **A nav layer under the right hand.** Hyper+H/J/K/L are arrows; U/I page,
  O/P line start/end, B/W word jumps — in every app, terminal included.
- **It documents itself.** Hold Hyper alone for an on-screen cheatsheet; hold
  it on the Model 100 and the bound keys light up by what they do; run
  `hyper-cheatsheet` for a printable PDF. All three are generated from the
  config, so they can't drift from it.
- **Keyboard firmware as code.** The Model 100's keymap and colors are backed
  up into the repo and its lit Hyper layer is generated from the dotfiles.
- **Kept honest.** `drift.sh` checks the machine against the repo, CI lints
  and tests every push, global pre-commit and pre-push hooks scan for secrets, and a Claude Code
  hook validates every config file as it's edited.

| On screen: hold Hyper | On the desk: `hyper-cheatsheet` |
|---|---|
| <img src="docs/hyper-cheatsheet-overlay.png" alt="On-screen Hyper cheatsheet listing every binding by section" width="520"> | <img src="docs/hyper-cheatsheet-print.png" alt="Printable A4 cheatsheet, Hyper page" width="400"> |

See **[GUIDE.md](GUIDE.md)** for every shortcut, the reasoning behind it, and
what to watch out for.

## What's included

**Terminal and shell**

| Component | Tool | Config |
|---|---|---|
| Terminal | [Ghostty](https://ghostty.org/) — tabs on Hyper+,/., `sudo` keeps its terminfo | `config/ghostty/config` |
| Shell | Bash + [Starship](https://starship.rs/), [fzf](https://github.com/junegunn/fzf) on `fd` with previews, [zoxide](https://github.com/ajeetdsouza/zoxide) | `bash_profile`, `inputrc`, `config/starship.toml` |
| Modern CLI | `bat`, `eza`, `fd`, `ripgrep`, `sd`, `dust`, `btop`, `delta`, `difftastic`, `jless`, `tldr`, `bat-extras`, `just`, `hyperfine`, `tokei` | `Brewfile`, `config/bat/` |
| Runtimes | [mise](https://mise.jdx.dev/) for Node, Go and Java; `uv` and `ruff` for Python | `config/mise/config.toml` |
| SSH | Agent, keepalive, one reused connection per host | `ssh_config` |
| GnuPG | Passphrase/PIN in a pinentry-mac dialog, so gpg works without a terminal | `config/gnupg/` |

**Keyboard and windows**

| Component | Tool | Config |
|---|---|---|
| Hyper key, nav layer | [Karabiner-Elements](https://karabiner-elements.pqrs.org/) — Caps Lock is Hyper when held, Backspace when tapped | `config/karabiner/` |
| Keyboardio Model 100 | Firmware keymap with a lit Hyper layer and a Studio layer for the room's Shelly covers and lights — `keyboardio-layers`, `keyboardio-backup` | `config/keyboardio/model100.json` |
| Windows, apps, cheatsheet | [Hammerspoon](https://www.hammerspoon.org/) — layouts, app focus, Messages, Zoom mute and join, audio setups that follow the headset and the dock, a Dock-like one-key launcher, Slack parked on your own DM so nothing gets marked read, a link router (work → Chrome, rest → Dia); reloads on save | `config/hammerspoon/` |

**Editors and Git**

| Component | Tool | Config |
|---|---|---|
| IDE | [VS Code](https://code.visualstudio.com/) with Catppuccin, Ruff, ESLint, Prettier | `config/vscode/` |
| Editor | [Neovim](https://neovim.io/) with LSP, Treesitter, fzf-lua | `config/nvim/` |
| Git | [delta](https://github.com/dandavison/delta), [lazygit](https://github.com/jesseduffield/lazygit), [gh](https://cli.github.com/), secret-scanning pre-commit hook | `gitconfig`, `config/git/hooks/`, `config/gh/` |
| Project picker | `p`: jump to a Claude Code session running in Ghostty, or pick a repo and start one | `project-picker`, `bash_profile`, Hyper+F |
| Claude Code | [ccstatusline](https://github.com/sirmalloc/ccstatusline) status line matching Starship, a Catppuccin Mocha theme, `/second-opinion` from another model, `/handoff` to a fresh session | `config/ccstatusline/`, `config/claude/` |

**macOS**

| Component | Tool | Config |
|---|---|---|
| System settings | Fast key repeat, Dock on the right with its apps in a set order, fixed Spaces, Touch ID for `sudo`, … | `install.sh`, `lib/links.sh` |
| Focused window | [JankyBorders](https://github.com/FelixKratz/JankyBorders) — a Catppuccin blue border around the focused window; tiled windows keep a gap from the screen edges so all of it shows. Patched to stay out of Zoom's share picker and out of screenshots, and to follow macOS 27's window corners | `config/borders/bordersrc`, `Formula/borders.rb` |
| Resource monitor | Hammerspoon menu bar item: CPU and memory as small meters shaped like a chip and a memory stick, to go with AlDente's battery; Peach or Red only under load (memory by pressure, not "used"), a panel on click in AlDente's style (graphs, memory breakdown, top apps); Apple's mic and camera symbols, red when you're live (click the mic to mute) | `config/hammerspoon/init.lua`, `monitor-panel.html` |
| Dark menu bar | Hammerspoon draws a Catppuccin Crust band into the wallpaper under macOS 26's transparent menu bar, so it stays dark over any picture | `config/hammerspoon/menubarband.lua` |
| Wallpaper | Generated Catppuccin Mocha wallpaper — folds of blue silk — at each screen's exact size, Mac, iPhone and iPad — `wallpaper`; `install.sh` sets it, `drift.sh` checks it | `config/wallpaper/` |
| Default apps | Finder "open with" per file type — text/code → VS Code, media → IINA, archives → The Unarchiver | `config/finder/default-apps` |
| Utilities | [Maccy](https://maccy.app/) clipboard, [Shottr](https://shottr.cc/) screenshots, [Thaw](https://github.com/thaw-app/Thaw) menu bar icons (layout in a file, `thaw-layout`), AlDente, KeepingYouAwake, [AltTab](https://alt-tab-macos.netlify.app/) window switcher on Cmd+Tab | `Brewfile`, `install.sh` |
| Packages | [Homebrew](https://brew.sh/), App Store apps via `mas` | `Brewfile` |

Font: [Maple Mono NF](https://github.com/subframe7536/maple-font), a rounded
monospace with Nerd Font icons.

## Install

```bash
xcode-select --install    # git, swiftc; skip if already installed
git clone https://github.com/jbrunclik/dotfiles.git ~/src/dotfiles
cd ~/src/dotfiles
./install.sh              # installs Homebrew first if it's missing
```

The clone is over https because a new Mac has no SSH key yet. Once the key is
set up (and added to GitHub), switch the remote:
`git remote set-url origin git@github.com:jbrunclik/dotfiles.git`.

The install script:

1. Stops with the installer open if the Xcode Command Line Tools are missing,
   and installs Homebrew if it's missing. On macOS's own Bash 3.2 it installs
   Homebrew's bash and carries on under that. Then installs packages from
   `Brewfile` (plus `~/Brewfile.local`, if present) and App Store apps via
   `mas` — sign in to the App Store first. A package that fails is reported,
   not fatal.
2. Symlinks every config file. An existing file is moved to `*.bak`, or
   `*.bak.<timestamp>` if a backup is already there (never over an earlier
   one); a link whose repo file is missing is reported and skipped. The
   Hammerspoon loader, a generated file rather than a link, gets the same
   backup. Clones and links the private overlay, if you have one (below), then
   installs the mise runtimes the linked config lists.
3. Sets macOS defaults — accent color, key repeat, Dock and Spaces, Finder
   extensions, Touch ID for `sudo` — the Dock's apps and their order, and a
   few app preferences (see
   [GUIDE.md](GUIDE.md#macos-settings)).
4. Sets Finder's default apps, configures Claude Code, installs VS Code
   extensions.
5. Warns about missing binaries and local-only files, then lists the manual
   steps (accessibility permissions, apps without a cask, and the `chsh`
   commands if your login shell isn't Homebrew's bash yet: the shell config
   here is bash's).

`install.sh` and `drift.sh` share one symlink manifest (`lib/links.sh`), so the
two can't disagree about what "installed" means. A private overlay's links
(below) go through the same manifest.

### Files not in this repo

**This repo is public — no secret belongs in a tracked file.** These are
created by hand:

| File | Contents |
|---|---|
| `~/.bash_profile.local` | Machine-local env vars and `PATH` entries, wrappers that pass a Keychain token to the one command needing it; sourced last |
| `~/Brewfile.local` | Work tools and this-machine-only apps; the `Brewfile` loads it if present |
| `~/.gitconfig.identity` | `[user]` name, email and signing key, `[filter "lfs"]` |
| `~/.gitconfig.local` | Git settings for this machine only: the repos `git maintenance` looks after |
| `~/.ssh/config.local` | Host entries |
| `~/.ssh/id_ed25519`, `.pub` | SSH key |

To carry these between machines, keep them in a **private overlay**: a
second (private) repo checked out at `~/src/dotfiles-private`, or wherever
`PRIVATE_DOTFILES` points. Its `links.sh` sets `PRIVATE_LINKS` in the
`LINKS` format, with paths relative to that checkout. `lib/links.sh` sources
it when present, so `install.sh` links those files and `drift.sh` checks
them. When the checkout is missing, `install.sh` clones
`PRIVATE_DOTFILES_REPO` with `gh`, after linking the public files (so gh's
config, with SSH remotes, is in place). Then it links the overlay and
installs its `Brewfile.local`, which the first `brew bundle` ran too early to
see. On a fresh Mac, gh isn't signed in yet: `gh auth login`, then re-run.
Without access to the repo it warns and goes on. Secrets stay out of it
too: a private repo is still a git history on every clone.

<details>
<summary>Examples</summary>

```gitconfig
# ~/.gitconfig.identity
[user]
    name = Your Name
    email = you@example.com
```

```ssh-config
# ~/.ssh/config.local
Host myserver
    HostName myserver.example.com
    User myuser
```

</details>

## Keyboardio Model 100

The keymap lives in the keyboard's firmware, edited with Chrysalis. Two
scripts keep it in the repo (quit Chrysalis first — it holds the port):

- `keyboardio-backup` — reads every setting Chrysalis would back up and
  writes `config/keyboardio/model100.json`; `--restore` writes it back
  (Chrysalis can't load this format itself).
- `keyboardio-layers` — builds the Hyper layer from the base layer and colors
  every layer: the Hyper layer by what each key does, read live from the same
  data as the on-screen cheatsheet. Dry run by default; `--apply` writes it and
  reads it back.

## Keeping it honest

- `./drift.sh` — symlinks (a dangling link, a missing repo file or a plain
  copy where a link belongs all count as drift), packages (missing is drift, merely outdated is a
  note), required binaries, local files, macOS settings, mise runtimes, Claude
  Code settings, literal secrets in Claude Code's config, Neovim parsers, VS
  Code extensions, Touch ID for `sudo`; a reminder when Time Machine hasn't
  finished a backup in a week. Non-zero exit on drift. A check whose
  tool fails (brew, mas, mise, code) says ERROR and the rest still run.
  `./drift.sh --quick` skips the slow ones (packages, secrets scan, Finder
  default apps, Thaw, VS Code: ~0.5 s instead of ~2.5 s) while iterating.
- `hyper-stats` — how often each Hammerspoon shortcut is pressed, and which
  never are, from a local usage log that stays out of the repo.
- Updates: a launchd agent upgrades Homebrew formulae (and Claude Code)
  every Monday, then runs `drift.sh`, whose findings show in the resource
  monitor's panel; `dotfiles-update` does the rest — Neovim plugins with a
  check and automatic rollback, mise, App Store, casks, a note when a patched
  formula falls behind upstream — and `drift.sh` says
  when it's due.
- CI lints every push: shellcheck (scripts, shell config, `bordersrc`), and
  the syntax of every Python script, Lua file, JSON, YAML and TOML file
  (VS Code's JSONC aside); and that every
  binary a config shells out to has a Brewfile entry. It also runs the
  Hammerspoon tests: the real config under a fake `hs`, window keys pressed
  against fake windows, audio devices plugged in and out, the Studio keys'
  Shelly requests, Slack's parking, the resource monitor's load colours, and the Hyper layer checked for collisions with
  Karabiner and for a GUIDE row per key. A macOS job checks every
  Brewfile formula and cask still exists (and isn't disabled or deprecated),
  links everything into an empty `$HOME` (twice: the rerun must change
  nothing), typechecks the Swift helpers, and validates the Ghostty config.
- Global git hooks run [gitleaks](https://github.com/gitleaks/gitleaks) in every
  repo: pre-commit on each commit, and pre-push on every commit about to leave
  the machine — the backstop for commits that skip pre-commit (git absorb's
  fixups, rebases, other libgit2 tools). CI scans this repo's whole history
  again on every push.
- Working on the repo with Claude Code: [CLAUDE.md](CLAUDE.md) holds the
  conventions and the after-every-change checklist, and a hook in
  `.claude/settings.json` validates each edited file — shellcheck, JSON, Lua,
  Karabiner lint, Ghostty config.
