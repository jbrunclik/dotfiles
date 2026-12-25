#!/usr/bin/env bash
set -euo pipefail

# install.sh takes no options: it installs everything, and is safe to rerun.
# --help says so instead of starting a full install.
case "${1:-}" in
    "") ;;
    -h|--help)
        cat <<'USAGE'
Usage: ./install.sh

Installs and configures everything in this repo, then lists the manual steps:
Homebrew and the Brewfile(s), config symlinks (existing files are backed up
to *.bak), the private overlay, mise runtimes, macOS defaults, the Dock,
Finder default apps, Claude Code, VS Code extensions, the wallpaper.
Safe to rerun; ./drift.sh reports what still differs.
USAGE
        exit 0 ;;
    *) echo "install.sh takes no options (see --help)" >&2; exit 2 ;;
esac

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/links.sh
source "$DOTFILES/lib/links.sh"

if [[ -t 1 ]]; then
    RED='\033[0;31m' GREEN='\033[0;32m' YELLOW='\033[0;33m'
    BLUE='\033[0;34m' BOLD='\033[1m' RESET='\033[0m'
else
    RED='' GREEN='' YELLOW='' BLUE='' BOLD='' RESET=''
fi

header() { echo -e "${BOLD}${BLUE}==> $1${RESET}"; }
warn()   { echo -e "  ${YELLOW}WARNING${RESET}: $1"; }
err()    { echo -e "${RED}Error${RESET}: $1"; }

# A fresh Mac: the Command Line Tools bring git, swiftc and the compilers
# Homebrew needs. The installer is a GUI dialog, so start it and stop here.
if ! xcode-select -p &>/dev/null; then
    xcode-select --install 2>/dev/null || true
    err "Xcode Command Line Tools are needed — finish the installer that just opened, then rerun ./install.sh"
    exit 1
fi

find_brew() {
    command -v brew &>/dev/null && return
    for prefix in /opt/homebrew /usr/local; do
        [ -x "$prefix/bin/brew" ] && eval "$("$prefix/bin/brew" shellenv)" && return
    done
    return 1
}
# Homebrew's signed release .pkg rather than its curl | bash script from a
# moving branch: it only runs if Apple notarized it and it's signed by
# Homebrew's Developer ID team. A new signer stops the install with a
# message rather than running something unexpected.
HOMEBREW_TEAM_ID=927JGANW46
if ! find_brew; then
    header "Installing Homebrew (signed .pkg from its latest GitHub release; asks for your password)"
    pkg="$(mktemp -d)/Homebrew.pkg"
    curl -fsSL -o "$pkg" https://github.com/Homebrew/brew/releases/latest/download/Homebrew.pkg
    sig="$(pkgutil --check-signature "$pkg" 2>&1 || true)"
    if ! grep -q "Notarization: trusted" <<< "$sig" || ! grep -q "($HOMEBREW_TEAM_ID)" <<< "$sig"; then
        err "Homebrew.pkg isn't notarized and signed by team $HOMEBREW_TEAM_ID — not installing it:"
        echo "$sig"
        exit 1
    fi
    sudo installer -pkg "$pkg" -target /
    find_brew || { err "Homebrew installed but brew isn't in /opt/homebrew or /usr/local"; exit 1; }
fi

# macOS ships Bash 3.2, and these scripts use Bash 4+ (mapfile in drift.sh
# and set_dock's check). On a fresh Mac this script starts under 3.2: get
# Homebrew's bash and continue under it, from the top (all of it is rerunnable).
if [ "${BASH_VERSINFO[0]}" -lt 4 ]; then
    header "Installing Homebrew's bash (macOS ships 3.2) and continuing under it"
    brew list --formula bash &>/dev/null || brew install bash
    exec "$(brew --prefix)/bin/bash" "$0" "$@"
fi

header "Installing Homebrew packages"
# Homebrew loads formulae from a non-official tap only once trusted: trust
# this repo's own (Formula/, the patched borders), tapped by the Brewfile
brew trust --tap jbrunclik/dotfiles > /dev/null \
    || warn "couldn't trust the jbrunclik/dotfiles tap — the Brewfile's borders entry will fail"
# Don't let one failed entry abort the whole install (set -e): the mas
# lines fail until you're signed in to the App Store, and a cask can fail on
# a flaky download. drift.sh lists whatever is still missing afterwards.
brew bundle install --file="$DOTFILES/Brewfile" \
    || warn "some Brewfile entries failed (see above) — continuing; re-run after fixing"

