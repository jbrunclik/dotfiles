# Productivity Guide

A reference for all the tools, shortcuts, and workflows in this setup.
Bookmark this and revisit as you get comfortable — don't try to learn
everything at once.

## Terminal (Ghostty)

| Action | Shortcut |
|---|---|
| New tab | `Cmd+T` |
| Split right / down | `Cmd+D` / `Cmd+Shift+D` |
| Move between splits | `Alt+H/J/K/L` (also `Cmd+Option+Arrow`) |
| Resize a split | `Alt+Shift+H/J/K/L` |
| Zoom a split (toggle) | `Alt+Z` (also `Cmd+Shift+Enter`); `Alt+H/J/K/L` while zoomed zooms the next split |
| Equalize splits | `Alt+=` |
| Fullscreen | `Cmd+Enter` |
| Jump to previous / next prompt | `Cmd+Up` / `Cmd+Down` |
| Clear screen and scrollback | `Cmd+K` |
| Open a URL | `Cmd`+click |
| Find in scrollback | `Cmd+F` |
| Command palette (every action, searchable) | `Cmd+Shift+P` |
| Edit config | `Cmd+,` |
| Reload config | `Cmd+Shift+,` |
| Previous / next tab | `Hyper+,` / `Hyper+.` (Karabiner; Model 100: also `Fn+,` / `Fn+.`), `Ctrl+Shift+Tab` / `Ctrl+Tab`, or `Cmd+Shift+[` / `]` (U.S. layout only) |
| Move tab left / right | `Ctrl+,` / `Ctrl+.` (the `<` `>` keys) |

Prompt jumping (`Cmd+Up/Down`) needs shell integration, which is on: it scrolls
straight to the start of each command's output — the fastest way back through
a long build log or a Claude Code session.

**Splits and Neovim windows share the home row:** `Alt+H/J/K/L` moves between
Ghostty splits, `Ctrl+H/J/K/L` between Neovim windows. Ctrl can't do both —
the shell and Claude Code need `Ctrl+L` (clear) and `Ctrl+K` (kill to end of
line) — so the modifier says which layer you're moving in. They're bound to
physical keys, so the Czech layout doesn't move them. Each `Alt` key is only
taken when there's a split in that direction; otherwise it goes through to the
program, so readline's `Alt+L` (lowercase the next word) still works in a
single pane or the rightmost split. The catch: these keys no longer show in
Ghostty's menu.

**Tabs move on the same keys they switch on:** `Hyper+,/.` switches tabs,
`Ctrl+,/.` moves the current one (wrapping at the ends). Nothing is given up:
a terminal has no control character for `,` or `.`, so programs in it never
receive these chords, and Ghostty's own `,` shortcuts are on Cmd.

Things to know:

- **Programs can write the clipboard, but reading it asks.** A program in the
  terminal reads the clipboard through an escape code (OSC 52), which Ghostty
  prompts for (`clipboard-read = ask`). With `allow` any program, a remote
  host over ssh, or escape codes hidden in a `cat`'d file could read it
  silently — and it often holds a 1Password secret. Writes stay allowed:
  remote Neovim and tmux copy through them.
- **A long command finishing in the background rings and notifies.** A
  command that ran 10 s or more and ends while Ghostty isn't focused bounces
  the dock icon, puts 🔔 in its tab title (no sound) and posts a banner. The
  banner needs Ghostty allowed in System Settings → Notifications; if it's
  off, Ghostty logs `Error while requesting notification authorization` and
  only the bell shows.
- **Config changes need a reload before a new tab.** Ghostty doesn't watch its
  config file; new tabs use the config that was loaded last. Press
  `Cmd+Shift+,` first. Shell-integration changes then only reach new tabs.
- **`sudo` keeps Ghostty's terminfo.** `TERM=xterm-ghostty` is only described
  inside Ghostty.app, and `sudo` strips the `TERMINFO` variable that points
  there, so root TUIs failed with `Error opening terminal: xterm-ghostty`.
  `shell-integration-features = sudo` wraps `sudo` with
  `--preserve-env=TERMINFO`. `type sudo` should say "sudo is a function".

## Shell

### History search (readline)

Type the beginning of a command, then press **Up/Down arrow** to cycle
through only commands matching what you've typed. This is the single
biggest readline productivity boost.

Examples:
- Type `git` then press Up → cycles through your git commands
- Type `ssh` then press Up → cycles through your SSH sessions
- Type `docker` then press Up → cycles through docker commands

History keeps 100,000 lines with timestamps (`history | tail` shows when each
command ran). Every command is written to the file as it runs, and **Ctrl+R
searches every tab's commands**: it reads in what other tabs have run first.
Up-arrow sticks to this tab's own commands (until Ctrl+R pulls the others
in), so it doesn't jump between tabs. `~/.bashrc` only sources
`~/.bash_profile`: a non-login shell (typing `bash`, some editor terminals)
reads only `.bashrc`, and without it ran on bash's defaults — and on exit
trimmed the shared history file to 500 lines.

### Line editing (readline)

The same keys work in every readline prompt — bash, `python`, `psql`, `mysql`.

| Action | Shortcut |
|---|---|
| Start / end of line | `Ctrl+A` / `Ctrl+E` (or `Hyper+O` / `Hyper+P`) |
| Delete word back, stopping at punctuation | `Option+Backspace` |
| Delete back to the previous space (a whole path or URL) | `Ctrl+W` |
| Delete to start / end of line | `Ctrl+U` / `Ctrl+K` |
| Paste back what you just deleted | `Ctrl+Y` |
| Undo the last edit | `Ctrl+_` |
| Insert the previous command's last argument (repeat to go further back) | `Option+.` |
| Edit the current command in `$EDITOR` (nvim), run it on save and quit | `Ctrl+X` `Ctrl+E` |

Two shell shorthands worth knowing: `cd -` returns to the previous directory,
and `sudo !!` re-runs the last command with sudo.

The Option-based keys work because Ghostty sends Option as Alt
(`macos-option-as-alt`).

### Tab completion

- **Single tab** shows all completions (no need to double-tap)
- **Case-insensitive** — `cd doc` Tab → `cd Documents/`
- **Hyphen-underscore equivalent** — `my-proj` matches `my_proj`
- **git** completes subcommands, branches, remotes and options (`git che` Tab,
  `git switch ma` Tab), plus `git lfs` subcommands. It's the completion that
  ships with the Command Line Tools for Apple's git, loaded on first use.

### Startup

A new tab's shell starts in ~70 ms (it was ~185; measure with
`hyperfine -N 'bash -lic exit'`). Three things keep it there:

- **Completions load on the first Tab**, not at startup. Homebrew puts each
  tool's completion in `etc/bash_completion.d`, which bash-completion would
  source in full (~50 files, ~70 ms). `bash_profile` points it elsewhere and
  wraps `_comp_load` — what bash-completion and fzf both call on a command's
  first Tab — to source that command's file then; files named differently
  from their command (`aws_bash_completer`, …) are mapped there. A new
  tool's completion needs nothing.
- **Tool init scripts are cached** in `~/.cache/bash-init` for fzf, starship
  and zoxide, and rebuilt when Homebrew installs a new version of the tool.
  If a prompt or key binding looks stale after changing one of these tools'
  setup, delete that file. mise isn't cached: its script embeds the PATH it
  was made with.
- **`brew shellenv` is written out** rather than run.

**Non-interactive shells get only the first part of `bash_profile`**: PATH,
the mise runtimes and `~/.bash_profile.local`, no aliases, completions, prompt
or zoxide. That covers `bash -lc '…'` and Claude Code's Bash tool, where an
aliased `ls` or a `cd` that guesses breaks commands written for the real ones.
So an alias of yours doesn't exist there. Something they need goes above the
`$-` check. A Claude session keeps the shell it started with: restart it to
pick up a change.

### Prompt (Starship)

Left to right: user and host, directory, git branch and status, language and
tool versions, battery, then the last command's time if it took over 3 s.
Segments that only appear when they matter:

- **`REBASING 2/5`** (also MERGING, CHERRY-PICKING, BISECTING) after the git
  status, while one is in progress — so a half-finished rebase isn't
  forgotten.
- **`✦`** after the duration when a job is in the background (`Ctrl+Z`,
  `cmd &`), with a count from two — so a suspended `nvim` isn't left behind.
- **`󱃾 <context> (<namespace>)`** in a directory with Kubernetes files
  (`Chart.yaml`, `kustomization.yaml`, `helmfile.yaml`, a `k8s/` or `charts/`
  folder, …): the cluster the next `kubectl`/`helm` will hit.

### Fuzzy finder (fzf)

| Action | Shortcut |
|---|---|
| Search command history | `Ctrl+R` |
| Insert file path(s), with `bat` preview | `Ctrl+T` |
| Jump into a directory, with tree preview | `Alt+C` (Option+C) |
| Find files | Type then `**` Tab (e.g., `vim **` Tab) |
| Change directory | `cd **` Tab |

All of these walk the filesystem with `fd`, not `find`: hidden files are
included, while `.git` and anything gitignored (`node_modules`, build output)
are skipped. `Tab` multi-selects in `Ctrl+T`. `Alt+C` works because Ghostty
sends Option as Alt (`macos-option-as-alt`).

### Smart cd (zoxide)

**`cd <fragment>` from anywhere** — no `cd ~/src/...` first:

```bash
cd dotfiles        # a directory in ~/src (or ~) by name, from anywhere
cd dot             # zoxide: the best-ranked directory matching "dot"
cd src dot         # several fragments, matched in order along the path
zi                 # interactive fuzzy picker over everything zoxide knows
cd -               # back to where you were
```

`cd` is zoxide's: it first tries a plain `cd`, which also looks in `~` and
`~/src` (`CDPATH`), so any project under `~/src` works by its full name even
before zoxide has seen it — it prints where it went. Otherwise zoxide picks,
among directories you've been to, the one you visit most and most recently
that matches the fragments. A
directory in the current one always wins, and `CDPATH` isn't exported, so
scripts' `cd` is unaffected.

### Modern CLI tools

`cat`, `ls`, `top` and `vim` are aliased to the modern versions; the rest go by
their own names. `diff` and `du` are the real ones: delta and dust don't take
their options (`diff -qr`, `du -sh *`).

```bash
cat file.py        # syntax-highlighted output (bat)
ls                 # icons + git status + grouped dirs (eza)
ll                 # detailed listing, with a git status column
lt                 # tree view (2 levels)
fd .json           # find files matching pattern — not aliased over find (different arguments)
rg "TODO"          # search file contents (ripgrep) — not aliased, use rg directly
dust               # visual disk usage — not aliased over du
top                # process monitor (btop)
delta a.txt b.txt  # syntax-highlighted diff — not aliased over diff (still Git's pager)
glow README.md     # render markdown in terminal
tldr tar           # the handful of invocations you actually need (tlrc)
man rsync          # man pages are highlighted by bat (MANPAGER)
batgrep "TODO" src # rg results shown with bat, with context
batdiff            # git diff of the working tree, rendered by bat
just               # run a recipe from the project's justfile (lists them with `just --list`)
sd 'old' 'new' *.lua   # find-and-replace in files: ripgrep's regex, no sed -i quirks
tokei              # lines of code per language (code / comments / blanks)
hyperfine 'cmd1' 'cmd2'  # benchmark: many runs, mean ± spread, which is faster
pv dump.sql.gz | gunzip | psql mydb   # progress bar, speed and ETA for a pipe
```

`ls`, `ll` and `lt` use Catppuccin Mocha with a blue accent
(`config/eza/theme.yml`). It's linked into `~/Library/Application Support/eza`:
eza's man page says `~/.config/eza`, but on macOS it doesn't look there.
Rendered Markdown is Mocha too, in glow and in `gh pr view`, `issue view` and
`repo view` (`config/glamour/`). glow needs `GLOW_STYLE` and gh
`GLAMOUR_STYLE`, both set in `bash_profile`; piped output stays plain.

**`pv` goes wherever a pipe would leave you guessing.** Put it first, in place
of `cat`, and it knows the file's size, so it can show an ETA:

```bash
pv big.iso > /Volumes/USB/big.iso       # a copy with progress
tar cf - photos | pv -s 60g | ssh host 'tar xf -'   # -s: the size, when it can't know
pv -L 1m big.iso | ssh host 'cat > big.iso'         # limited to 1 MB/s
pv -d "$(pgrep -n gzip)"                # watch a command already running
```

`sd` is the replace half of `rg`: same regex syntax (no `\(` escaping), and it
edits in place the same way everywhere — `sed -i` takes different arguments on
macOS and Linux. `hyperfine` beats a single `time cmd`: it warms up, repeats
and reports the spread, so a 5 % difference is real or noise, not a guess.

`tldr` downloads its page cache on first use and refreshes it automatically.

### JSON processing (jq)

```bash
cat data.json | jq '.results[].name'    # extract nested fields
curl -s api/endpoint | jq '.'           # pretty-print JSON
jq -r '.[] | [.id, .name] | @csv' data.json  # convert to CSV
jless data.json                         # browse it: fold, search, copy a path
http GET api/endpoint | jless           # … or straight from httpie / curl
```

In `jless`: `j`/`k` move, `h`/`l` collapse/expand, `/` searches, `yp` copies
the path of the current node (`.results[3].name`) — paste it into `jq`.

Tips:
- `jq 'keys'` to see top-level keys in an object
- `jq -r` for raw output (no quotes around strings)
- `jq -e` to exit non-zero if result is null/false (useful in scripts)

### HTTP requests (httpie)

HTTPie is a human-friendly alternative to curl:

```bash
http GET api.example.com/users          # GET request
http POST api.example.com/users name=Jo # POST JSON
http -a user:pass api.example.com       # basic auth
https api.example.com Authorization:"Bearer $TOKEN"  # custom header
http --download example.com/file.zip    # download file
```

Tips:
- `http` for plain HTTP, `https` for HTTPS
- Request body: `field=value` for strings, `field:=123` for non-strings
- `http --print=HhBb` to show request+response headers+body
- Sessions: `http --session=myapi api.example.com` to persist auth/cookies

### CLI tips

- `bat` supports `bat file.py -l python` to force a language
- `fd` respects `.gitignore` by default — use `fd -H` to include hidden files
- `rg -t py "import"` to search only Python files
- `dust -d 2` to limit directory depth
- `gm` is always GraphicsMagick: `bash_profile` pins the alias to the Homebrew
  binary, so a `gm` = `git merge` shorthand (oh-my-bash used to define one) can't shadow it

### Runtime version management (mise)

```bash
mise use python@3.12   # pin Python 3.12 in current project
mise use node@22       # pin Node 22
mise ls                # show active versions
mise install           # install versions from .mise.toml
```

Mise creates a `.mise.toml` per project. When you `cd` into a project
with a `.mise.toml`, the correct versions activate automatically.

`latest` and `node@22` mean the newest release that is at least a week old
(`minimum_release_age` in `config/mise/config.toml`): a hijacked npm package
is usually found and pulled within days. It applies in every project; exact
versions aren't held back. When a security fix can't wait:
`MISE_MINIMUM_RELEASE_AGE=0s mise upgrade node`.

## Python workflow

| Concern | Tool |
|---|---|
| Package/project management | `uv` |
| Linting + formatting | `ruff` (replaces black, isort, flake8) |
| Type checking (VS Code) | Pylance (built-in Pyright) |
| Type checking (Neovim) | basedpyright |

### Project setup with uv

```bash
uv init myproject      # create new project with pyproject.toml
cd myproject
uv add requests        # add dependency (creates .venv automatically)
uv add --dev pytest    # add dev dependency
uv sync                # install all dependencies
uv run pytest          # run command in the project's virtualenv
```

uv replaces pip, pip-tools, virtualenv, and pyenv. It's 10-100x faster
than pip. Both VS Code and Neovim auto-detect the `.venv` it creates.

### Ruff (linting + formatting)

Ruff replaces Black, isort, flake8, pydocstyle, and pyupgrade with one tool.
It runs on save in both VS Code and Neovim. In VS Code, every save formats
and sorts imports, auto-save (switching away) included; the fix-all pass
runs only on ⌘S, because it deletes unused imports — one just added and not
used yet would vanish when you switch to the terminal.

```bash
ruff check .           # lint
ruff check --fix .     # lint + auto-fix
ruff format .          # format (Black-compatible)
```

Configure per-project via `pyproject.toml`:
```toml
[tool.ruff]
line-length = 88
[tool.ruff.lint]
select = ["E", "F", "I", "UP"]
```

### Type checking

- **VS Code**: Pylance (built-in Pyright) — set to "basic" mode
- **Neovim**: basedpyright — open-source fork with Pylance features
- **mypy**: where a project runs it (`[tool.mypy]`, a `make` target, CI), the
  VS Code mypy extension shows the same errors live, from the project's own
  config — Pylance's checker doesn't report the same ones. Neovim leaves
  mypy to `make`.

## Editor (Neovim)