header "Linking config files"

for entry in "${LINKS[@]}"; do
    link "$DOTFILES/${entry%%|*}" "${entry#*|}" || true  # says which source is missing
done
# The private overlay, cloned after the public links so gh already has its
# config (SSH remotes). Its Brewfile.local missed the bundle above on a fresh
# clone, so that one gets its own.
cloned_private=0
if [ ! -d "$PRIVATE_DOTFILES" ]; then
    if clone_private; then
        echo -e "  ${GREEN}✓${RESET} cloned $PRIVATE_DOTFILES_REPO into $PRIVATE_DOTFILES"
        cloned_private=1
    else
        warn "no private overlay: couldn't clone $PRIVATE_DOTFILES_REPO into $PRIVATE_DOTFILES (gh auth login, then re-run; set PRIVATE_DOTFILES_REPO for another repo)"
    fi
fi
for entry in ${PRIVATE_LINKS[@]+"${PRIVATE_LINKS[@]}"}; do
    link "$PRIVATE_DOTFILES/${entry%%|*}" "${entry#*|}" || true  # says which source is missing
done

# config/mise/config.toml is linked above, but nothing installs what it lists
# (node, go, java, ccstatusline for Claude Code's status line) until this runs
header "Installing mise runtimes (config/mise/config.toml)"
if command -v mise &>/dev/null; then
    mise install --yes || warn "mise install failed — rerun 'mise install' (drift.sh lists what's missing)"
else
    warn "mise isn't installed (brew bundle above) — runtimes and ccstatusline are missing"
fi
if [ "$cloned_private" -eq 1 ] && [ -f "$HOME/Brewfile.local" ]; then
    brew bundle install --file="$HOME/Brewfile.local" \
        || warn "some Brewfile.local entries failed (see above) — continuing; re-run after fixing"
fi

# Only the directory needs locking down. Don't chmod ~/.ssh/config — it's a
# symlink, so chmod would follow it and change the mode of the file in the
# repo. ssh only rejects a config that is writable by group/other, and the
# repo's 644 already satisfies that.
chmod 700 "$HOME/.ssh"
# gpg warns about "unsafe permissions" on a home dir that link's mkdir -p
# created world-readable
chmod 700 "$HOME/.gnupg"

# Hammerspoon doesn't follow symlinks for init.lua — use a loader file
write_file "dofile(\"$DOTFILES/config/hammerspoon/init.lua\")" "$HOME/.hammerspoon/init.lua"

header "Setting macOS defaults (lib/links.sh)"
for entry in "${DEFAULTS[@]}"; do
    IFS='|' read -r domain key type value <<< "$entry"
    if [ "$type" = shortcut ]; then
        defaults write "$domain" "$key" "$value"   # a plist fragment
    else
        defaults write "$domain" "$key" "-$type" "$value"
    fi
done
echo -e "  ${GREEN}✓${RESET} ${#DEFAULTS[@]} settings"
# shellcheck disable=SC2119
dock_rc=0
n="$(set_dock)" || dock_rc=$?
if [ "$dock_rc" -eq 2 ]; then
    echo -e "  ${GREEN}✓${RESET} Dock: $n items (DOCK), already in place"
elif [ "$dock_rc" -eq 0 ] && set_dock --check > /dev/null; then
    killall Dock 2>/dev/null || true  # no Dock running, e.g. over SSH
    echo -e "  ${GREEN}✓${RESET} Dock: $n items (DOCK)"
else
    killall Dock 2>/dev/null || true
    warn "couldn't set the Dock — is dockutil installed? (brew bundle above); drift.sh shows what differs"
fi

# Touch ID for sudo. /etc/pam.d/sudo_local survives macOS updates (unlike
# /etc/pam.d/sudo) and ships as a template with the pam_tid line commented out.
header "Enabling Touch ID for sudo"
if grep -qs '^auth.*pam_tid.so' /etc/pam.d/sudo_local; then
    echo -e "  ${GREEN}✓${RESET} already enabled"
elif [ -e /etc/pam.d/sudo_local ]; then
    # Never overwrite an existing file: it may hold other local PAM config
    warn "/etc/pam.d/sudo_local exists without pam_tid — add 'auth sufficient pam_tid.so' to it by hand"
elif grep -qs '^#auth.*pam_tid.so' /etc/pam.d/sudo_local.template; then
    sed 's/^#auth/auth/' /etc/pam.d/sudo_local.template | sudo tee /etc/pam.d/sudo_local >/dev/null
    echo -e "  ${GREEN}✓${RESET} /etc/pam.d/sudo_local"