Plugins: LSP (basedpyright, ruff, ts_ls, yamlls, lua_ls, bashls, jsonls,
taplo, dockerls), blink.cmp, nvim-treesitter, fzf-lua, gitsigns, lualine,
indent-blankline, which-key, conform.nvim, nvim-lint, mini.surround,
mini.pairs, oil.nvim.

Mason installs the LSP servers, but treesitter parsers are compiled by the
`tree-sitter` CLI and conform/nvim-lint shell out to `prettier`, `eslint_d`
and `shfmt` — all of them come from the `Brewfile`, and `drift.sh` verifies
them.

Plugin versions are pinned in the tracked `config/nvim/lazy-lock.json`, and
nothing checks for updates in the background. To update: `:Lazy update`, try
it, commit the lock. If an update breaks something, `:Lazy restore` goes
back to the locked versions (after `git checkout` of the lock, to an older
one).

### Getting around

| Action | Keys |
|---|---|
| Find files (also `Space f f`) | `Ctrl+P` |
| Live grep (search in files) | `Space f g` |
| Grep the word under the cursor | `Space f w` |
| Changed files (git status, with diff preview) | `Space g s` |
| Commits (with diff preview) | `Space g c` |
| Switch buffers | `Space f b` |
| Recent files | `Space f r` |
| File symbols | `Space f s` |
| Diagnostics | `Space f d` |
| Help tags | `Space f h` |

**Tip:** Press `Space` and wait — which-key will show all available
bindings.

### Files (oil.nvim)

A directory opens as a buffer listing its files — **edit the list to change
the files**, then `:w`. Oil shows every change and asks before applying it.

| Action | Keys |
|---|---|
| Open the current file's folder (again: up a level) | `-` |
| Open a file or folder | `Enter` |
| Rename (type a path to move) | `ciw` |
| Delete (to the Trash) | `dd` |
| Copy / move to another folder | `yy` / `dd`, then `p` there |
| New file (end with `/` for a folder) | `o` + name |
| Apply changes | `:w` |

`nvim .` opens Oil instead of netrw. Hidden files are shown — dotfiles are
most of what gets edited here.

### LSP (code intelligence)

| Action | Keys |
|---|---|
| Go to definition | `gd` |
| Find references | `grr` |
| Go to implementation | `gri` |
| Type definition | `grt` |
| Rename symbol | `grn` |
| Code action | `gra` |
| Document symbols | `gO` |
| Hover docs | `K` |
| Signature help (insert mode) | `Ctrl+S` |
| Next / previous diagnostic | `]d` / `[d` |
| Show diagnostic under cursor | `Ctrl+W d` |

The diagnostic message for the cursor's line shows at its end; other lines
only have the sign in the gutter, so a file full of warnings stays readable.
Floats (hover, signature help, `Ctrl+W d`) have rounded borders.

All but `gd` are Neovim's own defaults (0.11+), so they work the same in any
Neovim. The config only adds `gd`: mapping `gr` or `gi` itself used to shadow
them — and `gi` is Vim's "go back to where you last typed".

Language servers install automatically via Mason on first use.
Run `:Mason` to see status. Configured servers:
- **Python**: basedpyright (type checking, open files only — like Pylance's
  default) + ruff (linting/formatting)
- **TypeScript**: ts_ls
- **YAML**: yamlls
- **Shell**: bashls (shellcheck's warnings inline)
- **JSON**: jsonls; **TOML**: taplo; **Dockerfile**: dockerls
- **Lua**: lua_ls. Each Lua tree says which Lua it is in a `.luarc.json`:
  `config/nvim` is LuaJIT with Neovim's runtime as a library (so `vim.*` has
  types), `config/hammerspoon` is Lua 5.4 with `hs` and `spoon` as globals.
  Without them lua_ls flagged every `hs` and `vim` as undefined.

### Git (gitsigns)

| Action | Keys |
|---|---|
| Next changed hunk | `]h` |
| Previous changed hunk | `[h` |
| Stage hunk | `Space h s` |
| Reset hunk | `Space h r` |
| Preview hunk | `Space h p` |
| Blame current line | `Space h b` |

### Editing

| Action | Keys |
|---|---|
| Move lines down (visual mode) | `J` |
| Move lines up (visual mode) | `K` |
| Surround with quotes | `sa` + motion + `"` |
| Delete surrounding | `sd` + `"` |
| Replace surrounding | `sr` + `"` + `'` |
| Format buffer | `Space c f` |
| Next buffer | `Space b n` |
| Previous buffer | `Space b p` |
| Close buffer | `Space b d` |
| Taller / shorter split | `Ctrl+W +` / `-` |
| Wider / narrower split | `Ctrl+W >` / `<` |

`j` / `k` move by screen line through wrapped text, but with a count (`5j`)
by real lines — the ones the relative line numbers count. Ctrl+arrow resizing
isn't mapped: macOS takes Ctrl+←/→ to switch Spaces before Neovim sees them.

### Completion (blink.cmp)

| Action | Keys |
|---|---|
| Navigate popup | `Ctrl+N` / `Ctrl+P` |
| Accept selection | `Enter` (or `Ctrl+Y`) |
| Dismiss popup | `Ctrl+E` |

### Auto-formatting

Files are formatted on save:
- **Python**: ruff — safe fixes (e.g. unused imports removed), organize
  imports, format; the same as VS Code's on-save actions
- **TypeScript/JavaScript**: prettier
- **YAML/JSON/Markdown**: prettier
- **Shell scripts**: shfmt, 4-space indent with `case` branches indented
  (`-ci`). It also splits `{ …; exit 1; }` one-liners and drops column
  alignment, so the first save of an older script reformats more than the
  lines touched — commit that separately if the diff matters.
- **TOML**: taplo (through the language server)

## VS Code

Settings are symlinked from the dotfiles repo. Key features:

- **Catppuccin Mocha** theme + icons (matches terminal)
- **Maple Mono NF** font with ligatures
- **Python**: Pylance (type checking) + Ruff (lint, fixes, imports, format on
  save) + mypy where the project uses it
- **TypeScript/JS/YAML/JSON/Markdown**: Prettier (format on save); YAML also
  validated against its schema (GitHub Actions, compose, Kubernetes)
- **ESLint** shows problems in TS/JS as you type, with the project's own ESLint
  and rules, so nothing appears until `npm install` has run there. It only
  reports: no fixes on save, and Prettier stays the formatter
- **Shell**: ShellCheck as you type, shfmt on save (4 spaces, `-ci`, as in
  Neovim); **TOML**: Taplo (even-better-toml) on save
- **Makefiles**, **SQLite** files and **containers** (Container Tools,
  Dev Containers) have their extensions; telemetry is off
- **Auto-save** on focus change
- **Claude Code** in panel mode

Extensions are managed via `config/vscode/extensions.txt` and installed
by `./install.sh`. `./drift.sh` reports both missing and extra ones — an
extension installed from a recommendation prompt shows up as extra until
it's listed or uninstalled. Dependencies of listed extensions (Jupyter's
helpers, the Python extension's) don't count.

## Claude Code

`install.sh` runs `config/claude/bootstrap.sh`: it merges
`settings.base.json` into `~/.claude/settings.json` (auto mode, the status
line, …) and installs the plugin set. `drift.sh` reports a base setting that
has gone missing.

**`p` goes to a project, or to Claude already working in one:**

```bash
p                  # running sessions first, then the repos in ~/src
p dot              # the same, filtered; a single match is picked at once
p -w dot           # start Claude in a git worktree of its own
```

- **A dot is a session running in a Ghostty tab**: green, your turn (listed
  first); blue, working. Return brings its tab to the front.
- **`+ another` starts a second session** in a repo that has one. Use `p -w`
  for it, or both edit the same files.
- **The rest are repos**, most visited first (zoxide). Return goes there and
  starts Claude; Esc does nothing.
- **Hyper+F is the session part from any app.**
- Sessions elsewhere (VS Code, background ones) aren't listed: `claude agents`
  shows the background ones.
- The list is the `project-picker` script; `p` is a function in
  `bash_profile`, as a script can't change its shell's directory. Tabs are
  matched by terminal device, not title, which takes Ghostty 1.4 or later.
  macOS may ask once whether the app you run it from may control Ghostty.

- **The colors are Catppuccin Mocha**, from
  `config/claude/themes/catppuccin-mocha.json` (`theme` in
  `settings.base.json` selects it). Claude stays orange (peach); the input
  box shows the mode: mauve accepts edits, teal plans, pink is a `!` command.
  Diff backgrounds are the same as [delta's](#git). Saving the file recolors
  running sessions. A token it doesn't name, such as one a new version adds,
  comes from the built-in dark theme, and a misspelled one is ignored without
  a warning. Highlighted code stays Monokai: a theme can't change it. Only
  `"base": "dark-ansi"` does, through Ghostty's palette, but it also turns the
  red and green diff backgrounds grey.
- **Plugins, kept lean:** frontend-design, context7, claude-md-management,
  security-guidance and three LSP plugins. Every skill Claude can trigger
  costs context on each turn, and overlapping ones make it pick the wrong
  one.
- **No workflow plugin, on trial since 2026-12-23:** superpowers (brainstorm,
  plan, TDD, debugging, review) is off, as it adds its process to every
  session, small ones too. It stays installed: `claude plugin enable
  superpowers@claude-plugins-official` brings it back. A repo command that
  calls a `superpowers:` skill finds nothing meanwhile. Matt Pocock's
  `mattpocock-skills` (official marketplace) is the leaner alternative; they
  overlap almost entirely, so one, not both. Built in already:
  `/code-review`, `/simplify`, `/security-review`.
- **`/second-opinion [fable|neon|astra] [what]`** has another model review a
  diff, plan or document, then checks its findings. Fable, the default, runs
  inside Claude; Neon (Google) and Astra (Microsoft Foundry) only when you name
  them, as the material goes to them. Before that it shows the files, what it
  redacted (gitleaks plus its own patterns: most credentials, not all, and no
  names or figures) and the highest cost, and asks above $5. The keys are in
  the [Keychain](#secrets-in-the-shell-the-keychain-not-a-file):
  `GEMINI_API_KEY`, `FOUNDRY_ENDPOINT` and `FOUNDRY_API_KEY`. Model names and
  prices are at the top of `config/claude/skills/second-opinion/ask.py`; update
  both when a model changes.
- **`/handoff [what's next]`** ends a long session cheaply: it writes a page
  on the goal, state, decisions, approvals and dead ends to
  `~/.claude/handoffs/`, and gives a line to paste after `/clear`. Every turn
  resends the whole conversation, so a full one costs more and follows
  instructions less well. Use it when the topic changes or a piece of work is
  done, not only when the status line's context percentage is high. Unlike
  `/compact`, which summarizes everything and stays in the session, it keeps
  only what the next job needs, in a file you can read and correct first. Only
  you can start it, so it takes no context until then. Handoffs aren't in any
  repo and nothing deletes them. The idea is Matt Pocock's.
- **LSP plugins** (`pyright-lsp`, `typescript-lsp`, `lua-lsp`) give Claude
  diagnostics after each edit, go-to-definition and references. They launch
  `pyright-langserver`, `typescript-language-server` and
  `lua-language-server` from PATH — all in the Brewfile; without them the
  plugins silently do nothing. The TypeScript one needs the project's own
  `typescript` in `node_modules`; Lua reads each tree's `.luarc.json`. A
  repo's `.luarc.json` can name a Lua `runtime.plugin` for the server to run:
  through Claude Code's plugin it isn't loaded, and Neovim's lua_ls asks
  first (both tested); only `lua-language-server --check` runs it unasked, so
  don't use that on a repo you don't trust.
- **A failed check stops what follows it, even through a pipe.** A
  SessionStart hook in `settings.base.json` turns on `pipefail` for Claude's
  shell commands (through `CLAUDE_ENV_FILE`). Without it, `make test | tail
  && git push` pushes after a failed test, as the pipe returns `tail`'s
  status. It doesn't cover `;`. The side effect: `big-output | head` now
  returns 141, since `head` closes the pipe early. Your own shell is
  unchanged.
- **Effort isn't in the settings:** current models ignore `effortLevel` in
  `~/.claude/settings.json` and start at medium. `/effort high` raises it, per
  model.
- **Transcripts are kept for 120 days** (`cleanupPeriodDays`; Claude Code
  deletes them after 30 by default), so past sessions can be reviewed. They
  hold everything a session saw, secrets included.
- **No Bash sandbox** (`sandbox.enabled`). It confines Claude's shell commands
  to writes in the project and `$TMPDIR`, and network to allowed hosts. Here
  it would break most of what Claude runs — git over SSH, `gh`/`glab`,
  `brew`, `docker`, `open`/`osascript`, `hs`, anything writing to `~/.cache`
  or `~/Library` — and by default a blocked command is simply retried outside
  it (auto mode's classifier approves that), so it adds little. Reads stay
  open either way (`~/.ssh` included). Worth it per project when Claude will
  run code you don't trust: `/sandbox` there (saves to that repo's
  `.claude/settings.local.json`), with `allowUnsandboxedCommands: false` and
  `failIfUnavailable: true` to make it binding.

## Text editing everywhere (macOS)

These work in any native text field — Mail, Notes, Slack, browsers, VS Code —
and most also in Ghostty. Add `Shift` to any movement to select instead.

| Action | Shortcut |
|---|---|
| Word left / right | `Option+Left` / `Option+Right` (or `Hyper+B` / `Hyper+W`) |
| Line start / end | `Cmd+Left` / `Cmd+Right` (or `Hyper+O` / `Hyper+P`) |
| Document start / end | `Cmd+Up` / `Cmd+Down` |
| Delete word back / forward | `Option+Backspace` / `Option+Fn+Backspace` |
| Delete to line start | `Cmd+Backspace` |
| Forward delete | `Fn+Backspace` (or `Hyper+Backspace`) |
| Paste without formatting | `Cmd+Option+Shift+V` (Notion: `Cmd+Shift+V`) |

macOS text fields also understand the emacs keys from the shell: `Ctrl+A`/`E`
(line start/end), `Ctrl+K` (delete to line end) and `Ctrl+Y` (paste it back),
`Ctrl+D` (forward delete).

## macOS essentials

| Action | Shortcut |
|---|---|
| Switch to any window, with previews (AltTab) | `Cmd+Tab` (keep Cmd held: Tab / Shift+Tab to move, release to pick) |
| Switch between the current app's windows (AltTab) | ``Cmd+` `` |
| Show / hide dotfiles in Finder and open/save dialogs | `Cmd+Shift+.` |
| Type a path in Finder or any open/save dialog | `Cmd+Shift+G` |
| Move a file (cut + paste) in Finder | `Cmd+C`, then `Cmd+Option+V` |
| Emoji and symbol picker | `Cmd+Ctrl+Space` |
| Lock the screen | `Cmd+Ctrl+Q` |
| Keep the Mac awake (no sleep, screen stays on) | Click the cup in the menubar (KeepingYouAwake), or Hyper+0 |

**AltTab** replaces both of macOS's switchers. macOS's Cmd+Tab picks an
*app* and brings all its windows; AltTab picks a *window* — every window of
every app, minimized and other-Space ones included, with a thumbnail. Cmd+`
does the same for the front app's windows only. Its two shortcuts live in
`DEFAULTS` (`lib/links.sh`) as AltTab's own archived shortcut values; the
second one needs AltTab Pro (licensed here). Change them in AltTab's settings,
then copy them back with `defaults export com.lwouis.alt-tab-macos -`.
Hammerspoon's `hs.window.switcher` would be the in-repo alternative, but it's
slow with many windows and has no live previews.

## Finder default apps

`config/finder/default-apps` lists which app opens which file type; `./install.sh`
applies it and `./drift.sh` reports anything that has drifted. Text, config and
source files go to VS Code (out of the box they land in TextEdit, Notion, Claude
Desktop, Cursor, or Ghostty — which *executes* a double-clicked `.sh`). HEIC and
camera RAW go to Preview instead of GIMP; audio and video go to IINA (QuickTime
cannot play `.mkv` or `.webm`, and Music imports a double-clicked `.mp3` into the
library); `.rar` and `.7z` go to The Unarchiver.

Two things to know:

- macOS shows a "Do you want all documents with the extension … to open with …?"
  dialog for every type that actually changes. No supported API avoids it. Types
  already set correctly are skipped, so it only happens on first run or after
  something else claims a type.
- An app can only be assigned types it declares in its `Info.plist`. `.env`, `.tf`
  or `.jsonc` cannot be sent to VS Code because VS Code does not declare them.
  Check what an app declares with:

  ```bash
  plutil -convert json -o - "/Applications/Visual Studio Code.app/Contents/Info.plist" \
    | jq -r '.CFBundleDocumentTypes[].CFBundleTypeExtensions[]?' | sort -u
  ```

To add a type, append `<bundle id>  .<ext>` to the list. Find a bundle id with
`osascript -e 'id of app "Preview"'`.

## Wallpaper

`wallpaper` generates an abstract Catppuccin Mocha wallpaper — **Silk**: a sheet
of blue silk folding over itself in the dark, its edge glowing teal — at each
screen's exact pixel size, and sets the Mac's:

| File (in `~/Pictures/Wallpapers/`) | For |
|---|---|
| `silk-5120x2880.png` | 5K external display |
| `silk-3024x1986.png` | 14" MacBook Pro (2026) |
| `silk-1206x2622.png` | iPhone 17 Pro lock screen — save to Photos, then Settings → Wallpaper |
| `silk-home-1206x2622.png` | iPhone 17 Pro home screen — the same fold, dimmer and softer, so icons read clearly |
| `silk-2420x2420.png` / `silk-home-2420x2420.png` | iPad Pro 11" (2024) lock / home screen. Square, the screen's long side (2420 × 1668): iPadOS turns the wallpaper with the device, so it has to fill portrait and landscape |

In iOS, add the lock screen image, then choose **Customize Home Screen → Photos**
and pick the home version, so the pair stays together. Leave both unzoomed and
turn Perspective Zoom off: the files are the screen's exact size. The phone version is composed for the tall screen (one broad fold, dark space
for the clock), not cropped from the desktop one. Fine grain keeps the dark
gradients from banding, which is also why the files are large.

- `install.sh` runs `wallpaper` when the main display shows anything else, and
  `drift.sh` flags it. Both go through Hammerspoon (macOS keeps the wallpaper
  per display and per Space, with no defaults key), so on a fresh Mac, before
  Hammerspoon runs, install.sh says so: run `wallpaper` afterwards.
- `wallpaper --preview [variant…]` — a comparison sheet on the Desktop.
  Variants: `silk` (default), `apex` (the racing line through a corner, as a
  ribbon of light), `paint` (light along a car's shoulder line, metallic flake
  included), `arete` (a faceted mountain, one ridge lit), `lowpoly` (the
  previous default), `crystal`, `lattice`, `blocks`, `peaks`, `tide`,
  `contours`, `ripples`, `ridges`, `bokeh`, `hex`, `shards`,
  `halftone`, and warmer `aurora`, `ember`.
- `wallpaper <variant>` — render and set another one. `drift.sh` then reports
  the wallpaper as changed, and `install.sh` sets the default again.
- The designs live in `config/wallpaper/`: `silk`, `apex`, `paint` and `arete`,
  shaded per pixel and designed by GPT Astra, in `scenes.swift`, the rest in
  `generate.swift` (deterministic — same variant and size, same image). Screen sizes are at the
  top of `wallpaper`; one that doesn't match the display exactly gets the 5K
  file, scaled.

## Browsers in Catppuccin

None of this is a file the repo can link, so it's set by hand on each Mac;
`install.sh` prints the steps.

- **Chrome**: the Catppuccin Mocha theme from the Web Store.
- **Dia** ignores Chrome themes. Its own setting gets close: Settings →
  Profiles → Edit Profile → purple, with the dial (click the color again) at
  7. Purple, not blue: Mocha's background is a dark blue-violet, and Dia's
  blue leans to teal.
- **Websites**: the Stylus extension with the
  [Catppuccin userstyles](https://userstyles.catppuccin.com), one per site
  rather than the bundle of them all: Gmail, Google, Google Drive, GitHub,
  YouTube, Reddit, Hacker News, LinkedIn. They update themselves. Stylus can
  read every page, so take styles only from that list. The accent (mauve
  unless changed) is under each style's gear.
- **iDNES.cz and HN.cz** have no official style, so the repo has its own in
  `config/stylus/`. Install from the raw file on GitHub
  ([iDNES](https://raw.githubusercontent.com/jbrunclik/dotfiles/main/config/stylus/idnes.user.css),
  [HN.cz](https://raw.githubusercontent.com/jbrunclik/dotfiles/main/config/stylus/hn-cz.user.css)):
  Stylus then updates from there, but only when `@version` in the file goes
  up. iDNES keeps its colors in variables, and the style swaps those of its
  dark mode. HN.cz has no dark mode, so its style repeats the site's own color
  rules in Mocha, and a redesign will break it.
- **Gmail's compose window** needs a second style on top of Catppuccin's, which
  misses the formatting bar, the pressed buttons, the window buttons and the
  Gemini prompt (white, or too dark to see). Install the repo's
  [Gmail compose fixes](https://raw.githubusercontent.com/jbrunclik/dotfiles/main/config/stylus/gmail-compose.user.css)
  the same way and keep both on. Remove it once Catppuccin's covers these.

Most styles only recolor a site's *own* dark mode. With the site on light you
get the light flavor or, in Gmail, a mix of dark and white:

| Site | Set first |
|---|---|
| Gmail | Gear → Theme → View all → the plain dark one. No Theme there on a Workspace account: an admin has to allow themes (Admin console → Gmail → User settings) |
| GitHub | Settings → Appearance → Dark default, Increase contrast off |
| YouTube, Reddit, LinkedIn, Google Drive, iDNES | The site's own dark mode |

An open email stays white: Gmail's dark theme leaves it so, and the style
doesn't touch it. Stylus's "CSP Patching", which the Catppuccin guide asks
for, can't be turned on in a normal install; the styles work without it.

## Dark menu bar

macOS 26's menu bar is transparent, so a bright wallpaper shows through it.
Hammerspoon draws a **dark band, exactly the menu bar's height**, into a copy of
your wallpaper and sets that copy. It's **Catppuccin Crust** (`#11111b`), which
blends with the wallpaper and Ghostty: over `silk`, almost the same color at the
top, the band has no visible edge. No app needed — this is what TopNotch did,
minus the part that broke.

On the MacBook the camera pill shows as a faint black shape in it. The band used
to be pure black there, to hide the older, wider notch; around the small pill
the black strip stood out more than the pill does.

- Pick wallpapers as usual in System Settings: the band is redrawn on the new
  one a second later. No polling — it reacts to the wallpaper store changing,
  to display changes (resolution, switching screens) and to wake. The original file is
  never changed; copies live in `~/Library/Caches/dotfiles-menubar-band/`,
  named with the original's modification time, so regenerating a wallpaper
  (the `wallpaper` script rewrites the same file) gets a fresh copy at the
  next check — Hammerspoon's reload, a display change or wake.
- Each display gets a copy at its own pixel size and menu bar height (taller on
  the notched built-in screen), drawn with "fill" scaling so it lines up exactly.
  A wallpaper named `<name>-<w>x<h>` (like the generated ones) is swapped for
  its sibling at that screen's size when one exists, so nothing is cropped.
- To turn it off, remove the `menubarband.lua` line from `init.lua` and pick
  your wallpaper again.

## Resource monitor (menu bar)

A Hammerspoon menu bar item shows **CPU and memory as two small meters**,
each shaped like the thing it measures, as AlDente's battery next to them is,
at its size (23 × 12 pt): a grey body (Overlay 1), the load filling it from the
left, and the number cut out so the menu bar shows through. CPU is a chip
with pins, MEM a memory stick with its latch notches and contacts.
Click it for a panel in AlDente's style (designed by Astra):
3-minute graphs, the memory breakdown and the top 5 apps by CPU or memory.
No app needed: it's `resourcemonitor.lua` and one HTML file.

- **Peach and Red mean load; calm is pale grey-blue.** Under load the whole meter turns solid
  Peach or Red, the number still cut out, like the US input pill. The whole
  meter, not the load's share, so the colour reads whatever the number
  (memory can be Red at 40 % used).
  CPU turns Peach at ≥70 % and Red at ≥90 % once that's held for 3 samples
  (6 s), and goes back only after 3 calmer samples, so a short spike doesn't
  make it flicker.
- **MEM is % used as Activity Monitor counts it** (app + wired + compressed;
  cached files don't count), **but its colour comes from memory pressure**:
  the kernel's warn/critical level, or free memory at ≤30 % / ≤15 %, whichever
  is worse. With 64 GB, "used" looks alarming long before anything is wrong,
  so a high MEM number without Peach or Red is fine.
- **A Peach dot on MEM's corner** means swap grew by 1 GB or more in the last 5
  minutes: the one sign to go and close something. It doesn't alert.
- **Cheap to run.** It samples every 2 s from Hammerspoon's host API, without
  starting a process. Pressure and swap come from one `sysctl` every 10 s,
  and the icon is redrawn only when a number or colour changes. The app
  list comes from `ps`, run only while the panel is open.
- **The top apps are per app, not per process.** Each process counts
  towards the app that started it, so Chrome's dozens of renderers add up to
  Chrome (the small grey number is how many processes), and every shell and
  CLI under Ghostty counts as Ghostty. Per process, the list showed a 1.2 GB
  Notion renderer while Chrome's 7 GB was spread too thin to make the top 5.
  Sizes are resident memory, so pages shared between processes count more
  than once: good for "who", Activity Monitor for exact numbers (`top`
  would be closer, but it takes ~0.8 s, too slow to run every 2 s). Names
  and icons are the app's own (Ghostty, not `ghostty`); a process that
  isn't an app keeps its process name and gets the generic program icon.
  CPU is a share of the whole Mac, like the number above the list, so it
  tops out at 100 %. Activity Monitor and `ps` count 100 % per core, so
  their numbers are higher: one core kept busy is 5.6 % here on 18 cores.
- **The memory bar's full width is all the memory:** app memory (Lavender), wired
  (Mauve: the kernel's, owned by no process) and compressed (grey), with the
  rest empty (free or cached files); swap
  shows at the legend's right when used, Peach while it's growing. That's why the top apps
  never add up to the header: wired and compressed memory belong to no app,
  and the rest is spread over hundreds of small daemons.
- **Fixed width, 75 pt.** It's laid out for "100" so it never shifts, with
  empty margins that make the gaps to its neighbours match the other icons'
  (about 18 pt, between the two meters as well: AlDente's battery reads as a
  third one in the row; Apple's own at the right are wider and can't be changed one by one). The digits
  are AlDente's: the system font, Regular, 10 pt (matched against its
  pixels; Medium came out 19 % heavier), whose digits are all the
  same width, cut 85 % deep so they read dark grey rather than black (a
  full cut in a condensed bold came out stamped beside AlDente). The digits'
  vertical offset was measured on a rendered icon to sit centred in the meter. Astra measured AlDente's
  battery off a 2× capture: an earlier outlined 21 × 13 pill with white
  digits over a dim fill read lighter and a size off beside it. (An earlier
  cut-out, done as XOR, came out half hollow where the number crossed the
  load's edge; a plain cut-out doesn't.) The shapes are drawn in `resourcemonitor.lua`
  (`monIcon`). The chip's 12 pins are Astra's: 16 thin ones read as fuzz, and
  the M5 Pro as Apple pictures it, a pinless tile in a bright rim, as a text field.
- **The panel is a web page** (`config/hammerspoon/monitor-panel.html`) in
  a borderless window under the item: a native menu takes only rows of text
  and small images. Lua sends it the numbers every 2 s while it's open. Its
  glass is imitated (a dense fill, a gradient and a top highlight): the
  window can't blur the desktop behind it. Edit the HTML and reopen the
  panel to see a change; Hammerspoon reloads only on a `.lua` save.
- **It never takes focus, like a menu.** Esc closes it, A opens Activity
  Monitor and B btop; an event tap reads those (and swallows them while
  it's open), and any other key closes it and goes on to the app you're
  in. A click anywhere outside it closes it too. A row also opens Activity
  Monitor, which can't be opened already filtered, so find the app there
  yourself. btop opens in a Ghostty window of its own: Ghostty has no
  "new window" command on macOS, so this starts a separate Ghostty that quits
  when btop does.
- **What `drift.sh` found, above the buttons:** a due `dotfiles-update`, a
  setting macOS reset, a missing tool; nothing when all is well. It's the last
  full run's result ([weekly](#updates), or yours), so fix it and rerun, and
  it's gone. A click reruns `drift.sh` in a Ghostty window. Four lines at
  most, then a count. A last run over 10 days old shows as STALE, as a check
  that quietly stopped would look like good news.
- **Mic and camera, left of the meters**, as Apple's own symbols. Red means live: a red mic
  while you're unmuted in a Zoom meeting, a red camera while any app has a
  camera on (Zoom, Teams in a browser, FaceTime; the Insta360's virtual
  camera and Desk View count as the same one). Off shows in grey, struck
  through, the mic always in a meeting and the camera only in
  one. Outside a meeting, with the camera off, neither shows. macOS draws
  the symbols when Hammerspoon loads (`symbols.lua`: SF Symbols, which
  Hammerspoon can't load itself), so none of Apple's artwork is in this repo.
  Cut out of pills, as they were first, they shrank to specks. The camera
  appears the moment a camera turns on and goes 2 s after the last
  one stops, so an app checking a camera for a moment doesn't flash it.
  The meters stay beside them, so in a call the item is 142 pt (hiding calm
  meters during calls was tried; the usage was missed).
- **Click one to act on it**: the mic toggles mute, like Hyper+M;
  in a meeting the camera starts or stops Zoom's video (through its
  Meeting menu, like mute). A red one only ever stops and a grey one only
  starts: red means *any* app has a camera on, so a red camera while Zoom's
  own video is off says so rather than starting Zoom's camera. A click
  anywhere else opens the panel, whose header has the same two as round
  buttons, red when live.
- **macOS's own indicator stays.** The orange/green mic and camera pill at
  the left of the menu bar can't be hidden: it's a privacy guarantee, and
  the only exception (external displays, full-screen apps only) needs a
  `system-override` command from macOS Recovery.
- **The mic state is read from Zoom's toolbar** every 2 s, and again as soon
  as a Hyper+M toggle shows. Zoom itself shows a toggle ~1.2 s late, so a
  click on the mic can take up to ~3 s to recolour it. The item has
  no menu, only a click callback: where the click lands decides (the mic
  and camera act, anywhere else opens or closes the panel).
- **It replaces Hammerspoon's hammer icon** (`hs.menuIcon(false)`): Thaw
  keeps an app's menu bar items together, so the monitor couldn't be Visible
  with the hammer hidden. The hammer's one use, the Console, is a button in
  the panel.
- Query it live: `hs -c 'print(hs.inspect(resourceMonitor.state()))'`.

## Menu bar icons (Thaw)

[Thaw](https://github.com/thaw-app/Thaw) keeps the menu bar short: icons sit in
three sections — **Visible**, **Hidden** (shown when you click Thaw's icon) and
**Always-Hidden** (only in Thaw's own bar). Drag icons between them in Thaw's
settings; new apps land in Hidden.

- Why Thaw: a free, open-source, actively maintained fork of Ice (abandoned
  since late 2024). It replaced Bartender, which is paid.
- It needs **Accessibility** and **Screen Recording** — it reads the menu bar
  icons to manage them. Launch at login is its own setting.
- Leave its menu bar appearance options off: the dark band is Hammerspoon's
  (above), and two tools drawing there fight.

**The layout lives in a file:** `config/thaw/layout`, one icon per line under
`[visible]`, `[hidden]` and `[always-hidden]`, left to right. Work-only icons
(the IT agents) go in the untracked `~/.config/thaw/layout.local`, same
format, so they stay out of this public repo. They land at the left end of
their section unless the line says where: `<id> after <other id>` (what
`--capture` writes for a work icon sitting among the others).

| Command | Does |
|---|---|
| `thaw-layout` | Compares the file with Thaw, in exact order in every section: the display's profile, and where each icon actually is on screen. Exits 1 on any difference; `drift.sh` runs it |
| `thaw-layout --apply` | Writes the file into Thaw's profile and preferences — quits and relaunches it — then checks every icon landed. Refuses on the built-in display unless `--force` |
| `thaw-layout --capture` | The other way: after dragging icons and Profiles → Update, writes the display's profile into the files (local icons stay local, and so does anything new: it names each one, and you move a line to `config/thaw/layout` to make that icon public — a work app's icon never lands in the public file by default). Refuses on the built-in display (it would write the MacBook's layout into the Dell's file) and on a display with no Thaw profile, unless `--force` |

How it works: each display's profile
(`~/Library/Application Support/Thaw/Profiles/<id>.json`, `itemOrder`) holds
the layout Thaw restores. Its `savedSectionOrder` — in the preferences and in
each profile — lags behind the screen, which is why `thaw-layout` reads the
profile instead: comparing against `savedSectionOrder` failed even with
every icon in place. Where icons are is read back through each app's
accessibility tree via `hs` — Thaw's three icons are the section dividers.
On macOS 27 that no longer works: the hidden dividers report positions right
of the chevron and hidden icons keep stale ones, so `thaw-layout` notices the
dividers are out of order and skips the on-screen check (it says so) —
look at the menu bar yourself. Collapsed, Thaw parks its hidden dividers and
icons below the bar (y ≈ 460) at an x that means nothing, so anything off the
bar is left out ("not on screen") rather than given a section: Hammerspoon,
parked next to the Hidden divider, read as hidden while it was always-hidden.
Thaw 3.0 on macOS 27 collapses differently again: the dividers stay on the
bar, squeezed together beside the chevron, while hidden icons keep reporting
where they were before (Tailscale read as always-hidden). Two dividers with
nothing between them mean collapsed, so only the visible icons are judged.
Thaw's chevron, Control Center and the clock
are left out of the order comparison and the files: macOS places them. They
go by two names each — macOS 27's `com.apple.MenuBarAgent:…controlcenter`
and `…clock`, and macOS 26's `com.apple.controlcenter:BentoBox-0` and
`:Clock`, which Thaw's profiles still carry — and all four count.

A profile can keep listing an uninstalled app's icon, and `--capture` then
names it as new: delete the line and `--apply`, which rewrites the profile's
order without it.

Two limits are Thaw's. It restores which section an icon is in, **not the
order within a section**, so `--apply` can't reorder: drag in Thaw's
settings, Profiles → Update, then `--capture`. And it won't move an icon
*into* Visible from a collapsed section (its log says "skipping the
visible-bound move … parked offscreen"); drag that one too. Moves between
sections otherwise work.

**Per-display profiles.** Thaw switches layout by display (Settings →
Profiles → Auto-Switch): **Dell U3223QE** is the full layout; **MacBook
Pro** is the same with Weather in Always-Hidden: wanted on the desk, not on
the laptop (not for room: the 2026 MacBook Pro's notch is tiny). Keep the
rest in step by hand: each profile is updated only while on its display.

- Icon spacing is 6 pt tighter than macOS's default — on **both** displays, on
  purpose. It's macOS's `NSStatusItemSpacing` (16 by default, 10 here), which
  is system-wide and read only when an app starts: different spacing per
  display would make Thaw relaunch every app with a menu bar icon on each
  plug and unplug — Zoom mid-call included. The same value means a switch
  changes nothing.
- A profile only knows displays Thaw has seen, so set one up while on that
  screen: arrange, set the spacing (Displays), then Profiles → Update.
- `config/thaw/layout` is the default (Dell) layout. On the MacBook's own
  display `thaw-layout` doesn't compare (that profile is free to differ),
  and `--apply` refuses: it would overwrite that profile until the next
  display switch.
- KeepingYouAwake is Visible: its cup shows at a glance whether the Mac is
  being kept awake (Hyper+0 toggles it).
- **macOS 27 needs Thaw 3.0** or later: the menu bar changes there broke
  this whole class of tool. A Mac still on `thaw@beta` switches with
  `brew uninstall --cask thaw@beta` (no `--zap`: both install `Thaw.app`,
  and the profiles stay), then `brew install --cask thaw`. 3.0 saves icon moves
  to the active profile by itself (Settings > Profiles > Layout, "Keep
  layout changes in this profile"); `thaw-layout` reads the profiles the
  same way as before.
- Three Thaw 3.0 settings to set by hand (they live in Thaw's preferences, not
  `DEFAULTS` — the icon is a binary blob `drift.sh` can't compare):
  - **Layout > Hiding method: Standard.** The default, Native, hides whole
    apps through System Settings > Menu Bar: it leaves Apple's icons
    (Bluetooth, Weather) on the bar where macOS puts them, Thaw's chevron
    after them, and can bring up the screen-recording indicator. Standard
    moves every icon, as 2.x did.
  - **Layout > Item arrangement: Manual.** On Automatic Thaw re-sorts the
    bar on its own, but macOS 27's MenuBarAgent ignores its moves of
    Apple's icons (Thaw logs "Preferred-position write ignored"), so the
    order ends up scrambled. On Manual the order is what you ⌘-drag, and
    it holds; hiding and showing still work.
  - **General > Thaw icon: Chevron.** 3.0's default is a cube.
- macOS 27 renamed some icon IDs: Apple's items gained
  `com.apple.MenuBarAgent:com.apple.menuextra.*` IDs, and Weather, Scroll
  Reverser, Maccy and 1Password are now `:Weather`, `:Scroll Reverser`,
  `:Maccy — clipboard history` and `:Item-0` — IDs can hold spaces now, and
  the layout file takes them as written. A profile from 2.x holds the old
  ones, so check the layout once on each display after the upgrade (the
  Dell's was rebuilt from the MacBook's).

## macOS settings

`./install.sh` writes these with `defaults write`, from the `DEFAULTS` list in
`lib/links.sh`; `./drift.sh` reports any that changed — macOS updates reset
settings without saying so. (Touch ID for `sudo` is a file, checked separately.)

| Setting | Value | Why |
|---|---|---|
| Accent / highlight color | Catppuccin mauve | Matches everything else; contrasts with the blue-teal wallpaper the way Catppuccin apps use it |
| Appearance | Dark, dark-style app icons | Icons keep their own colors so apps stay recognizable |
| Wallpaper tinting in windows | On | With the blue-teal wallpaper, Finder and System Settings get a faint blue cast, closer to Catppuccin's base than neutral grey |
| Key repeat | 30 ms, 225 ms initial delay | Fastest the System Settings sliders allow; Hyper+HJKL and CapsLock Backspace rely on it |
| Press-and-hold | Off | Holding a letter repeats it instead of opening the accent picker |
| File extensions in Finder | Always shown | |
| Dock | Right edge, auto-hide, 0.2 s delay, quick slide, no magnification | A bottom Dock popped up over Zoom's toolbar on overshoot. The short delay keeps it from covering controls near the right edge, like Slack's thread close button |
| Dock contents | The apps in `DOCK` (`lib/links.sh`), in that order, then Downloads (fan, newest first) | `install.sh` rebuilds the Dock from the list with `dockutil` (leaving it alone when it already matches, and warning if any step fails), skipping apps that aren't installed, so work-only apps just don't appear on a personal Mac. `drift.sh` flags an icon an app install or macOS update added. To change the order, edit `DOCK`, not the Dock: rerunning `install.sh` would undo a drag |
| Minimize | Into the app's Dock icon | Dock doesn't grow a pile of minimized windows |
| Recent apps in the Dock | Off | The Dock holds exactly `DOCK`, with no extra section of recent and suggested apps |
| Spaces order | Fixed (no reordering by recent use) | Positions stay where muscle memory expects them |
| Click wallpaper to reveal desktop | Off | A near-miss on a window edge no longer hides every window |
| `sudo` authentication | Touch ID | `pam_tid` in `/etc/pam.d/sudo_local`, which survives macOS updates; the password still works as a fallback |

If `sudo` still asks for a password with Touch ID enabled, first check which
one runs: `type -a sudo`. On macOS 27, Touch ID reaches `sudo` through authd's
`com.apple.security.sudo` right, which authd grants only to Apple's
`/usr/bin/sudo`. Another `sudo` earlier on PATH (a sudo.ws package in
`/usr/local/bin`, say) falls back to the password. Use `/usr/bin/sudo`, or an
alias to it in `~/.bash_profile.local`. Apple's dialog is also what you see
when Homebrew asks, since it calls `/usr/bin/sudo` directly.

Then check the log:
`log show --last 5m --predicate 'process == "sudo"' | grep -i "interaction"`.
"User interaction is required" (LocalAuthentication error -1004) means
`pam_tid` itself was refused. On macOS 27 that's normal (the authd dialog
comes next); on macOS 26 and earlier, with Touch ID working for apps, it
means something outside the dotfiles blocks biometric prompts for root
processes — on a managed Mac, ask IT (endpoint security or MDM).
`pam_reattach`, the tmux fix, doesn't help in that case.

App preferences `install.sh` also sets (only the ones changed from default):

| App | Setting |
|---|---|
| AlDente | Charge limit 80 % (macOS native; its lowest), sailing mode 5 %, automatic discharge, heat protection (pauses charging above 35 °C — heat wears a battery faster than charge level), percentage in the menu bar |
| Scroll Reverser | Reverse scrolling for the mouse only, not the trackpad |
| gh | `~/.config/gh/config.yml` is symlinked (aliases such as `gh co`; `git_protocol: ssh`, so `gh repo clone`, `gh-new-repo` and fork checkouts get SSH remotes like every other repo); `hosts.yml` with the token stays out of the repo |

Key repeat needs a logout; Finder picks up the extension setting on restart
(`killall Finder`). The Dock settings apply when `install.sh` restarts the Dock.

Spaces aren't used on purpose: Hammerspoon layouts (Hyper+Z/X/C/V) and app
focus (Hyper+1–7) already switch context in one key, and Hammerspoon's window
queries only see the current Space, so layouts can't pull windows from another
one. Native fullscreen (Hyper+=) is the only thing that creates a Space.

Deliberately left on: smart quotes and dashes. Mail and other prose apps get
real typography; terminals and editors ignore the setting. Just don't draft
shell commands in Notes or Mail — `--force` turns into `—force` there.

## Updates

Two halves: what can run unattended does, weekly; the rest is one command,
with a reminder.

| What | How | When |
|---|---|---|
| Homebrew formulae, and claude-code | `brew-autoupdate`, a launchd agent | Mondays 9:30 (missed: at the next wake) |
| What needs you: `drift.sh`, shown in the [monitor panel](#resource-monitor-menu-bar) | the same agent, right after | Mondays |
| Neovim plugins, parsers, Mason servers · mise runtimes · App Store · other casks · a note on the patched formulae | `dotfiles-update` | when the panel or `drift.sh` says it's due (14 days) |

- **Unattended:** `brew update`, every outdated formula, and the casks in
  `AUTO_CASKS` (claude-code). The log is `~/Library/Logs/brew-autoupdate.log`;
  only a failure posts a notification. A run missed while asleep fires at
  the next wake, often before the network is back, so it first waits about
  5 minutes for github.com. Most casks update themselves (Sparkle),
  and the rest can need sudo or quit the app, so they wait for
  `dotfiles-update`, which asks per cask. `brew pin <formula>` holds one back.
- **`dotfiles-update`** runs the Homebrew step too, then compares each
  formula in `Formula/` (pinned to an upstream tag, patched, which
  `brew upgrade` never moves) with upstream's newest tag, and says when one
  is behind: moving is by hand. Then `mise upgrade`,
  `mas upgrade` and the Neovim updates, and checks Neovim afterwards: no
  startup errors, lua_ls and basedpyright attach, treesitter highlights. If
  that passes, the `lazy-lock.json` change is left to review and commit; if
  not — or if the sync, the parser update or Mason's update itself exits with
  an error — the lock is put back and `:Lazy restore` returns every plugin to
  it.
  `--no-casks` skips the cask questions.
- **`drift.sh`** reports the agent missing, a failed last run (until one
  succeeds; "never succeeded" when none has), or no successful run in 10 days,
  and says when `dotfiles-update` is due: 14 days after its last *clean* run,
  or straight away, naming what failed, when the last run had problems. Each
  script keeps two stamps in `~/.cache/dotfiles/`: the last attempt with its
  result, and the last success.
- **It runs weekly too,** from the same launchd agent as `brew-autoupdate` and
  after it: with an agent each, a run missed while asleep would start both at
  the same wake, and `drift.sh` would call Homebrew overdue while it updates.
  Every full run (not `--quick`) leaves its findings in
  `~/.cache/dotfiles/drift.found` for the monitor panel; the weekly one's whole
  output is `~/Library/Logs/drift.log`. `dotfiles-update` reruns it at the end.
- A formula that builds from source can fail where bottles don't: proxmark3's
  tap detects Python 3.15 but declares 3.14, so its upgrade fails until the
  tap is fixed — and with it the weekly run's success, which `drift.sh` will
  flag.

## Backups (Time Machine)

Everything on the Mac, hourly, to an encrypted Time Machine disk on the home
NAS. It covers what is in neither a repo nor a cloud. Away from home it waits
and catches up on return; it runs on battery too.

- **Setting it up** is by hand, `install.sh` doesn't: in Finder, Cmd+K and
  `smb://<user>@<nas>/<share>`, then System Settings → General → Time Machine →
  Add Backup Disk, with **Encrypt Backup** on. If the NAS doesn't announce
  itself on the network, the disk shows up there only once mounted this way.
- **The encryption password belongs in 1Password.** This Mac's keychain has a
  copy, but that's gone with the Mac, and without the password so is the backup.
- **Restoring a file:** open its folder in Finder, then Browse Time Machine
  Backups from the menu bar icon, and pick a date. Restore puts it back in
  place, over the current one; right-click → **Restore to…** puts a copy
  elsewhere.
- **Docker's disk image is left out:** one huge file that changes all the time,
  so every backup would copy much of it again. Images can be pulled again, but
  **volumes aren't backed up**: dump a database worth keeping. On a new Mac:
  `tmutil addexclusion ~/Library/Containers/com.docker.docker/Data/vms`
  (`tmutil isexcluded <path>` checks).
- **When backups stop,** macOS says little. `drift.sh` calls them due after 7
  days without a completed one, so the monitor panel shows it after Monday's
  run. A long trip triggers it too.
- `tmutil status` shows a running backup's progress, `tmutil latestbackup` the
  last completed one.

## Git

### Delta pager

All git diffs are syntax-highlighted with line numbers. Navigation:

| Action | Keys |
|---|---|
| Next file | `n` |
| Previous file | `N` |
| Quit | `q` |

### Structural diffs and fixups

```bash
git dft              # structural diff of the working tree (difftastic)
git dft main         # … against a branch; any `git diff` arguments work
git add -p && git absorb --and-rebase   # fold your fixes into the commits they belong to
```

- **`git dft`** is `git difftool` with **difftastic**, which compares syntax
  trees instead of lines: reformatting, re-indenting and re-wrapping don't
  show as changes, and moved code reads as moved. Use it when a refactor's
  `git diff` is a wall of red and green. delta stays the pager for `git diff`,
  `log` and `show` — difftastic is the second opinion, not the default.
- **delta's colors** are Catppuccin's own Mocha set (`[delta
  "catppuccin-mocha"]` in `gitconfig`): the code through bat's theme, plus
  the red and green line backgrounds, line numbers and headers. The changed
  words within a line get a stronger shade.
- **`git absorb`** answers PR review the clean way: fix the comments, stage
  the fixes, then `git absorb --and-rebase` works out which earlier commit each changed hunk
  belongs to, makes `fixup!` commits for them and squashes them in. With
  nothing staged it does nothing: taking the whole working tree
  (`autoStageIfNothingStaged`) also swept in edits from other work, such as
  another Claude session's. VS Code's Commit asks first for the same reason
  (`git.enableSmartCommit` off); don't answer "Always", which turns it back
  on. Hunks it can't
  place unambiguously stay as uncommitted changes, so check `git status`.
  Its commits skip the pre-commit secret scan (it doesn't run `git commit`);
  the global pre-push hook scans them before they leave the machine.

### Lazygit

Run `lazygit` in any repo for a full terminal UI. Key areas:

| Panel | What it shows |
|---|---|
| Left side | Files, branches, commits, stash |
| Right side | Diff preview |

Essential keys:
- `Space` — stage/unstage file
- `c` — commit
- `p` — pull, `P` — push
- `b` — branch operations
- `i` — interactive rebase
- `?` — full keybinding help
- `q` — quit

Lazygit makes interactive rebase, partial staging, and conflict resolution
visual and fast. Try it instead of `git add -p` or `git rebase -i`.

### GitHub CLI (gh)

```bash
gh pr list                     # list open PRs
gh pr view 123                 # view PR details
gh pr checkout 123             # check out a PR branch
gh pr create                   # create PR from current branch
gh pr review 123 --approve     # approve a PR
gh run list                    # list recent CI runs
gh run watch                   # live-watch current branch's CI
gh issue list                  # list open issues
gh dash                        # PR/issue dashboard (install: gh extension install dlvhdr/gh-dash)
```

Tips:
- `gh pr create --fill` auto-fills title/body from commits
- `gh pr merge --squash --delete-branch` for clean merges
- `gh api repos/{owner}/{repo}/pulls` for raw API access

### GitLab CLI (glab)

Work repos live on GitLab; `glab` mirrors `gh` there. It's in `~/Brewfile.local`,
not the public Brewfile. Log in once with `glab auth login`.

```bash
glab mr list                   # open merge requests
glab mr checkout 123           # check out an MR branch
glab mr view 123 --web         # open an MR in the browser
glab ci view                   # live pipeline view for the current branch
glab ci trace                  # follow a job's log
```

### Hooks

Every repo runs the global hooks in `config/git/hooks` (`core.hooksPath`):
gitleaks scans staged changes on commit and every outgoing commit on push,
and git-lfs gets its hooks. Each hook name there links to one script,
`dispatch`, which runs the global part (`config/git/hooks.d/<name>`) and then
the repo's own `.git/hooks/<name>` — so a repo's `commit-msg`,
`prepare-commit-msg`, `post-checkout` or pre-commit-framework hooks still run.
A failing global or repo hook stops the commit or push as usual.

- **The pre-commit framework** refuses to install while `core.hooksPath` is
  set. Hide it for that one command, then the dispatcher runs the hook:
  `GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0= pre-commit install`
  (`git -c` can't do it: `pre-commit` isn't a git subcommand).
- **Not dispatched:** `reference-transaction` and `post-index-change`, which
  fire on nearly every git operation. A repo that sets its own
  `core.hooksPath` (Husky, lefthook) bypasses all of this, gitleaks included.
- **This repo's CI scans too**, every commit in its history, for what
  `--no-verify` lets through. It runs after the push, on a public repo: a
  token it finds is already out, so revoke it; deleting the line isn't enough.

### Background maintenance

`git maintenance` keeps the repos you work in fresh from launchd: an hourly
prefetch (so `git pull` has little left to download) and commit-graph and
repack upkeep. Register a repo with

```bash
git -C <repo> maintenance register --config-file ~/.gitconfig.local
```

`--config-file` matters: without it, `register` and `start` write the repo's
absolute path into `--global` — the tracked `gitconfig`. List what's
registered with `git config --get-all maintenance.repo`. The launchd agents
(`git maintenance start`, once per machine) are already installed here.

### Useful git config

- **`git push`** on a new branch automatically sets upstream (no `-u origin` needed)
- **`git pull`** rebases by default (cleaner history)
- **`rerere`** remembers conflict resolutions and auto-applies them next time
- **`fetch.prune`** auto-cleans stale remote branches
- **`diff.algorithm = histogram`** — better diffs for moved code
- **`diff.colorMoved`** — moved lines get their own color, so a refactor reads
  as a move instead of a delete plus an add
- **`push.followTags`** — `git push` also pushes annotated tags on the pushed
  commits. With `tag.gpgSign`, a plain `git tag name` is one of those: signed
  and annotated, so it asks for a message. A lightweight tag, which stays
  local, needs `git tag --no-sign name`
- **`help.autocorrect = prompt`** — a typo like `git stauts` asks
  "Run 'status' instead [y/N]?" (interactive terminals only)
- **`rebase.updateRefs`** — stacked branches: rebasing the top branch also
  moves every branch that points into it, so `feat1` → `feat2` stays a stack
- **`push.useForceIfIncludes`** — `git push --force-with-lease` also refuses
  when the remote has commits you fetched but never integrated; a background
  fetch (lazygit, VS Code) otherwise quietly updates the lease
- **`tag.sort = version:refname`** — `git tag` lists `v1.9` before `v1.10`
- **Global ignore** (`config/git/ignore`, linked to `~/.config/git/ignore`):
  only what no repo should ever track — `.DS_Store`, Claude Code's personal
  `.claude/settings.local.json`. Project patterns belong in each `.gitignore`.
- **`diff.mnemonicPrefix`** — paths in raw diffs say what's compared: `i/`
  index, `w/` working tree, `c/` commit, instead of `a/` and `b/` (delta's
  file headers strip them either way)

Tried and dropped: `core.fsmonitor` + `core.untrackedCache`. On a 31k-file repo
they made `git status` *slower* (30.6 ms vs 21.4 ms, warm cache) — APFS plus
macOS's metadata cache already make the scan cheap, and the watcher adds IPC
plus a background daemon per repo. Worth revisiting only for repos with
hundreds of thousands of files.

## SSH

`ssh_config` keeps one connection per host open and reuses it
(`ControlMaster auto`, `ControlPersist 10m`). The first `git fetch` to GitHub
pays the ~1 s handshake; later ones within 10 minutes skip it (measured: 1.67 s
→ 0.55 s for `git ls-remote`). It also covers scp, rsync and new sessions to
your own hosts.

| Task | Command |
|---|---|
| Is a shared connection open? | `ssh -O check <host>` (e.g. `git@github.com`) |
| Close it (hangs after sleep or Wi-Fi change) | `ssh -O exit <host>` |
| Opt a host out | `ControlMaster no` under its entry in `~/.ssh/config.local` |

Things to know:

- After the Mac sleeps or switches networks, the shared connection can be dead
  without SSH knowing; the next command waits until `ServerAlive` gives up
  (~45 s: a keepalive every 15 s, 3 missed). `ssh -O exit <host>` fixes it
  right away.
- Everything to one host shares one connection: a big `scp` slows an
  interactive session there, and if it drops, they all drop.
- **Agent forwarding follows the first connection.** If the shared connection
  was opened without forwarding — a host reached by IP that doesn't match its
  `Host` block, or a tool that passes its own options — every later `ssh -A`
  to that host gets no agent for up to 10 minutes. Symptom:
  `ssh -A <host> 'echo $SSH_AUTH_SOCK'` prints nothing while the same host
  over another address works. Fix: `ssh -O exit <host>`, and make sure the
  `Host` line lists every name and IP you use (`Host myserver 192.168.1.10`).
- A shared connection also keeps the local agent it started with. After
  switching agents (e.g. to 1Password's), close open ones with `ssh -O exit`.

### The key: passphrase in the Keychain, commits signed

`~/.ssh/id_ed25519` keeps its passphrase, which lives in the login keychain:
`UseKeychain yes` loads the key after a reboot without asking. Store it once
with `ssh-add --apple-use-keychain ~/.ssh/id_ed25519` (in a terminal: it asks
for the passphrase).

Every commit and tag is **signed with the same key** (`gpg.format = ssh`,
`commit.gpgsign`), so they show **Verified** on GitHub and GitLab — once the
public key is uploaded there *as a signing key* (separate from the login key):

| Where | How |
|---|---|
| GitHub | `gh ssh-key add ~/.ssh/id_ed25519.pub --type signing` (needs `gh auth refresh -s admin:ssh_signing_key` once) |
| GitLab | Profile → SSH Keys → the key → usage *Authentication & Signing* |
| Check locally | `git log --show-signature -1` — verified against `~/.ssh/allowed_signers` |
| New machine | `user.signingkey = ~/.ssh/id_ed25519.pub` in `~/.gitconfig.identity` (from the private overlay), and an `allowed_signers` line: `<email> namespaces="git" <public key>` |

**Work repos get the work email by folder, not per repo.** In
`~/.gitconfig.identity` (not in this repo, so the folder name stays out of it):

```ini
[includeIf "gitdir:~/work/"]
    path = ~/.gitconfig.work      # [user] email = you@company.com
```

Every repo under that folder — current and future clones — commits with the
work email and signs with the same SSH key; everything else stays personal.
Don't set `user.email` or signing in a repo's own `.git/config`: it wins over
the rule, silently. Add the work email to `~/.ssh/allowed_signers` too, for
local verification. GitLab shows Verified when the commit email is one
verified on that GitLab account.

Why not 1Password's SSH agent: with the lid closed (no Touch ID) and no Apple
Watch, each approval means typing the 1Password password.

### GnuPG: the PIN comes from a dialog, not the terminal

gpg asks for the passphrase or YubiKey PIN through gpg-agent, which shows
**pinentry-mac** (`config/gnupg/gpg-agent.conf`). That's what lets gpg run
where there is no terminal — scripts, password helpers such as an Ansible
vault script, Claude Code's shell.

**Never put `pinentry-mode loopback` in `gpg.conf`.** Loopback makes gpg read
the PIN from its own terminal instead of asking the agent, so every caller
without one fails with `gpg: cannot open '/dev/tty': Device not configured`
(and may then hang).

Over SSH, where no dialog can appear, opt into loopback for one command — the
agent allows it (`allow-loopback-pinentry`):

```bash
gpg --pinentry-mode loopback --clearsign file.txt
```

After editing either file, `gpgconf --kill gpg-agent`; the agent restarts on
the next gpg call. Only `gpg.conf` and `gpg-agent.conf` are linked:
`common.conf` (`use-keyboxd`) is gpg's own. `install.sh` keeps `~/.gnupg` at
700 — anything looser makes gpg warn about unsafe permissions.

### Secrets in the shell: the Keychain, not a file

Tokens live in the login keychain, and `~/.bash_profile.local` looks each one
up only for the command that needs it, in a wrapper function. E.g.
`ATLASSIAN_API_TOKEN`, which only the Claude Code jira-plugin's curl calls
read:

```bash
claude() {
    ATLASSIAN_API_TOKEN="$(security find-generic-password -s ATLASSIAN_API_TOKEN -a "$USER" -w 2>/dev/null)" \
        command claude "$@"
}
```

MCP servers' bearer tokens work the same way. Claude Code expands `${VAR}`
in an HTTP server's `headers`, including the servers kept in
`~/.claude.json`. So the header there reads `"Authorization": "Bearer
${SOME_MCP_TOKEN}"`, and the wrapper sets `SOME_MCP_TOKEN` alongside the
other token. Give each one a name of its own: Claude Code reads some
well-known credential names (`ANTHROPIC_*`, `NPM_TOKEN`, …) as empty in
remote headers, and `GH_TOKEN` would also change which login the `gh` CLI
uses. `claude mcp list` warns "Missing environment variables" for a server
started without the wrapper. Claude Code keeps copies of `~/.claude.json`
in `~/.claude/backups/`, so a token pasted there earlier sits in those
copies too until they rotate out.

`drift.sh` catches a token that slips back in, e.g. from `claude mcp add
--header "Authorization: Bearer …"`, which writes the literal. It checks
`~/.claude.json` and both settings files in two passes. First, any header or
env value in an `mcpServers` block (or a settings `env`) whose name looks
like a credential (auth, token, key, secret, password…) and that isn't a
`${VAR}` reference. That catches tokens of any format, including custom
prefixes gitleaks has no rule for. Second, gitleaks over the whole files,
for known token formats elsewhere (a token pasted into a prompt lands in
the project's history there). It prints where, never the value.

Not an `export` at shell start: a lookup costs ~35 ms, which would turn an
8 ms `.bash_profile.local` into 45 ms on every new shell. Scoping it also
keeps the token out of every other process. Claude Code's own children
(its Bash tool, the curl calls) still inherit it. Claude Code started some
other way (an IDE extension, the desktop app) doesn't get it.

A token that doesn't matter (an experiment) can go on a list instead:
`~/.config/dotfiles/known-secrets.local`, one location per line as `drift.sh`
prints it, without gitleaks' `line N: `. It stays out of the repo, as locations
name projects. One line covers one finding, so a second token still shows.

Store or replace one with `security add-generic-password -U -s FOO -a "$USER" -w`
(it prompts for the value, so the secret stays out of shell history).
`security` created the item, so it reads it back without a prompt. Not
`op read`: 0.7–1 s per call, even with 1Password unlocked. Neither the public
nor the private dotfiles repo ever holds the value.

### YubiKey: two identical keys, one carried, one kept at home

Both are YubiKey 5C NFCs set up the same way; the one at home is the
disaster-recovery copy. Everything on a key is per key, so **every change is
made on both** — afterwards `ykman info`, `ykman openpgp info` and
`ykman fido info` print the same on each, and `ykman oath accounts list`
shows the same accounts.

| What | Where it lives |
|---|---|
| GPG subkeys (sign, auth, encrypt) | Only on the two cards — `gpg -K` shows `ssb>` |
| GPG master key (certify) | Only in 1Password (`sec#` locally); restore with `op read "op://<vault>/<item>/<file>.asc" \| gpg --import` |
| What the GPG key decrypts | Also stored in 1Password, so losing both cards loses nothing: make a new subkey from the master and re-encrypt |
| Critical TOTP seeds | 1Password for daily use, copied to OATH on both keys as the last resort |
| Passkeys | Only for what must work before 1Password is back (the main email account), on both keys — a passkey signs in with the key and its PIN alone, where a TOTP still needs the password from 1Password |
| Security-key (U2F) 2FA | Nothing on the key records it — the 1Password tag `U2F` marks those accounts; each site's security settings must list both keys |

Enabled: OpenPGP, OATH, FIDO2/U2F. **Disabled on both, USB and NFC**: PIV
(unused, and it ships with factory PIN, PUK and management key), Yubico OTP
(a brush on the button types a `cccc…` string into whatever has focus; over
NFC the phone pops up its link) and YubiHSM Auth. `ykman config usb --enable
<app>` brings one back.

Deliberate choices:

- **No subkey expiry.** Its point is a dead-man switch for people who rely on
  the public key; nobody else does.
- **No touch policy.** The key is plugged in only while it's needed — that's
  the presence check — and the keychain form factor's button is fiddly.
- **No OATH password.** The recovery path must depend on nothing but the
  key; a password kept in 1Password would bring 1Password back into it.
- **The same FIDO2 PIN on both**, known by heart: in a disaster it's needed
  without 1Password.
- **No FIDO2 for the rest.** The TOTP copies already cover recovery, and
  security-key logins only add phishing resistance to logins made with the
  key, which daily use (1Password) never does.

Copy a 1Password TOTP onto the plugged-in key without showing the seed
(1Password stores either an `otpauth://` URI, which keeps digits and period,
or a bare secret, which gets the 6-digit/30 s defaults):

```bash
yk_add() {  # yk_add "<1Password item title>" "<name on the key>"
  local v
  v=$(op item get "$1" --format json | jq -r 'first(.fields[] | select(.type == "OTP") | .value)')
  case "$v" in
    otpauth://*) ykman oath accounts uri "$v" ;;
    ?*)          ykman oath accounts add "$2" "$v" ;;
    *)           echo "no TOTP field in '$1'" >&2; return 1 ;;
  esac
}
```

Check it: `ykman oath accounts code -s <name>` must equal
`op item get "<title>" --otp`.

Watch out for:

- **Three wrong admin PINs lock the OpenPGP applet**, and the only way out
  is a reset that wipes the keys. Before anything that asks for it, check
  `ykman openpgp info` shows 3 tries; after one failure, stop and find the
  PIN.
- **Creating a passkey on the key:** 1Password's extension and macOS's
  "Save a passkey?" sheet both capture the prompt and offer only password
  managers. Use the site's "use another device" option instead, which opens
  the browser's own dialog. A key the site already has as a plain security
  key refuses ("already registered") until that old entry is deleted. And a
  passkey shows under the site's "security keys" heading either way: only
  `ykman fido credentials list` tells, since a passkey takes a slot on the
  key (25 on firmware 5.4) and a plain security key doesn't.
- **Either card works:** gpg-agent finds the subkeys on whichever is
  plugged in. If gpg ever insists on the other card's serial,
  `gpg-connect-agent "scd serialno" "learn --force" /bye` rebinds the stubs.
- **Interactive `ykman` commands go in a real terminal**, not Claude Code's
  `!`: they prompt for PINs on the TTY.

## Hyper key

Hyper (Cmd+Option+Ctrl+Shift) is a dedicated modifier that doesn't
conflict with any app shortcuts. **Hold Hyper on its own for a moment to see a
cheatsheet of every Hyper binding**; release it (or press any key) to close.
It's triggered by:

| Keyboard | Key | Config |
|---|---|---|
| MacBook | CapsLock (hold) | Karabiner-Elements |
| Keyboardio Model 100 | Right thumb-cluster Fn key (hold) | Chrysalis (backed up in `config/keyboardio/`) |

Hyper shortcuts are tied to **physical keys**, so they stay put when you switch
to the Czech layout (QWERTZ swaps Y and Z): Karabiner matches physical keys,
and Hammerspoon's `bindHyper` binds by macOS key code instead of by character.

On MacBook, CapsLock is three keys in one:

| Gesture | Result |
|---|---|
| Hold + another key | Hyper |
| Tap (release within 250 ms) | Backspace |
| Tap (any number of times), then press again within 300 ms and hold | Repeating Backspace |

Holding CapsLock and letting go without pressing anything sends nothing once
250 ms have passed, so an abandoned Hyper chord doesn't delete a character.
The catch: a Hyper chord started within 300 ms of a Backspace tap becomes
Backspace instead (typing any other key in between resets it). Each tap stores
an expiry time (`caps_lock_tap_until`, compared with `system.now.milliseconds`)
rather than starting a timer: Karabiner's delayed actions run from the
*press* and an earlier tap's timer outlived a later tap, so the old rule gave a
~150 ms window and lost the repeat after two quick taps.

Karabiner lets go of the keyboard at sleep and grabs it again only a few
seconds after wake, so CapsLock pressed in that gap — a Hyper chord the
moment the lid opens — is a real Caps Lock and the light comes on.
Hammerspoon turns Caps Lock off a second after every unlock (nothing in this
setup wants it on); one pressed after that point is remapped as usual.

### Keyboardio Model 100

The keymap lives in the keyboard itself (Kaleidoscope firmware, edited with
Chrysalis), so it works on any computer without Karabiner. Keys that matter
here, layer 0:

| Key | Sends | Does |
|---|---|---|
| Right palm key (Fn) | Holds the **Hyper layer**, where every key sends Hyper + itself | Hyper, held — and the keys light up by what they do |
| Butterfly | `Cmd+Shift+4` | Shottr area capture (its hotkey; macOS's own `Cmd+Shift+4` is off) |
| Any | `F18` (custom code 109) | Zoom mute (Hammerspoon binds F18) |
| Prog | `F19` (custom code 110) | Messages show / hide (Hammerspoon binds F19) |
| Left palm key (Fn) | Holds the **Function layer** (below) | F-keys, arrows, brackets, media, tabs |

The **Function layer** (hold the left palm key):

| Keys | Fn gives |
|---|---|
| 1–0, Num, `=` | F1–F12 |
| H J K L | ← ↓ ↑ → |
| U I · O P · `/` `-` | `{` `}` · `[` `]` · `\` `\|` — the base layer has no `[ ] \` keys |
| W / S · X | Volume up / down · Mute |
| A / D · F | Previous / next track · Play/Pause |
| `,` / `.` | Previous / next tab (sends Hyper+`,` / `.`) |
| N | Slack to your own DM (sends Hyper+N) |
| `` ` `` · ⌫ | Tab · Forward delete |
| Y | **Studio layer** on (below); Y again turns it off |

The media keys sit on WASD by direction (up/down is volume, left/right the
track, X under S mutes), where the stock layer had mouse keys; the stock
row N M `,` (mute, down, up) gave no hint which key went which way. Also
dropped from the stock layer, as useless with a trackpad on a Mac: mouse
keys and pointer warp, Home/End (they scroll rather than move the cursor),
Print Screen, Insert, Caps Lock, Fn+Space = Enter and the Menu key (it
opens the window's menu, not the selection's). **Fn+`,`/`.` are the tab
keys as a two-hand chord**: Hyper is the right palm, the same hand as `,` and
`.`, while Fn is the left. They send Hyper+`,`/`.`, so the Karabiner rule
(Tabs, below) still does the rest. These changes are `FN_KEYS` in
`keyboardio-layers`: change those keys there, not in Chrysalis — the next
`--apply` writes them back.

**Colors.** The LEDs run in Colormap mode with per-layer colors (Catppuccin
Mocha's color families, saturated — its pastels read as near-white on LEDs;
brightness 200/255):

- **Base** — every key softly lit in a dim left-to-right gradient (mauve,
  blue, teal, green — four columns each); Prog teal (Messages), Any red
  (mute), butterfly orange (screenshot), layer keys white.
- **Hyper** (hold the right palm key) — bound keys by what they do, unbound keys
  dark. The keyboard *is* the cheatsheet here:

  | Keys | Color |
  |---|---|
  | H J K L — arrows | sky (same as the Fn layer's arrows) |
  | B W, O P — word / line jumps | orange |
  | U I — page up / down | lavender |
  | `,` `.` — previous / next tab | white |
  | 1–7, F — apps, each in its own color | Ghostty mauve (its Catppuccin accent), Dia yellow, Chrome green, Slack pink, Notion white, Zoom blue, Claude and its sessions orange |
  | Z X C V — layouts · ` ; Tab Q A S D E G R =, left thumb arrows — windows | mauve · blue |
  | T Messages, 8 WhatsApp · M Return — Zoom mute, join | teal · red |
  | 0 Y N — keep awake, audio setup, Slack to your DM | yellow |
  | Space — launcher | green (like the app keys) |

- **Studio** — only its keys lit: lights yellow, covers sky, Y (the way
  out) white.
- **Function** / **Numpad** — only their own keys lit, by kind: F-keys pink,
  arrows sky, volume blue, the other media keys yellow, mouse keys green, brackets orange, editing and
  navigation lavender, the Fn layer's tab keys white; digits green, operators
  yellow. The key that gets you back out of a layer stays white.

The Numpad is on **layer 4**, not the stock layer 1: the firmware's stock NumPad
plugin is tied to layer 1 and, while it's active, forces the number keys to its
own color (off here), so the color map can't light them. Layer 1 is left empty.

Only **16 colors** are usable: the color map stores 4 bits per key, even though
the palette holds 24. `keyboardio-layers` refuses to go past index 15. That's
why some keys share a color where they never sit side by side (Slack and
forward delete, Zoom and the window keys, the tab keys and the Hyper key).

The color map is indexed by LED, not by key — the LEDs are wired in a different
order (the table is in `keyboardio-layers`, the same one Chrysalis uses).
`keyboardio-layers` generates all of this from the dotfiles — the Hyper layer
from the base layer, its colors from the live cheatsheet data — so **after
adding or moving a Hyper binding, run `keyboardio-layers --apply`, then
`keyboardio-backup`** and commit. Without `--apply` it only prints what would
change. It writes over the same protocol Chrysalis uses and reads every value
back. Before writing it snapshots everything it is about to change, so a
timeout or USB error while writing or reading back, or a value that doesn't
read back, puts the keyboard back as it was rather than half-written. Only if that restore fails too does
it fall back to the committed backup: `keyboardio-backup --restore`. A write cut
short is worse than it looks: the firmware keeps parsing numbers across the
newline, zero-filling each missing one after a second, and reads the next
command as more data, so the restore first floods it with filler to finish
that parse.

The base layer has no arrow keys, so on the Hyper layer the **left thumb arc
sends the four Hyper+arrows**, outer to inner: Ctrl ← and Backspace →
(focus left / right half), Cmd ↑ (reading frame), Shift ↓ (undo). Focus,
used most, gets the two outer keys, the easiest reach for the thumb. The
modifiers are idle during a Hyper chord anyway — Hyper already holds every
one. Backspace gives up Hyper+⌫ (forward delete) on this keyboard; forward
delete stays on Fn+Backspace. This is an override in `keyboardio-layers`
(`THUMB_ARROWS`); everything else on the layer is generated from the base
layer.

Two consequences of Hyper being a layer here: holding Hyper *alone* sends
nothing, so the on-screen cheatsheet only opens from the MacBook's Caps Lock
(the lit keyboard replaces it); and Hyper + mouse click doesn't exist on the
Model 100.

**Back it up after every change in Chrysalis:** quit Chrysalis (it holds the
serial port), run `keyboardio-backup`, and commit `config/keyboardio/model100.json`.
The script asks the keyboard over the same protocol Chrysalis uses (read-only)
for an allow list: the settings Chrysalis itself backs up and restores, plus
the facts it records with them (firmware version, plugins). Not the raw
`eeprom.contents` dump, which Chrysalis's export drops too — restoring it
would rewrite every byte. A firmware command that's on neither list is
printed, so a new plugin's settings can't go unsaved quietly.

**Restore with `keyboardio-backup --restore`** (or `--restore other.json`):
it writes each setting back and reads it back to verify; if a write is cut
short it resyncs the keyboard and stops — run it again. Not with Chrysalis:
the file is the format Chrysalis saves before a firmware update, but its
"Restore from file" only reads its own export format (and only the layout),
and the backups list isn't shown in 0.13. The
lock works both ways: the scripts find the keyboard by Keyboardio's USB vendor
ID (not just the first `/dev/cu.usbmodem*`) and open it exclusively, so
Chrysalis can't connect while one is running. Chrysalis
only backs up by itself before a firmware update, which is why its last one
predated the Hyper and butterfly keys.

### Studio layer: covers and lights

**Fn+Y** locks the **Studio layer**, and **Y** unlocks it. It controls the
living room and kitchen's covers and lights, one column per room:

| Key | Living room | Key | Kitchen |
|---|---|---|---|
| 7 | Light on / off | 8 | Light on / off |
| U | Cover up | I | Cover up |
| J | Cover to the preset (85 % covered) | K | Cover to the preset |
| M | Cover down | `,` | Cover down |

Up and down while the cover is moving that way stop it, so a second press
stops it where it is. Against its movement, they reverse it. The preset key
stops a cover moving either way, including on its way to the preset. Each press
reads the cover's live state from the device. The preset leaves just the
gaps between the slats open: `STUDIO_PRESET` in `studio.lua`, a position from
0 (closed) to 100 (open).

It's locked rather than held so several keys can go in a row (a cover, then
a light). While it's on, every other key does nothing, but its own eight keys
still fire, so typing with the layer left on can toggle a light or move a
cover: turn it off when done. The unlit keyboard says it's on. A cover moves
only on a reply naming its state (open, closed, opening, closing, stopped);
anything else alerts and moves nothing.

The devices are Shelly Gen4 relays (1PM for the lights, 2PM in cover mode
for the covers), driven over their local HTTP API, which needs no
credentials on the home network. The keys send Ctrl+Option+Cmd + F13–F20,
chords nothing else uses; Hammerspoon turns each into a request to the
device. Addresses stay out of this public repo: `~/.config/studio/devices.local`
holds one `<role> <host>` per line, the roles being `living-light`,
`living-cover`, `kitchen-light` and `kitchen-cover`:

```
living-cover  shellyXXXX-XXXXXXXXXXXX.local
```

Use the device's `.local` name, which survives a new DHCP lease
(`dns-sd -B _shelly._tcp` lists them). Without the file, or away from home,
a key shows an alert instead. The layer itself is `STUDIO_KEYS` in
`keyboardio-layers`.

### Model 100 at a glance

What's different on the Model 100, at a glance (the printed cheatsheet's
Hyper page carries this table):

| Keys | Does |
|---|---|
| R palm | Hold: Hyper (the Hyper layer, every key sends Hyper + itself) |
| L thumb | With Hyper: Ctrl ← · ⌫ → focus a half · Cmd ↑ reading frame · Shift ↓ undo |
| R Shift | With Hyper + a nav key: select while moving |
| Fn+⌫ | Forward delete — Fn is the left palm key (Hyper+⌫ is → here) |
| Fn+W S X | Volume up · down · mute (A D F: track back · forward · play) |
| Fn+, . | Previous / next tab, two-handed |
| Fn+N | Slack to your own DM (Hyper+N), two-handed |
| Butterfly | Shottr area capture |
| Num | Numpad layer on / off |
| Fn+Y | Studio layer on / off: covers and lights (Y off) |

Any (Zoom mute) and Prog (Messages) are on the Hyper page already, with
their sections.

### Cheatsheet

Holding Hyper alone for 1.2 s opens an overlay listing every binding below.
Quick chords never trigger it: any key pressed within 1.2 s cancels it. The list
is generated, not written by hand:

- Hammerspoon bindings come from `bindHyper(key, section, id, description, fn)` in
  `init.lua` — a binding made with plain `hs.hotkey.bind` won't appear.
- Karabiner remaps come from `karabiner.json` rule descriptions written as
  `[App: ]Hyper+<keys> → <action>`; a trailing `(…)` note is left out.

It has a tile per section, in the launcher's style (designed by Astra). A
trailing `(…)` in a description and a section's note are dimmed. Sections stay
whole and in order, in three columns; the page
(`config/hammerspoon/cheatsheet-panel.html`) measures them and picks the breaks
that come out most even, so a new binding needs no layout work. It's one size
on both displays.

Like the launcher, the page is loaded hidden when Hammerspoon starts. If it
isn't there, or doesn't answer within 0.3 s, plain text columns show instead.
`hyper-cheatsheet --readme` takes its image from the overlay's own window, which
flashes up for half a second.

### Printable cheatsheet

`hyper-cheatsheet` writes an A4 landscape PDF to `~/Desktop/hyper-cheatsheet.pdf`
(or a path you pass), for the desk — shortcuts to pick up a few at a time:

1. **Hyper** — every Hyper binding, asked live from Hammerspoon (exactly what
   the hold-Hyper overlay shows).
2. **Keyboard** — this guide's Ghostty, readline, fzf, "Text editing
   everywhere" and "macOS essentials" tables.
3. **Neovim** — the Neovim section's tables: finding things, oil, LSP,
   editing, gitsigns, completion.

Nothing is listed by hand: pages 2 and 3 are parsed from this file, so editing a table
here changes the printout. (Sections can also contribute `command  #
explanation` lines from their code blocks.) Which sections go on which page is the `pages`
list at the top of `config/hammerspoon/cheatsheet-pdf.swift`; renaming a listed
section makes the script fail rather than silently drop it. Each page shrinks
its font to fit. Rendering uses macOS's own WebKit, compiled on the fly — needs
Hammerspoon running and the Xcode Command Line Tools (`swiftc`).

### Usage stats

`hyper-stats` shows how often each shortcut was pressed in the last 30 days
(`--days N`, today included, or `--all`), as a count and per active day (a
day with any press, so time off doesn't dilute it), then the launcher picks,
then the bindings never pressed: candidates to drop, or to move to a better
key. Worth a look every few months. A rough budget: a Hyper key for what you
press many times a day, the launcher for several times a week, Spotlight or
the terminal for the rest.

Every Hammerspoon key press (`bindHyper`, the `;` alias, the Model 100's
F18/F19) and every launcher pick appends a line to
`~/.local/state/hammerspoon/usage.tsv`: time, key, description, action ID.
The log stays on this machine and out of the repo. Counts go by the ID
(`bindHyper`'s third argument; launcher picks by app, with Shift+key counted
apart), so an action keeps its history when it moves to another key or its
description is reworded — never rename or reuse an ID. Lines from before IDs
are matched to today's binding by description. "Never pressed" is checked
against the live cheatsheet, so it needs Hammerspoon running and lists only
what's bound today.

Not counted: Karabiner's rules (Karabiner records nothing when a rule fires)
and the Studio layer. The log only grows (a
line is ~50 bytes, so a year of heavy use is a few MB); delete it to start
over.

### Navigation (Karabiner)

| Shortcut | Action |
|---|---|
| Hyper + H | Left arrow |
| Hyper + J | Down arrow |
| Hyper + K | Up arrow |
| Hyper + L | Right arrow |
| Hyper + U / I | Page up / Page down |
| Hyper + O / P | Line start / end (Cmd+Left/Right) |
| Hyper + B / W | Word back / forward (Option+Left/Right) |
| Hyper + Backspace | Forward delete (Model 100: Fn+Backspace — its Hyper+Backspace is ↓) |
| Hyper + **right Shift** + any of the above but Backspace | The same, selecting (Shift+arrow, Shift+Cmd+←, …) |

Works system-wide: Slack, Notion, Chrome, Ghostty, etc.

O/P send Cmd+Left/Right rather than Home/End: in most Mac apps Home/End scroll to
the top or bottom of the document instead of moving within the line. In
Ghostty, Cmd+Left/Right and Option+Left/Right are already mapped to the shell's
line-start/end and word motions, so the whole layer works in the terminal too.
Two catches. **Inside Neovim** (in Ghostty) those same bytes are Neovim keys:
Hyper+O arrives as `Ctrl-A`, which *increments the number under the cursor*,
and Hyper+P as `Ctrl-E` (scroll one line) — use `0`/`^` and `$` there. And the
**Model 100's** Hyper+H/J/K/L… are Karabiner's, not the keyboard's: on a Mac
without Karabiner (or another computer) they're plain Hyper chords. The
MacBook's keyboard is ANSI (`ioreg` reports StandardType 0, U.S.), matching
Karabiner's `keyboard_type_v2`, so `` ` `` and `§` aren't swapped.
Selecting needs a second Shift: Hyper already holds (left) Shift, so the
select variants trigger on **right** Shift added to the chord — on the Model
100 the right-thumb Shift, which stays a Shift on the Hyper layer. On the
MacBook, right ⌘ works too (right Shift is a stretch with Caps Lock held).

### Tabs (Karabiner)

| Shortcut | Action |
|---|---|
| Hyper + , | Previous tab |
| Hyper + . | Next tab |

In every app: Ghostty, Chrome, Dia, Safari, Finder, VS Code (where Ctrl+Tab
cycles recent editors). On the Model 100, Fn+`,` / `.` send the same chords
from the other hand (see the Function layer). These have to live in Karabiner: macOS reserves
`Hyper+,`, `Hyper+.` and `Hyper+/` for sysdiagnose (a ~400 MB archive in
`/private/var/tmp`) and swallows them before any app sees them. Karabiner runs
first and rewrites them to `Ctrl+Shift+Tab` / `Ctrl+Tab` — not `Cmd+Shift+[` /
`]`, because on the Czech layout that physical key types `ú` and the shortcut
no longer matches. `Hyper+/` is swallowed, so a stray press no longer starts a
sysdiagnose.

### Window management (Hammerspoon)

| Shortcut | Action |
|---|---|
| Hyper + A | Tile window left, at the screen's split (a half if nothing's docked); again: ½, ⅔, ⅓ of the width (the split follows) |
| Hyper + S | Maximize window (no fullscreen); again: back where it was |
| Hyper + D | Tile window right, at the screen's split; again: ½, ⅔, ⅓ |
| Hyper + R | Move the split: 50 → 67 → 33 % (left side's share); every docked window follows. MacBook: 50 → 60 → 40 |
| Hyper + = | Toggle native fullscreen |
| Hyper + E | Swap the two sides, each keeping its width (the focused window keeps focus) |
| Hyper + Up | Reading frame: centered, ⅔ wide, full height; again: maximize. On the MacBook's screen: maximize (Model 100: left thumb Cmd) |
| Hyper + Down | Undo the last move — every window it moved (both halves of a layout); again: redo (Model 100: left thumb Shift) |
| Hyper + Tab | Toggle focus between left/right windows; nothing tiled, or the other half empty: the next window down |
| Hyper + Left/Right | Focus window in that direction (MacBook arrows; Model 100: left thumb Ctrl / Backspace) |
| Hyper + ` (or ;) | Cycle the windows stacked on this half (or at this spot) |
| Hyper + G | Pick any window from a list, typing part of its app or title |
| Hyper + Q | Hide the front app (like `Cmd+H`); focus returns to the previous app |

**Splits (Hyper+R, Hyper+A/D again).** Hyper+R moves the split between the
two sides to the next step after the nearest one, so a window dragged by hand
joins the cycle too. A second Hyper+A or Hyper+D on a window already docked
on that side steps *its own* width ½ → ⅔ → ⅓ (Rectangle's convention), so A
always resizes the left window and D the right one, while R steps the divider
the same way whichever side you're on. Both move the split the same way.

**One split per screen.** Every window *docked* on the screen moves with the
split — full height, flush with a screen edge, at any width: the window on
the other side, everything stacked behind either (Hyper+` only cycles
windows that share a frame), and windows left at an older split. Without
that last part, a 50/50 pair under a 33/66 one came back at 50/50 when
you switched to it. Undo is one Hyper+Down for all of them. Maximized and
floating windows aren't docked and stay put. Windows of hidden or minimized
apps aren't visible to Hammerspoon, so they keep their old width until the
next split move. A visible Messages float is docked too, and moves with the
split. Thirds only on the Dell — 60 % next to 67 % was
too close to tell apart. The MacBook uses 60/40 instead: a third there is
~500 pt, narrower than Messages or Slack will go. Hyper+E keeps the split
consistent too: the pair swaps sides and widths, and what's stacked behind
each side moves to the new split.

**Gaps and the focused-window border.** JankyBorders (`borders`, a login
service) draws a 6 pt Catppuccin blue border around the focused window —
macOS itself only darkens the title bar a little. It draws *outside* the
window, so a window flush with a screen edge lost that side of it: every
window placed here keeps 8 pt from the screen's edges (`GAP` in `init.lua`).
There's no gap between the two sides of a split. A gap there would show a
strip of whatever is underneath, and a maximized window under a pair stays
hidden only because both cover exactly the same rect. On that side the
focused window's border lies over its neighbour's edge instead. Colors and
width are in `config/borders/bordersrc`; after editing it, run it
(`~/.config/borders/bordersrc`) to update the running border. Off for a
while: `brew services stop borders`.

borders is patched (`Formula/borders.rb`) so it stays out of Zoom's share
picker. Each border is a separate window, and Zoom's "Windows" list used to
show a blank "borders" tile for every open window. Zoom lists only windows
on the normal layer and ignores whether a window allows capture, so the
patch moves the borders one layer up. The catch: a border now draws *over*
a window that covers its target, where it used to stay underneath, which
the tiled layouts rarely produce. The patch also turns off capture for the
border windows, so the border doesn't show up in screenshots, recordings
or a full-screen share. Viewers see your windows without it.

The layer move has a second catch: Mission Control only shrinks and
arranges normal-layer windows, so the border used to stay where the window
had been, full size, over the grid. Hammerspoon now turns the border
transparent while Mission Control is open (`borders active_color=0x00000000`),
then runs `bordersrc` to bring it back. macOS 27 doesn't announce Mission
Control (the Dock's Exposé notifications never come), so Hammerspoon looks
for the full-screen window the Dock shows on layer 20 only while it's open.
Reading the window list costs ~6 ms, too much to poll all the time, so the
check runs only after one of the Dock's accessibility notifications, which
comes just before Mission Control opens and closes. While the border is
hidden, it's checked every 0.5 s, so it can't stay hidden if the closing
notification is missed. A brief flash of the border as Mission Control
opens is the remaining delay. `hs.spaces.closeMissionControl()` doesn't
close it on macOS 27, so don't rely on it when testing.

The patch also fits the border to macOS 27's window corners. A window's
corner is 16 pt round, but one close to the MacBook screen's own corner gets
rounder to match it: 27 pt at the 8 pt gap, so on the bottom of a maximized
window and on the outer bottom corner of a tiled one. For those windows macOS
reports a radius of 0, and borders drew 9 pt all round, leaving gaps that
showed the desktop (black over a dark wallpaper). The patch works each corner
out from its distance to the screen's edge, 35 pt minus that distance, on the
built-in display only. Those numbers were measured on the 14" MacBook Pro:
if gaps come back on another Mac, change `DISPLAY_RADIUS` in the patch.

The patch is why the Brewfile takes borders from this repo instead of
felixkratz's tap. It taps the repo by its local path (`jbrunclik/dotfiles`),
so a *committed* formula change arrives with the next `brew update`
(uncommitted edits don't). Then run `brew reinstall borders`. Homebrew
loads a non-official tap only once trusted, so `install.sh` runs
`brew trust --tap jbrunclik/dotfiles`. Upstream releases don't arrive by
themselves, but `dotfiles-update` says when upstream has tagged a newer
one. To move to it, bump `url` and `sha256` in the formula
(`curl -sL <url> | shasum -a 256`), and if the patch no longer applies,
regenerate it against the new tag.

The rest of the window keys follow the split instead of assuming halves.
Anything placed on a side takes **the screen's split**: the split of the
topmost docked window, or a half when nothing's docked. That covers a first
Hyper+A/D, a layout (Hyper+Z…), "beside" next to a maximized window, Hyper+S
again, and Hyper+E with one side empty. "Beside" next to a docked window
(launcher Shift+key) takes the rest of its split. A
layout's second press still cycles focus, and Hyper+Tab / Left / Right go by each window's
**centre**: a two-thirds window flush right is a right window, though its
left edge is past the middle (the MacBook messenger float). One definition
— `dockedSide`, `sideOf`, `splitRatio` in `init.lua` — for every key;
before, four keys used three rules that agreed only at 50/50.

Every move is instant — Hammerspoon's default 0.2 s slide is off
(`hs.window.animationDuration = 0`), for tiling, layouts and the Messages float.

Hyper+Q sends an app to the background; `Cmd+Q` on the same key quits it for
real (`Cmd+W` only closes the window — WhatsApp, Slack and Zoom keep running).
A stray Hyper+Q is harmless: Hyper+1–7 or the launcher brings the app back.

Hyper+` is Cmd+` per spot instead of per app: it cycles the windows that sit
exactly where the focused one is — Slack and Notion both tiled right, two
maximized windows, two floats on top of each other. Hyper+Tab and Hyper+Left/Right
only ever reach the topmost window of a half; this gets at the ones under it.
Each press raises the bottom-most of the stack, so three windows come round in
turn rather than the top two swapping. Hyper+; does the same from the right
hand — on the MacBook, ` with Caps Lock held is a stretch.

Hyper+G lists every window front to back (minimized ones last) with its app's
icon; typing filters on title and app name. Ghostty's titles carry the folder
and the running command, so a particular Claude session is a few keystrokes.

**Hyper+Down is the one thing that remembers.** Everything else is derived
from live window positions on each press, but "where was it before" can't be
read off the screen. So the last action is kept: every window one key press
moved — Hyper or the Model 100's Prog key — (a layout or swap moves two; tiles, maximize, the reading frame, the
messenger floats, "beside", a split), each with its frame from before, by
window id — used only to restore. Its one other reader is Hyper+S's second
press: when the last move was that window maximizing, it goes back to the
recorded frame; otherwise (maximized some other way, or something moved
since) beside the window below it. A mistaken Hyper+Z is one press from undone, both halves
at once, whichever window is in front. Moves made by dragging or by an app
itself aren't recorded.

A layout started cold (an app launching) moves its windows again 0.5 s later,
because Slack and Notion restore their own saved frame just after appearing.
That second pass stands down if you've pressed another Hyper key meanwhile,
so it can't undo it.

### Layouts (Hammerspoon, bottom row)

| Shortcut | Layout |
|---|---|
| Hyper + Z | Coding — Ghostty left, Dia right |
| Hyper + X | Meeting + notes — Zoom left, Notion right |
| Hyper + C | Meeting + chat — Zoom left, Slack right |
| Hyper + V | Meeting + browsing — Zoom left, Dia right |

The pair takes the screen's current split (halves when nothing's docked), so
a layout doesn't undo a Hyper+R; Hyper+R steps it from there. Press the same
layout again to swap focus between the two sides. An app that
isn't running (or has no window) is launched first; the layout waits for its
window — up to 10 s, since Slack and Notion take a few seconds — then tiles,
and repeats the move half a second later because Electron apps restore their
own saved position right after opening. Press another key while it waits and
the layout stands down: the late window just opens where it likes, rather
than undo what you did meanwhile.

#### Adding a new layout

Edit `config/hammerspoon/init.lua` and bind a key to `tilePair(leftApp, rightApp)`.
Add each new app to `BUNDLE_IDS` with its bundle ID
(`osascript -e 'id of app "Figma"'`): apps are looked up by bundle ID, because a
name matches any process whose name contains it — Zoom runs a helper called
"zoom.us Sidebar Web Content" that a name lookup picked instead of Zoom, which
broke the Zoom layouts and mute. Bind through `bindHyper(key, section, id,
description, fn)` rather than `hs.hotkey.bind`, so the binding shows up in the
cheatsheet and in `hyper-stats` (the ID is new and never changes):

```lua
["Figma"] = "com.figma.Desktop",  -- in BUNDLE_IDS
bindHyper("<free key>", "Layouts", "layout-figma-chrome", "Figma | Chrome", function() tilePair("Figma", "Google Chrome") end)
```

Pick a key that isn't already bound — hold Hyper for the cheatsheet, or look
at the lit Hyper layer on the Model 100 (dark keys are free). `,`/`.`/`/` are
reserved by macOS (see Tabs above). Saving the file reloads
Hammerspoon.

### App focus (Hammerspoon)

| Shortcut | App |
|---|---|
| Hyper + 1 | Ghostty |
| Hyper + 2 | Dia |
| Hyper + 3 | Chrome |
| Hyper + 4 | Slack |
| Hyper + 5 | Notion |
| Hyper + 6 | Zoom |
| Hyper + 7 | Claude |
| Hyper + F | A Claude Code session running in Ghostty, from a list |

**Hyper+F** lists the Claude Code sessions in Ghostty's tabs, as [`p`](#claude-code)
does, from any app: a green dot is waiting for you, blue is working. The
waiting ones come first, so Hyper+F, Return goes to the first of them; keys
typed before the list shows (about 0.3 s) count. Again, or Esc: close. The
first time, macOS asks whether Hammerspoon may control Ghostty.

A press brings up the app's main window (launching the app if it has no
window). Pressing it again while the app is in front does nothing — it used
to put the app beside the window you came from, which retiled the screen on
every accidental double-tap. To pair it with the window you were in, use the
launcher's Shift+key (`Hyper+Space Shift+S` is "this + Slack"), or Hyper+A/D.

For Zoom that's the **call** window during a meeting, never the meetings list
("Zoom Workplace"); the Zoom layouts (Hyper+X/C/V) pick the same way.

### Launcher (Hammerspoon)

`Hyper+Space` opens a panel of one-key shortcuts; press the key (no modifiers)
and the app comes forward the same way as Hyper+1–7, launching it if needed.
For apps used often enough to want a key, not often enough to earn a Hyper
number — everything else stays with Spotlight.

| Key | App | Key | App |
|---|---|---|---|
| G | Ghostty (also Hyper+1) | 1 | 1Password |
| D | Dia (Hyper+2) | F | Finder |
| H | Chrome (Hyper+3) | M | Music |
| S | Slack (Hyper+4) | V | VS Code |
| N | Notion (Hyper+5) | , | System Settings |
| Z | Zoom (Hyper+6) | | |
| C | Claude (Hyper+7) | | |
| T | Messages (Hyper+T) | | |
| W | WhatsApp (Hyper+8) | P | *Prepare to share* |

The panel (designed by Astra, in the resource monitor's style) is a small
Dock: a tile per app with its key, icon and name, in this order: Hyper apps
first, the rest alphabetically, System Settings last. Commands (P) are in the
line at the bottom.

- **A dot means the app is running**, as in the Dock. **The blue tile is the
  app in front**, marked "Hide" because that's what its key does. Blue means
  nothing else here.
- **✦ is Hyper**: `✦ 4` on Slack's tile is Hyper+4, the direct key.
- **A number on Dia or Chrome is unread mail** in that browser's Gmail, so a
  look at the panel replaces a visit to both. It appears about 0.2 s after
  the panel, and only there: a count always in view would ask to be checked.
  It's read from the tab's title ("Inbox (3)"), so keep a Gmail tab on its
  inbox in each. No number means nothing unread, or that no tab can say: with
  a message open the title is its subject. Several accounts in one browser
  add up. A tab the browser has put to sleep may show an old count: exclude
  mail.google.com from tab sleeping there. macOS asks once per browser
  whether Hammerspoon may control it (later: System Settings → Privacy &
  Security → Automation). The code is `unread.lua`.

- If the app is already in front, its key hides it instead (like Hyper+Q), so
  `Hyper+Space W` both summons and dismisses WhatsApp.
- **Shift+key puts the app beside the window you're in**:
  `Hyper+Space Shift+C` is "this + Claude". A tiled window keeps its side and
  width; maximized or floating, it takes the left side of the screen's split
  (a half when nothing's docked). The app gets the other half and the focus;
  whatever was there stays underneath (Hyper+` reaches it). A hidden
  or not-yet-running app is unhidden or launched first. Shift+T tiles Messages
  as a half instead of floating it. With no window in front (the desktop
  focused), Shift+key just brings the app forward, as the plain key does;
  on an app that's already beside you and in view, it maximizes it — one
  more press undoes a mistaken one. Beside you but covered (Notion raised
  over Slack's half) counts as not beside: Shift+S brings Slack up there.
- The panel shows straight away; typing the letter from memory just flashes it.
  It's a web page (`config/hammerspoon/launcher-panel.html`) loaded hidden when
  Hammerspoon starts, so a press only fills in what's running: about 50 ms
  to the screen. While the page is loading, or if it has stopped answering,
  you get a plain text list instead and the page is reloaded; the keys work
  either way. Icons are read once at load, and so is the HTML: reload
  Hammerspoon after editing it or when an app's icon changes.
- `Escape`, any key not in the list, `Hyper+Space` again or 3 s of nothing
  closes it without doing anything. Its keys only work while it's open — an
  event tap swallows them — so they never reach the app underneath.
- `T` does what Hyper+T does (Messages over the right third), and `W` floats
  WhatsApp the same way — a quick reply without disturbing the layout; `W`
  again hides it and focus returns to where you were. `F` opens a new
  Finder window at home when none is open — otherwise Finder's only "window"
  is the Desktop and nothing would appear.
- **`P` prepares to share**: it hides Slack, Messages, WhatsApp, Signal and
  Dia, as the screen-share guard does when a Zoom screen share starts. Use it
  before a share the guard doesn't cover (a window share, Teams, a
  recording), or so nothing is on screen in the half second the guard takes
  to notice. Shift+P is the same. Nothing comes back by itself: summon each
  app when you need it.
- The list is `launcherApps` in `init.lua`, and the commands are
  `launcherCommands`; a new app also needs its bundle ID in `BUNDLE_IDS`.
  Keys are physical, so they survive the Czech layout.

### Picker (Hammerspoon)

A search line and a list in the launcher's style, designed by Astra. Hyper+G
opens it with every window, front to back, minimized ones last; Hyper+F
with the Claude sessions; Hyper+Return when several Zoom meetings start at
about the same time.

| Key | Action |
|---|---|
| Typing | Filters by title and app: words in any order, accents ignored (`cestina` finds "Čeština") |
| ↑ ↓, Tab, Ctrl+N / P | Move; it wraps around |
| Return, or a click | Pick |
| Cmd+1–9 | Pick one of the first nine directly |
| Option+⌫, Cmd+⌫ | Delete a word, everything |
| Esc, a click elsewhere, any other Hyper or Cmd shortcut, Prog or Any | Close |

- **It never takes focus**, like the launcher: an event tap reads the keys while
  it's open. So there's no pasting, and no dead keys for composing accents;
  the search doesn't need them.
- **Its page loads on the first use**, not at startup, as it's rarely needed:
  about 0.3 s that time, 0.1 s after. Keys typed meanwhile count. If the page isn't up in a
  second, Hammerspoon's stock list opens instead with what you typed.
- It's `config/hammerspoon/picker.lua` (`picker.open(title, choices, fn)`),
  usable for any list.

### Notices (Hammerspoon)

The short alerts after a key (mute, audio setup, keep awake, errors) are a
small panel in the launcher's style, designed by Astra. The icon's color is
the message: **Red** you're live (unmuted), **Blue** something is on, grey
it's off or muted, **Lavender** just so you know, **Peach** something went
wrong. A new notice replaces the last, so a burst of presses leaves only the
final state; a Peach one keeps its full two seconds and the next goes below it.

They're Hammerspoon's own `hs.alert` with a style and drawn icons
(`config/hammerspoon/notice.lua`), not a web page like the launcher: an error
has to show even when a page hasn't loaded.

### Zoom (Hammerspoon)

| Shortcut | Action |
|---|---|
| Hyper + M | Toggle mute (works from any app, no focus switch) |
| Any (Model 100) | Same, as one key: Chrysalis maps Any to `F18`, Hammerspoon binds `F18` |
| Hyper + Return | Start / join the meeting about to begin |

While you're in a meeting, the menu bar monitor shows the mic and camera:
red means live. Click one to toggle it (see Resource monitor).

**The mute alert comes about a second after the key.** It reads the state
back from Zoom's toolbar mic button, which (like the Meeting menu) only
catches up ~1.2 s after a toggle; Hammerspoon waits for it to flip rather
than guessing. Quick repeated presses count as one burst: the state at the
first press plus the number of presses says where you'll end up, and only
the last press shows an alert, once Zoom agrees. It first looks a second
after the last press: an earlier look at a double press read Zoom's stale
display, which already showed the state expected, and reported before either
toggle had registered. Not from the participant
tiles: there is one per person, and the first is usually someone else's —
which is how it once said "Unmuted" while you were muted. "Toggled" means
Zoom's state couldn't be read.

**Hyper+Return** joins the meeting about to begin from any app, without
touching Zoom. The work calendar isn't in macOS Calendar, so it reads Zoom's
own: the calendar sidebar on Zoom's home screen. About 10 minutes before a
meeting (and while it's under way) its card gets a **Start** button (you host)
or **Join**; Hyper+Return presses it. That works for any meeting link Zoom
knows, not only Zoom's: Join on a Teams meeting opens it in the browser.

- Meetings that already ended are skipped — a finished meeting still open in
  Zoom keeps its Start button — even when that leaves none: it says so rather
  than join a call that's over.
- Of the rest, the one whose **start is nearest to now** wins: at 16:29 the
  16:30 meeting beats the one running since 16:00 (you're presumably in it).
  Only starts within 5 minutes of each other ask — a picker, soonest first
  (⌘1–9 pick a row). None → "No Zoom meeting starting soon".
- Times read in either clock — `15:30` or `3:30 PM` — and nearness wraps
  midnight (at 23:58, a 00:05 start is 7 minutes away); an en dash between
  them reads like a hyphen. A card whose time can't be read at all is still
  offered, in the picker even when it's the only one, rather than dropped or
  joined blind.
- To see what it would do: `hs -c 'return zoomJoinableMeetings()'`.

- Zoom only has to be running: hidden is fine (it's unhidden first, since a
  hidden app's windows are invisible to accessibility); if it isn't running,
  it's launched and the sidebar gets ~9 s to load.
- It depends on Zoom's interface: if an update renames the button, it says
  "no meeting" rather than pressing anything else.

### Links: work in Chrome, the rest in Dia (Hammerspoon)

Hammerspoon is the default browser and routes every link opened from another
app — Slack, Notion, Zoom, Mail, the terminal: hosts on your work list open in
**Chrome's Work profile**, everything else in **Dia**. Links clicked inside a
browser stay in that browser.

- **Zoom meeting links** (`…zoom.us/j/<id>`, webinars `/w/<id>`) open the
  Zoom app straight into the meeting, as a `zoommtg://` join link with the
  password — no browser tab left on Zoom's "launching" page. Other Zoom pages
  stay in the browser.
- **Hold Option while clicking** to send a link to the other browser — for a
  host both accounts use, without editing the list.

The list is `~/.config/url-router/work.local` — machine-local and untracked,
so no employer detail lands in this repo; without it every link goes to Dia.
One rule per line: with a dot it matches that domain and its subdomains
(`miro.com` matches `app.miro.com`, not `evilmiro.com`); a single word matches
any host containing it (`yourcompany` covers all its domains, and its Slack,
Zoom and SSO subdomains); either one followed by a path matches only URLs
under it. It's re-read per link, so edits apply at once.

- **Slack's sign-in redirect:** links into an app that signs in through Slack
  (Jira, for one) leave Slack as `slack.com/openid/connect/…` with the real
  destination kept by Slack, not in the URL — so they went to Dia. A
  `slack.com/openid/` line in the work list sends that redirect to Chrome;
  ordinary links from Slack are unaffected.

- Shared domains are the limit: Gmail and Calendar serve both accounts from
  the same host, so a host can only go one way. Docs/Drive/Calendar → work,
  Gmail → Dia (personal mail lives there).
- Check where a URL would go: `hs -c 'return urlRouterTarget("https://…")'`.
- Becoming the default browser takes a click in macOS's dialog:
  `hs -c 'hs.urlevent.setDefaultHandler("http")'`. An MDM may reset it —
  `drift.sh` checks, whenever the work list exists.
- The Work profile is Chrome's `Default` folder (`CHROME_WORK_PROFILE` in
  `urlrouter.lua`; `chrome://version` shows a profile's folder).

### Screen-share guard (Hammerspoon)

When you start sharing your **screen** in Zoom, **Slack, Messages, WhatsApp,
Signal and Dia hide** — the messengers and the personal browser — silently,
since an alert would show on the shared screen. Sharing a single window hides
nothing: viewers see only that window, and the guard used to hide the very
app being shared (a Dia window). They stay hidden afterwards (Hyper+4, Hyper+T
or the launcher bring each back), so sharing again can't re-expose them.
To hide them before any share, Zoom or not: `Hyper+Space P`.

- Trigger: Zoom's "zoom share toolbar window", which exists only while you
  share, checked every half second. A window filter caught only the first
  share — Zoom's floating windows don't reliably send the notifications it
  relies on. Screen or window: Zoom's "Annotation - Zoom" window covers
  exactly what's shared — the whole screen with its menu bar, or the window's
  frame (observed on test shares). `hs -c 'return zoomShareKind()'` shows
  what it sees.
- The check reads Zoom's windows with a 0.25 s accessibility timeout, so a
  hung Zoom can't freeze Hammerspoon (and every hotkey) on each tick.
- Dia ignores the normal hide request; the guard falls back to its own
  "Hide Dia" menu item (what Cmd+H does), which works.
- Notification banners are macOS's job, and it already does it: with
  "Allow notifications when mirroring or sharing the display" **off** (the
  default; System Settings → Notifications), a Zoom share counts, so banners
  don't show — tested with a real iMessage mid-share (no banner; the watch
  still buzzed). Leave that switch off.

### Messages (Hammerspoon)

| Shortcut | Action |
|---|---|
| Hyper + T | Show Messages over the right third; press again to hide it and return to the app you were in |
| Hyper + 8 | The same for WhatsApp |
| Prog (Model 100) | Same as Hyper+T, as one key: Chrysalis maps Prog to `F19`, Hammerspoon binds `F19` |

For quick replies without touching the current layout. It floats over the
right third — or the right **two thirds** where the app can't fit in a third.
That's the MacBook: a third is 504 pt, but Messages won't go below ~660 and
WhatsApp below 800, and squeezed to the minimum
their fixed sidebars leave a narrow strip for the conversation. On the Dell
a third (853 pt) fits both. The minimums are measured constants in
`FLOAT_MIN_WIDTH` in `init.lua`; asking an app for less makes it keep its
left edge and run off the screen. These are the Hyper keys
where "again" hides the app. Pin the conversations you reply to
most, so Messages opens on them, and allow those people through your work
Focus (System Settings → Focus → People).

### Keep awake (Hammerspoon)

| Shortcut | Action |
|---|---|
| Hyper + 0 | Toggle KeepingYouAwake — the Mac and display stay awake while on |

It goes through KeepingYouAwake's URL scheme, no click on its menu bar cup
(which stays visible, as the at-a-glance state). The state is read, never assumed: while on, KeepingYouAwake runs
a `caffeinate` child process. Hyper+0 checks it, asks for the opposite
(`keepingyouawake:///activate` or `///deactivate` — not the blind `///toggle`),
waits up to 2 s for the process to follow and shows what it found. So clicking
the cup by hand in between never puts the alert out of step; "(didn't change)"
means KeepingYouAwake ignored the request.

### Audio setups (Hammerspoon)

| Shortcut | Action |
|---|---|
| Hyper + Y | Switch to the next audio setup available right now |

Three setups, each an output and an input:

| Setup | Output | Input | Available |
|---|---|---|---|
| 🎧 Headset | Shokz, through the Loop120 dongle (over Bluetooth when the dongle isn't plugged in) | Same | Headset on |
| 🔊 External | The Dell's audio, out to the Eris speakers | PodMic, or the Insta360's mic until the PodMic is plugged in | Docked |
| 💻 Built-in | MacBook speakers | MacBook mic | Undocked |

It switches by itself when something changes. The headset turning on
switches to Headset, docked or not. The headset turning off, docking or
undocking picks External when docked and Built-in otherwise. Hyper+Y steps
through the setups available right now, so docked with the headset on it
flips between Headset and External. A short alert names the setup each time.
When the headset connects through the dongle, the dongle is also unmuted at
full volume: it comes up muted at volume 0 every time. Zoom unmutes it for
itself, but Google Meet and others stay silent. Turn it down with the
headset's own buttons. Only that muted-at-0 dongle is touched: over Bluetooth
directly (undocked) 100 would be the headset's real volume, so a level already
set stays. Hyper+Y and docking leave the volume alone.
System sound effects follow the output.

**The Bluetooth pairing is load-bearing.** The dongle can't report whether
the headset is linked: it shows the same input and output either way. The
headset is also paired with the Mac over Bluetooth ("OpenComm2 by
Shokz_II", connected to both at once), and that link appearing is the
"headset on" signal. Audio still goes through the dongle whenever it's
plugged in. Unpairing the headset from the Mac ends the automatic switch to
it; Hyper+Y then never offers Headset either.

Docked means the Dell's audio output is present. Devices arrive one by one
when you dock, so it acts once the device list has been still for 2 s. Only
a change in headset or dock switches anything: the dongle reconnecting after
sleep leaves a setup you picked with Hyper+Y alone. On External, the input
follows the desk mics: plug the PodMic in and it takes over from the camera's
mic, unplug it and the camera's is back (the alert names the mic). A mic you
picked yourself in Sound settings stays. With neither desk mic present,
External's alert says "no desk mic" and the input is left as it was. Devices are matched by
part of their name (`AUDIO` in `audio.lua`): "PodMic" is a guess at the new
mic's name, so check it once it's plugged in. Cameras are each app's own
setting, not the system's, so Zoom picks the Insta360 or the built-in camera
by itself.

### Slack: park on your own DM (Hammerspoon)

| Shortcut | Action |
|---|---|
| Hyper + N | Slack to your own DM, without bringing it forward |
| Fn + N (Model 100) | Same, two-handed: Hyper and N are both right-hand keys there |

Slack marks messages read as they arrive in the conversation it has open,
so a channel left open can mark things read you never saw. Your own DM gets
nothing new, which makes it the safe place to leave Slack. Hyper+N parks it
there, and Slack also parks itself once it has been in the background for
2 minutes (`SLACK_PARK_AFTER`) with no Slack window visible: hidden,
minimized or fully covered. A Slack window still in view, beside Zoom say,
is left alone and checked again every 2 minutes. Coming back to Slack
within the delay cancels it, so jumping back and forth doesn't park.

Parking presses the DM's entry in Slack's sidebar through accessibility,
which works while Slack is hidden and doesn't bring it forward. A
`slack://` link would: Slack activates itself for every link, even one
opened with `open -g`. The entry is found by the DM's conversation ID, so
it survives a rename. It's in your **Starred** section here, which keeps it
near the top of the sidebar (Slack only builds the rows it shows). If the
entry can't be pressed, Hyper+N opens the link instead, bringing Slack
forward; the automatic park just skips that round, rather than pull Slack
over a call.

The IDs are work details, so they stay out of this repo, in
`~/.config/slack/self-dm.local`:

```
team T0XXXXXXX
dm   D0XXXXXXXXX
```

The team ID is the `T…` part of the address when Slack is open in a
browser (`app.slack.com/client/T…/…`). The DM's ID is the last part of its
link (right-click your DM in the sidebar → Copy link → `…/archives/D…`).
Without the file Hyper+N says so and nothing parks.

### Reloading

Saving any `.lua` file in `config/hammerspoon/` reloads Hammerspoon on its own
(`hs.pathwatcher`), so there's no reload key. To reload
without an edit: `(hs -c 'hs.reload()' &)` in a terminal (in the background:
in the foreground `hs` waits on the reload and hangs).

### Debugging

The `hs` CLI lets you query Hammerspoon from the terminal:

```bash
hs -c 'hs.window.focusedWindow():frame()'   # inspect focused window
hs -c 'hs.application.applicationsForBundleID("com.tinyspeck.slackmacgap")[1]:allWindows()'  # an app's windows
```

Look apps up by bundle ID, as `getApp` does in `init.lua` (it's local, so `hs
-c` can't call it): `hs.application.get("name")` can return a helper process
instead of the app. If an app's windows are invisible to Hammerspoon (returns 0
windows),
restart the app — Electron apps like Slack can lose their accessibility
registration after updates.

### Editing the Karabiner config

- `~/.config/karabiner` is a symlink to the whole `config/karabiner/` directory,
  not just the JSON file. Karabiner saves by writing a temp file and renaming it
  over `karabiner.json`, which used to replace a file symlink with a plain copy.
- Karabiner reformats `karabiner.json` (compact arrays, sorted keys) whenever it
  saves. After editing by hand, let it save once and commit what it wrote, so
  later diffs only show real changes.
- It doesn't always notice hand edits. Force a reload with:

  ```bash
  launchctl kickstart -k gui/$(id -u)/org.pqrs.service.agent.Karabiner-Console-User-Server
  ```

- Check a rule set with `karabiner_cli --lint-complex-modifications` (in
  `/Library/Application Support/org.pqrs/Karabiner-Elements/bin/`); it expects
  a `{"title", "rules"}` file, not the full config.

## Clipboard (Maccy)

Maccy keeps a searchable clipboard history. Press `Cmd+Shift+C` (Maccy's
default) to open the picker, then type to fuzzy-search past copies.

| Action | Shortcut |
|---|---|
| Open clipboard history | `Cmd+Shift+C` |
| Pin / unpin an item | `Option+P` |
| Delete an item | `Option+Backspace` |

The global hotkey takes `Cmd+Shift+C` from every app, e.g. Chrome's "inspect
element" and VS Code's "open terminal". That's deliberate: the more common
`Cmd+Shift+V` is "paste without formatting" in Slack, Notion and Chrome, which
gets used far more. Settings are all Maccy's defaults, so
none are tracked; only "launch at login" needs setting once.

**System Settings → Notifications → Maccy stays off.** Maccy posts a banner
each time it puts an item on the clipboard (a pick from the history, or one of
its Shortcuts actions), but only once macOS lets it notify. If you click Allow
on its notification prompt, every pick then shows a banner. Per-app
notification settings live in a binary blob with no `defaults` key, so
`install.sh` lists this among the manual steps.

Passwords stay out of it: 1Password marks what it copies as concealed, and
Maccy's default ignore list skips concealed and transient clipboard types.
macOS 26's own clipboard history in Spotlight doesn't — it would keep them
for hours — so **System Settings → Spotlight → Results from Clipboard is
off**. It can't be set from a script (the settings pane is sandboxed), so
`install.sh` lists it among the manual steps.

## Screenshots (Shottr)

Shottr replaces the built-in screenshot tool with annotation and OCR:

| Action | Shortcut |
|---|---|
| Capture an area | `Cmd+Shift+4` (the Model 100's butterfly key sends it) |
| Capture the whole screen | `Cmd+Shift+3` |
| Recognize text or a QR code on screen | `Cmd+Ctrl+Option+O` |
| Scrolling capture, a window, repeat the last area, delayed | Shottr's menu (its icon is in Thaw's always-hidden section) |

Shottr took over `Cmd+Shift+3`/`4` from macOS (whose own shortcuts are off in
System Settings → Keyboard → Keyboard Shortcuts → Screenshots); its settings
live in its sandbox, set in its own Settings window.

After capture: annotate with arrows, boxes, blur, or text.
Use the OCR button to extract text from any screenshot.

## Habits worth building

Each of these is set up and fast; the shell history says the old habit still
wins. Swap one at a time.

| Instead of | Use | Why |
|---|---|---|
| `cd <project>`, then `claude`; hunting for the tab Claude is in | `p` | Lists running sessions and repos; Return goes there |
| `cd`, then `cd src/<project>` | `cd <project>` (or `cd <fragment>`) from anywhere | `CDPATH` finds anything in `~/src`; zoxide ranks the rest |
| `git status`, `log`, `diff`, `add -p`, `commit` one at a time | `lazygit` | All of them on one screen; space stages a file, or a hunk or line inside it |
| `cat`/`less` on a Markdown file | `glow file.md` | Rendered: headings, tables, code blocks |
| `grep -r` | `rg pattern` | Recursive by default, skips `.gitignore`d files, much faster |
| `find . -name` | `fd pattern` | Same, for file names; `-e py` for an extension |
| `caffeinate` in a spare tab | Hyper+0 | KeepingYouAwake, shown in the menu bar; no tab to keep open |
| Retyping a long command | `Ctrl+R` | Fuzzy search over every tab's history |