else
    warn "No sudo_local template with a pam_tid line (needs macOS 14+) — skipping"
fi

# Finder "open with" defaults. Each type that actually changes gets a macOS
# consent dialog (no API avoids it); already-correct types are skipped, so this
# only prompts on first run or after drift. See config/finder/default-apps.
header "Setting Finder default apps"
if command -v swiftc &>/dev/null; then
    # shellcheck disable=SC2119
    set_default_apps || warn "some default apps were not set — see above"
else
    warn "swiftc not found — skipping Finder default apps (install Xcode Command Line Tools)"
fi

# Guarded: under set -e, a bat that failed to install would abort everything after
header "Building bat theme cache"
if command -v bat &>/dev/null; then
    bat cache --build || warn "bat cache --build failed — the Catppuccin theme won't load"
else
    warn "bat not installed — skipping its theme cache"
fi

# Merges generic prefs into ~/.claude/settings.json (leaving Claude-Code-managed
# keys and secrets alone) and installs the generic plugin set. See config/claude/.
header "Configuring Claude Code"
bash "$DOTFILES/config/claude/bootstrap.sh"

header "Installing VS Code extensions"
if command -v code &>/dev/null; then
    # `|| [ -n "$ext" ]` so a final line without a trailing newline still runs
    while IFS= read -r ext || [ -n "$ext" ]; do
        [[ -z "$ext" || "$ext" == \#* ]] && continue
        if code --install-extension "$ext" --force >/dev/null 2>&1; then
            echo -e "  ${GREEN}✓${RESET} $ext"
        else
            warn "failed to install extension: $ext"
        fi
    done < "$DOTFILES/config/vscode/extensions.txt"
else
    warn "'code' CLI not found — install VS Code and run 'Shell Command: Install code in PATH'"
fi

# Weekly Homebrew upkeep (brew-autoupdate), then drift.sh: the plist is linked above; load it
# once. bootout first so a changed plist is re-read.
header "Scheduling weekly Homebrew updates"
AGENT="$HOME/Library/LaunchAgents/dotfiles.brew-autoupdate.plist"
launchctl bootout "gui/$(id -u)/dotfiles.brew-autoupdate" 2>/dev/null || true
if launchctl bootstrap "gui/$(id -u)" "$AGENT"; then
    echo -e "  ${GREEN}✓${RESET} brew-autoupdate, then drift.sh, Mondays 9:30 (logs: ~/Library/Logs/brew-autoupdate.log, drift.log)"
else
    warn "couldn't load $AGENT"
fi

# The focused-window border (JankyBorders): a login service, which runs
# ~/.config/borders/bordersrc (linked above) when it starts
header "Starting the window border"
if brew services start jbrunclik/dotfiles/borders > /dev/null 2>&1; then
    echo -e "  ${GREEN}✓${RESET} borders (config: ~/.config/borders/bordersrc)"
else
    warn "couldn't start borders — is it installed? (brew bundle above)"
fi

# The generated wallpaper: rendered and set by `wallpaper`, through Hammerspoon
# (macOS keeps it per display and per Space, so no defaults key carries it).
# Skipped when it's already set; drift.sh checks it the same way.
header "Setting the wallpaper"
variant="$(sed -n 's/^VARIANT_DEFAULT="\(.*\)"/\1/p' "$DOTFILES/wallpaper")"
current_wallpaper() {
    perl -e 'alarm 10; exec @ARGV' hs -c 'return hs.screen.mainScreen():desktopImageURL()' \
        </dev/null 2>/dev/null | sed 's#.*/##'
}
if [[ "$(current_wallpaper)" == "$variant"-* ]]; then
    echo -e "  ${GREEN}✓${RESET} $variant already set"
else
    "$DOTFILES/wallpaper" > /dev/null 2>&1 || true
    # The desktop takes a moment to report the new picture
    for _ in 1 2 3 4 5; do
        [[ "$(current_wallpaper)" == "$variant"-* ]] && break
        sleep 1
    done
    if [[ "$(current_wallpaper)" == "$variant"-* ]]; then
        echo -e "  ${GREEN}✓${RESET} $variant (~/Pictures/Wallpapers)"
    else
        warn "wallpaper not set — it goes through Hammerspoon: once that runs, run wallpaper"
    fi
fi

header "Checking required binaries"
for entry in "${REQUIRED_BINS[@]}"; do
    bin="${entry%%|*}"
    command -v "$bin" &>/dev/null || warn "$bin not on PATH — needed for ${entry#*|}"
done

header "Checking local config files"
for entry in \
    "$HOME/.gitconfig.identity|your [user] name/email and signingkey (the .pub path)" \
    "$HOME/.ssh/config.local|your Host entries" \
    "$HOME/.bash_profile.local|machine-local env vars (secrets: Keychain lookups, see GUIDE.md)"
do
    path="${entry%%|*}"
    [ -f "$path" ] || warn "$path not found — create it with ${entry#*|}"
done

header "Post-install reminders"
# The login shell: these configs are bash ones (bash_profile), but macOS
# starts every account on zsh. Changing it needs your password, so it's a
# reminder rather than a step.
brew_bash="$(brew --prefix)/bin/bash"
login_shell="$(dscl . -read "$HOME" UserShell 2>/dev/null | awk '{print $2}')"
if [ "$login_shell" != "$brew_bash" ]; then
    warn "Your login shell is ${login_shell:-unknown}; the shell config here is for Homebrew's bash:"
    grep -qxF "$brew_bash" /etc/shells \
        || echo -e "    echo $brew_bash | sudo tee -a /etc/shells"
    echo -e "    chsh -s $brew_bash   # then open a new terminal tab"
fi
warn "Grant Accessibility permissions in System Settings → Privacy & Security → Accessibility for:"
echo -e "    - Karabiner-Elements"
echo -e "    - Karabiner-EventViewer (if installed)"
echo -e "    - Hammerspoon"
echo -e "    - Thaw (also Screen Recording — it reads the menu bar icons)"
warn "Install manually (no Homebrew cask):"
echo -e "    - Kensington Konnect — trackball driver (replaces KensingtonWorks), from kensington.com"
echo -e "    - Shokz Connect — headphone firmware and settings, from shokz.com"
warn "Open and configure manually:"
echo -e "    - Maccy — enable launch at login (hotkey: Cmd+Shift+C, the default);"
echo -e "      keep System Settings → Notifications → Maccy off (else a banner on every pick)"
echo -e "    - Shottr — set screenshot hotkeys, launch at login"
echo -e "    - Thaw — launch at login, then sort the menu bar icons into its sections"
echo -e "    - Spotlight — turn off System Settings → Spotlight → Results from Clipboard"
echo -e "      (a second clipboard history, passwords included; no defaults key: the pane is sandboxed)"
echo -e "    - HDR — turn on System Settings → Displays → High Dynamic Range on each display"
echo -e "      (stored per display, so it's no defaults key; connect each display first)"
warn "URL router (links: work → Chrome, rest → Dia):"
echo -e "    - List work domains in ~/.config/url-router/work.local (see GUIDE.md)"
echo -e "    - Make Hammerspoon the default browser: hs -c 'hs.urlevent.setDefaultHandler(\"http\")', then confirm"
warn "Install Chrome theme from Web Store:"
echo -e "    - Search 'Catppuccin Chrome Theme Mocha' or visit the Chrome Web Store"
warn "Set Dia's color (it ignores the Chrome theme):"
echo -e "    - Settings → Profiles → Edit Profile → purple, click it again and turn the dial to 7"
warn "Style websites (Stylus from the Chrome Web Store, in each browser):"
echo -e "    - Install the styles you use from https://userstyles.catppuccin.com"
echo -e "    - iDNES.cz, HN.cz and Gmail's compose window: the repo's own, config/stylus/ (links in GUIDE.md)"
echo -e "    - First set the site itself to dark where it has the option (see GUIDE.md, Browsers)"
warn "Set Slack theme:"
echo -e "    - Preferences → Themes → Create custom theme, paste:"
echo -e "    - #1E1E2E,#F8F8FA,#CBA6F7,#1E1E2E,#11111B,#CDD6F4,#CBA6F7,#EBA0AC,#1E1E2E,#CDD6F4"
warn "Set btop theme:"
echo -e "    - Launch btop → Esc → Options → set color theme to catppuccin_mocha"
warn "Enable background git maintenance (per machine, once per repo you work in):"
echo -e "    - git -C <repo> maintenance register --config-file ~/.gitconfig.local"
echo -e "    - then once: git maintenance start   (not before: start registers into --global, the tracked gitconfig)"

echo -e "\n${BOLD}${GREEN}==> Done!${RESET} Open a new terminal tab to apply changes."
