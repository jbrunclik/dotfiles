#!/usr/bin/env bash
set -euo pipefail

# Usage: drift.sh [--quick]
#   --quick skips the slow checks (Homebrew packages, secrets scan, Finder
#   default apps, Thaw, VS Code extensions) for a fast loop while iterating.
# Each line says OK, a kind of drift (MISSING, CHANGED, …), SKIP, or ERROR
# when the check itself couldn't run (a tool failed): that's reported and the
# rest goes on, rather than aborting. Exit 1 on any drift or error.
# A full run also leaves what it found in ~/.cache/dotfiles/drift.found, which
# the monitor panel shows; launchd does one weekly, after brew-autoupdate.
if [ "${BASH_VERSINFO[0]}" -lt 4 ]; then
    echo "drift.sh needs Bash 4+ (this is $BASH_VERSION, macOS's own): run ./install.sh," >&2
    echo "or /opt/homebrew/bin/bash ./drift.sh" >&2
    exit 2
fi
QUICK=0
case "${1:-}" in
    --quick) QUICK=1 ;;
    "") ;;
    -h|--help) sed -n '3,11p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "usage: drift.sh [--quick]" >&2; exit 2 ;;
esac

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/links.sh
source "$DOTFILES/lib/links.sh"

# Homebrew prints "==> New Formulae/Casks" announcements on stderr during
# auto-update. Those would otherwise be mistaken for package-check output.
export HOMEBREW_NO_AUTO_UPDATE=1

DRIFTED=0

if [[ -t 1 ]]; then
    RED='\033[0;31m' GREEN='\033[0;32m' YELLOW='\033[0;33m'
    BLUE='\033[0;34m' BOLD='\033[1m' RESET='\033[0m'
else
    RED='' GREEN='' YELLOW='' BLUE='' BOLD='' RESET=''
fi

# A full run's output is also kept, for the report written at the end. After
# the colours: stdout is a pipe from here on.
REPORT="$HOME/.cache/dotfiles/drift.found"
if [ "$QUICK" -eq 0 ]; then
    OUTPUT="$(mktemp)"
    trap 'rm -f "$OUTPUT"' EXIT
    exec 3>&1 > >(tee "$OUTPUT")
    TEE=$!
fi

header() { echo -e "${BOLD}${BLUE}$1${RESET}"; }
ERRORS=0
error() { echo -e "  ${RED}ERROR${RESET}    $1"; ERRORS=$((ERRORS + 1)); }
# Gate for a slow section: false (and says so) under --quick
slow() {
    [ "$QUICK" -eq 0 ] && return 0
    echo -e "  ${YELLOW}SKIP${RESET}     --quick"
    return 1
}

# A link is right only when the repo file exists, the destination is a
# symlink to it, and it resolves. A plain file, even one matching the repo,
# no longer follows edits to it.
check() {
    local src="$1" dst="$2"
    if [ ! -e "$src" ]; then
        echo -e "  ${RED}BROKEN${RESET}   $dst: the repo file $src is missing"
        DRIFTED=1
    elif [ ! -e "$dst" ] && [ ! -L "$dst" ]; then
        echo -e "  ${RED}MISSING${RESET}  $dst"
        DRIFTED=1
    elif [ -L "$dst" ]; then
        local target
        target="$(readlink "$dst")"
        if [ "$target" != "$src" ]; then
            echo -e "  ${YELLOW}LINK${RESET}     $dst -> $target (expected $src)"
            DRIFTED=1
        elif [ ! -e "$dst" ]; then
            echo -e "  ${RED}BROKEN${RESET}   $dst -> $target doesn't resolve"
            DRIFTED=1
        else
            echo -e "  ${GREEN}OK${RESET}       $dst"
        fi
    elif ! diff -q "$src" "$dst" > /dev/null 2>&1; then
        echo -e "  ${YELLOW}CHANGED${RESET}  $dst"
        diff -u "$src" "$dst" 2>/dev/null | head -20 || true
        echo ""
        DRIFTED=1
    else
        echo -e "  ${YELLOW}NOT LINKED${RESET} $dst: a copy, not a link — edits to the repo won't reach it"
        DRIFTED=1
    fi
}

echo -e "${BOLD}Checking for drift...${RESET}"
echo ""

header "Symlinks:"
for entry in "${LINKS[@]}"; do
    check "$DOTFILES/${entry%%|*}" "${entry#*|}"
done
if [ -d "$PRIVATE_DOTFILES" ]; then
    echo ""
    header "Symlinks (private overlay, $PRIVATE_DOTFILES):"
    for entry in ${PRIVATE_LINKS[@]+"${PRIVATE_LINKS[@]}"}; do
        check "$PRIVATE_DOTFILES/${entry%%|*}" "${entry#*|}"
    done
fi

echo ""
header "Local files (not in repo):"
for f in "${LOCAL_FILES[@]}"; do
    if [ ! -f "$f" ]; then
        echo -e "  ${RED}MISSING${RESET}  $f"
        DRIFTED=1
    else
        echo -e "  ${GREEN}OK${RESET}       $f"
    fi
done

# Check Touch ID for sudo (install.sh enables it)
echo ""
header "Touch ID for sudo:"
if grep -qs '^auth.*pam_tid.so' /etc/pam.d/sudo_local; then
    echo -e "  ${GREEN}OK${RESET}       /etc/pam.d/sudo_local"
else
    echo -e "  ${RED}MISSING${RESET}  /etc/pam.d/sudo_local (run install.sh)"
    DRIFTED=1
fi

# Check macOS settings (install.sh writes them; an OS update can reset them)
echo ""
header "macOS settings:"
BAD_DEFAULTS=0
for entry in "${DEFAULTS[@]}"; do
    IFS='|' read -r domain key type value <<< "$entry"
    if ! have="$(default_matches "$domain" "$key" "$type" "$value")"; then
        echo -e "  ${YELLOW}CHANGED${RESET}  $domain $key = $have (expected $value)"
        BAD_DEFAULTS=1
        DRIFTED=1
    fi
done
[ "$BAD_DEFAULTS" -eq 0 ] && echo -e "  ${GREEN}All ${#DEFAULTS[@]} settings match.${RESET}"

# Check the Dock's contents and order (install.sh rebuilds it from DOCK)
echo ""
header "Dock:"
if ! command -v dockutil &>/dev/null; then
    echo -e "  ${RED}MISSING${RESET}  dockutil (brew bundle install)"
    DRIFTED=1
elif dock_diff="$(set_dock --check)"; then
    echo -e "  ${GREEN}OK${RESET}       matches DOCK, in order"
else
    echo -e "  ${YELLOW}CHANGED${RESET}  the Dock differs from DOCK (./install.sh rebuilds it)"
    echo "$dock_diff"
    DRIFTED=1
fi

# Check Hammerspoon loader file
echo ""
header "Hammerspoon:"
HS_INIT="$HOME/.hammerspoon/init.lua"
if [ ! -f "$HS_INIT" ]; then
    echo -e "  ${RED}MISSING${RESET}  $HS_INIT"
    DRIFTED=1
elif grep -qF "dofile(\"$DOTFILES/config/hammerspoon/init.lua\")" "$HS_INIT" 2>/dev/null; then
    echo -e "  ${GREEN}OK${RESET}       $HS_INIT (dofile loader)"
else
    echo -e "  ${YELLOW}CHANGED${RESET}  $HS_INIT (not pointing to dotfiles)"
    DRIFTED=1
fi

# Check Brewfile packages.
#
# `brew bundle check` counts a package as unmet when it is merely OUTDATED, not
# only when it is absent — and this machine routinely carries dozens of outdated
# formulae, so it reported ~15 installed packages as "unmet". Only a genuinely
# missing package is drift; outdated is a soft note cleared by
# `brew bundle install`. So check installation directly against `brew list`
# (version-agnostic) and surface outdated separately without failing.
echo ""
check_packages() {
    # The Brewfile also loads the untracked ~/Brewfile.local (work tools etc.).
    BREWFILES=("$DOTFILES/Brewfile")
    [ -f "$HOME/Brewfile.local" ] && BREWFILES+=("$HOME/Brewfile.local")
    # Tap-qualified names (org/tap/name) are compared by their last component,
    # which is what `brew list` prints.
    mapfile -t WANT_FORMULAE < <(grep -hE '^brew "' "${BREWFILES[@]}" | sed -E 's/^brew "([^"]+)".*/\1/; s|.*/||')
    mapfile -t WANT_CASKS    < <(grep -hE '^cask "' "${BREWFILES[@]}" | sed -E 's/^cask "([^"]+)".*/\1/')
    mapfile -t WANT_MAS      < <(grep -hE '^mas "' "${BREWFILES[@]}" | sed -E 's/^mas "([^"]+)", *id: *([0-9]+).*/\2 \1/')
    if ! INSTALLED_FORMULAE="$(brew list --formula -1 2>/dev/null)" \
        || ! INSTALLED_CASKS="$(brew list --cask -1 2>/dev/null)"; then
        error "couldn't list Homebrew packages ('brew list' failed)"
        return 0
    fi
    if ! OUTDATED_ALL="$(brew outdated --quiet 2>/dev/null)"; then
        error "couldn't list outdated Homebrew packages ('brew outdated' failed)"
        OUTDATED_ALL=""
    fi

    MISSING_PKGS=()
    OUTDATED_PKGS=()
    for f in "${WANT_FORMULAE[@]}"; do
        if ! grep -qxF "$f" <<< "$INSTALLED_FORMULAE"; then
            MISSING_PKGS+=("$f (formula)")
        elif grep -qxF "$f" <<< "$OUTDATED_ALL"; then
            OUTDATED_PKGS+=("$f")
        fi
    done
    for c in "${WANT_CASKS[@]}"; do
        if ! grep -qxF "$c" <<< "$INSTALLED_CASKS"; then
            MISSING_PKGS+=("$c (cask)")
        elif grep -qxF "$c" <<< "$OUTDATED_ALL"; then
            OUTDATED_PKGS+=("$c")
        fi
    done
    if [ "${#WANT_MAS[@]}" -gt 0 ]; then
        if INSTALLED_MAS="$(mas list 2>/dev/null | awk '{print $1}')" && [ -n "$INSTALLED_MAS" ]; then
            for entry in "${WANT_MAS[@]}"; do
                grep -qxF "${entry%% *}" <<< "$INSTALLED_MAS" || MISSING_PKGS+=("${entry#* } (App Store)")
            done
        else
            error "couldn't list App Store apps ('mas list' failed or listed nothing)"
        fi
    fi

    if [ "${#MISSING_PKGS[@]}" -gt 0 ]; then
        for p in "${MISSING_PKGS[@]}"; do
            echo -e "  ${RED}MISSING${RESET}  $p"
        done
        DRIFTED=1
    else
        echo -e "  ${GREEN}All packages installed.${RESET}"
    fi
    if [ "${#OUTDATED_PKGS[@]}" -gt 0 ]; then
        # Informational only — outdated is not drift. Run 'brew bundle install'.
        echo -e "  ${YELLOW}OUTDATED${RESET} ${#OUTDATED_PKGS[@]} (update with 'brew bundle install'): ${OUTDATED_PKGS[*]}"
    fi
}
header "Brewfile packages:"
if slow; then check_packages; fi

# Check binaries the configs shell out to
echo ""
header "Required binaries:"
MISSING_BINS=0
for entry in "${REQUIRED_BINS[@]}"; do
    bin="${entry%%|*}"
    if ! command -v "$bin" &>/dev/null; then
        echo -e "  ${RED}MISSING${RESET}  $bin (${entry#*|})"
        MISSING_BINS=1
        DRIFTED=1
    fi
done
[ "$MISSING_BINS" -eq 0 ] && echo -e "  ${GREEN}All required binaries on PATH.${RESET}"

# mise runtimes: config/mise/config.toml is linked, but nothing installs what
# it asks for until `mise install` runs
echo ""
header "mise tools:"
if command -v mise &>/dev/null; then
    if ! MISSING_MISE="$(mise ls --missing --global 2>/dev/null | awk '{print $1 " " $2}')"; then
        error "couldn't ask mise for missing tools ('mise ls' failed)"
    elif [ -n "$MISSING_MISE" ]; then
        while IFS= read -r t; do echo -e "  ${RED}MISSING${RESET}  $t (run 'mise install')"; done <<< "$MISSING_MISE"
        DRIFTED=1
    else
        echo -e "  ${GREEN}All global tools installed.${RESET}"
    fi
else
    echo -e "  ${YELLOW}SKIPPED${RESET} ('mise' not in PATH)"
fi

# Claude Code settings: bootstrap.sh merges settings.base.json into the live
# settings.json, which Claude Code owns and rewrites — so check every value
# the base sets is still there
echo ""
header "Claude Code settings:"
CLAUDE_SETTINGS="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"
if [ -f "$CLAUDE_SETTINGS" ]; then
    CHANGED_KEYS="$(jq -rn --slurpfile base "$DOTFILES/config/claude/settings.base.json" \
        --slurpfile live "$CLAUDE_SETTINGS" '
        $base[0] | paths(scalars) as $p
        | select(($live[0] | getpath($p)) != ($base[0] | getpath($p)))
        | "\($p | map(tostring) | join(".")) = \($live[0] | getpath($p) | tojson) (expected \($base[0] | getpath($p) | tojson))"
    ' 2>/dev/null)" || CHANGED_KEYS="could not parse $CLAUDE_SETTINGS"
    if [ -n "$CHANGED_KEYS" ]; then
        while IFS= read -r k; do echo -e "  ${YELLOW}CHANGED${RESET}  $k"; done <<< "$CHANGED_KEYS"
        echo -e "           run 'bash config/claude/bootstrap.sh'"
        DRIFTED=1
    else
        echo -e "  ${GREEN}OK${RESET}       every settings.base.json value present"
    fi
else
    echo -e "  ${RED}MISSING${RESET}  $CLAUDE_SETTINGS (run 'bash config/claude/bootstrap.sh')"
    DRIFTED=1
fi

# Secrets belong in the Keychain, passed in by the claude() wrapper and
# referenced as ${VAR} (GUIDE: "Secrets in the shell"). `claude mcp add
# --header` writes a literal token into ~/.claude.json, so check after the
# fact. Two layers: a literal credential-looking header or env value in any
# mcpServers block or settings env (catches tokens of any format), then
# gitleaks for known token formats anywhere else in the files (a token pasted
# into a prompt). Only locations are printed, never values.
# KNOWN_SECRETS lists locations to leave out, as printed but without
# gitleaks' "line N: ", which moves. A line covers one finding, so a second
# token of the same kind still shows.
KNOWN_SECRETS="$HOME/.config/dotfiles/known-secrets.local"
echo ""
check_secrets() {
    CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
    CLAUDE_JSON="${CLAUDE_CONFIG_DIR:+$CLAUDE_CONFIG_DIR/.claude.json}"
    CLAUDE_JSON="${CLAUDE_JSON:-$HOME/.claude.json}"
    SECRET_FILES=()
    for f in "$CLAUDE_JSON" "$CLAUDE_DIR/settings.json" "$CLAUDE_DIR/settings.local.json"; do
        [ -f "$f" ] && SECRET_FILES+=("$f")
    done
    SECRETS=""
    for f in ${SECRET_FILES[@]+"${SECRET_FILES[@]}"}; do
        found="$(jq -r '
            def credential: test("(?i)auth|token|key|secret|passw|cookie|credential|(^|_)pat$");
            def literal: type == "string" and (test("\\$\\{") | not)
                and (sub("^(?i)(bearer|basic|token) +"; "") | length >= 8);
            [ ([], paths(objects)) as $p | getpath($p) as $o
              | ( ($o.mcpServers? // {} | to_entries[] | .key as $s | .value
                    | ((.headers // {}) | to_entries[] | select(.key | credential) | select(.value | literal)
                        | $p + ["mcpServers", $s, "headers", .key]),
                      ((.env // {}) | to_entries[] | select(.key | credential) | select(.value | literal)
                        | $p + ["mcpServers", $s, "env", .key])),
                  (if ($p | length) == 0 then ($o.env? // {}) | to_entries[]
                      | select(.key | credential) | select(.value | literal) | ["env", .key]
                   else empty end) )
            ] | unique[] | map(tostring) | join(".")' "$f" 2>/dev/null)" \
            || found="(could not parse)"
        while IFS= read -r loc; do
            [ -n "$loc" ] && SECRETS+="${f/#$HOME/\~}: $loc"$'\n'
        done <<< "$found"
    done
    if command -v gitleaks &>/dev/null && [ ${#SECRET_FILES[@]} -gt 0 ]; then
        report="$(mktemp)"
        for f in "${SECRET_FILES[@]}"; do
            gitleaks dir "$f" --no-banner --redact -f json -r "$report" >/dev/null 2>&1 || true
            while IFS= read -r rule; do
                [ -n "$rule" ] && SECRETS+="${f/#$HOME/\~}: $rule (gitleaks)"$'\n'
            done < <(jq -r '.[] | "line \(.StartLine): \(.RuleID)"' "$report" 2>/dev/null)
        done
        rm -f "$report"
    fi
    declare -A known=()
    if [ -f "$KNOWN_SECRETS" ]; then
        while IFS= read -r loc || [ -n "$loc" ]; do
            [[ -z "$loc" || "$loc" == \#* ]] || known[$loc]=$(( ${known[$loc]:-0} + 1 ))
        done < "$KNOWN_SECRETS"
    fi
    NEW_SECRETS=()
    skipped=0
    while IFS= read -r s; do
        [ -z "$s" ] && continue
        loc="$(sed -E 's/: line [0-9]+: /: /' <<< "$s")"
        if [ "${known[$loc]:-0}" -gt 0 ]; then
            known[$loc]=$(( known[$loc] - 1 ))
            skipped=$((skipped + 1))
        else
            NEW_SECRETS+=("$s")
        fi
    done <<< "$SECRETS"
    if [ "${#NEW_SECRETS[@]}" -gt 0 ]; then
        for s in "${NEW_SECRETS[@]}"; do echo -e "  ${RED}SECRET${RESET}   $s"; done
        echo -e "           move it to the Keychain and reference it as \${VAR} (GUIDE: Secrets in the shell)"
        DRIFTED=1
    else
        echo -e "  ${GREEN}OK${RESET}       no literal credentials in ${#SECRET_FILES[@]} files$([ "$skipped" -gt 0 ] && echo " ($skipped known, in ${KNOWN_SECRETS/#$HOME/\~})")"
    fi
}
header "Secrets in Claude Code config:"
if slow; then check_secrets; fi

# Check Neovim treesitter parsers actually got installed
echo ""
header "Neovim treesitter parsers:"
if command -v nvim &>/dev/null; then
    TS_COUNT="$(nvim --headless \
        "+lua local ok, ts = pcall(require, 'nvim-treesitter'); io.write(ok and #ts.get_installed() or -1)" \
        "+qa" 2>/dev/null || echo -1)"
    if [ "$TS_COUNT" -gt 0 ]; then
        echo -e "  ${GREEN}OK${RESET}       $TS_COUNT parsers installed"
    elif [ "$TS_COUNT" -eq 0 ]; then
        echo -e "  ${RED}MISSING${RESET}  no parsers installed — run ':TSInstall' or restart nvim"
        DRIFTED=1
    else
        echo -e "  ${YELLOW}SKIPPED${RESET} (nvim-treesitter not loaded yet)"
    fi
else
    echo -e "  ${YELLOW}SKIPPED${RESET} ('nvim' not in PATH)"
fi

# Check Finder default apps
echo ""
check_default_apps() {
    if command -v swiftc &>/dev/null; then
        set_default_apps --check || DRIFTED=1
    else
        echo -e "  ${YELLOW}SKIP${RESET}     swiftc not found"
    fi
}
header "Finder default apps:"
if slow; then check_default_apps; fi

# URL router: with a work-domain list present, Hammerspoon must be the default
# browser, or links quietly stop being routed (an MDM can reset it)
echo ""
header "Default browser (URL router):"
if [ -f "$HOME/.config/url-router/work.local" ]; then
    handler="$(python3 -c '
import plistlib, os
p = os.path.expanduser("~/Library/Preferences/com.apple.LaunchServices/com.apple.launchservices.secure.plist")
hs = [h.get("LSHandlerRoleAll", "") for h in plistlib.load(open(p, "rb")).get("LSHandlers", []) if h.get("LSHandlerURLScheme") == "https"]
print(hs[0] if hs else "none")' 2>/dev/null || echo unknown)"
    if [ "$handler" = "org.hammerspoon.hammerspoon" ]; then
        echo -e "  ${GREEN}OK${RESET}       https → Hammerspoon"
    else
        echo -e "  ${YELLOW}CHANGED${RESET}  https → $handler (expected Hammerspoon; run hs -c 'hs.urlevent.setDefaultHandler(\"http\")')"
        DRIFTED=1
    fi
else
    echo -e "  ${YELLOW}SKIP${RESET}     no ~/.config/url-router/work.local — every link goes to Dia"
fi

# The focused-window border: installed, but not running, is a quiet loss
echo ""
header "Window border:"
if pgrep -x borders > /dev/null; then
    echo -e "  ${GREEN}OK${RESET}       borders is running"
else
    echo -e "  ${RED}MISSING${RESET}  borders isn't running (brew services start jbrunclik/dotfiles/borders)"
    DRIFTED=1
fi

# The generated wallpaper on the main display: the file wallpaper sets, or
# Hammerspoon's menu bar band drawn from it (both named <variant>-<size>…)
echo ""
header "Wallpaper:"
variant="$(sed -n 's/^VARIANT_DEFAULT="\(.*\)"/\1/p' "$DOTFILES/wallpaper")"
current="$(perl -e 'alarm 10; exec @ARGV' hs -c 'return hs.screen.mainScreen():desktopImageURL()' \
    </dev/null 2>/dev/null | sed 's#.*/##')" || current=""
if [ -z "$current" ]; then
    echo -e "  ${YELLOW}SKIP${RESET}     Hammerspoon not running"
elif [[ "$current" == "$variant"-* ]]; then
    echo -e "  ${GREEN}OK${RESET}       $variant"
else
    echo -e "  ${YELLOW}CHANGED${RESET}  $current (expected $variant; run wallpaper)"
    DRIFTED=1
fi

# Updates: the weekly Homebrew agent must be loaded and have succeeded within
# ~10 days (a missed Monday runs at the next wake); dotfiles-update (Neovim
# plugins, casks, mise, App Store) is only a reminder after 14 days
echo ""
header "Updates:"
now=$(date +%s)
if launchctl print "gui/$(id -u)/dotfiles.brew-autoupdate" > /dev/null 2>&1; then
    ok_at=$(cat "$HOME/.cache/dotfiles/brew-autoupdate.ok" 2>/dev/null || echo 0)
    { read -r tried_at tried_result < "$HOME/.cache/dotfiles/brew-autoupdate.attempt"; } 2>/dev/null \
        || { tried_at=0; tried_result=""; }
    days=$(( (now - ok_at) / 86400 ))
    if [ "$tried_result" = failed ] && [ "$tried_at" -gt "$ok_at" ]; then
        echo -e "  ${YELLOW}CHANGED${RESET}  brew-autoupdate's last run failed ($(( (now - tried_at) / 86400 )) days ago)$([ "$ok_at" -gt 0 ] && echo ", last success ${days} days ago" || echo ", never succeeded") — see ~/Library/Logs/brew-autoupdate.log"
        DRIFTED=1
    elif [ "$ok_at" -eq 0 ]; then
        echo -e "  ${YELLOW}NOTE${RESET}     brew-autoupdate hasn't completed yet (first run: next Monday 9:30)"
    elif [ "$days" -gt 10 ]; then
        echo -e "  ${YELLOW}CHANGED${RESET}  brew-autoupdate last succeeded ${days} days ago — see ~/Library/Logs/brew-autoupdate.log"
        DRIFTED=1
    else
        echo -e "  ${GREEN}OK${RESET}       brew-autoupdate (last success ${days} days ago)"
    fi
else
    echo -e "  ${RED}MISSING${RESET}  the brew-autoupdate agent isn't loaded (run install.sh)"
    DRIFTED=1
fi
# .ok is the last clean run; .last is "<time> <ok | what failed>" of the last
# run. Stamps from before .ok existed hold only a time: count those as clean.
{ read -r last last_result < "$HOME/.cache/dotfiles/dotfiles-update.last"; } 2>/dev/null \
    || { last=0; last_result=""; }
clean=$(cat "$HOME/.cache/dotfiles/dotfiles-update.ok" 2>/dev/null \
    || { [ -z "$last_result" ] && echo "$last"; } || echo 0)
clean=${clean:-0}
days=$(( (now - clean) / 86400 ))
if [ -n "$last_result" ] && [ "$last_result" != ok ] && [ "$last" -gt "$clean" ]; then
    echo -e "  ${YELLOW}DUE${RESET}      dotfiles-update's last run ($(( (now - last) / 86400 )) days ago) had problems: $last_result — rerun after fixing"
elif [ "$clean" -eq 0 ] || [ "$days" -gt 14 ]; then
    echo -e "  ${YELLOW}DUE${RESET}      dotfiles-update$([ "$clean" -gt 0 ] && echo " (last clean run ${days} days ago)") — Neovim plugins, casks, mise, App Store"
else
    echo -e "  ${GREEN}OK${RESET}       dotfiles-update (last clean run ${days} days ago)"
fi

# Time Machine: macOS says little when a network backup stops, so remind after
# 7 days without a completed one. `defaults` and `destinationinfo` because
# they also work from launchd: the plist itself and `tmutil latestbackup` need
# Full Disk Access. SnapshotDates holds completed backups only, unlike
# LastBackupActivity.
echo ""
check_backups() {
    local dest last days
    if ! dest="$(tmutil destinationinfo 2>/dev/null)"; then
        error "couldn't ask Time Machine for its disk ('tmutil destinationinfo' failed)"
        return 0
    elif ! grep -q '^Name' <<< "$dest"; then
        echo -e "  ${YELLOW}NOTE${RESET}     no backup disk set (GUIDE: Backups)"
        return 0
    fi
    if ! last="$(defaults export /Library/Preferences/com.apple.TimeMachine - 2>/dev/null | python3 -c '
import calendar, plistlib, sys
dates = [d for x in plistlib.loads(sys.stdin.buffer.read())["Destinations"] for d in x.get("SnapshotDates", [])]
print(calendar.timegm(max(dates).utctimetuple()) if dates else 0)' 2>/dev/null)"; then
        error "couldn't read Time Machine's backup dates"
        return 0
    fi
    days=$(( (now - last) / 86400 ))
    if [ "$last" -eq 0 ]; then
        echo -e "  ${YELLOW}DUE${RESET}      Time Machine hasn't completed a backup yet"
    elif [ "$days" -ge 7 ]; then
        echo -e "  ${YELLOW}DUE${RESET}      Time Machine's last backup was ${days} days ago — is its disk reachable? (GUIDE: Backups)"
    else
        echo -e "  ${GREEN}OK${RESET}       last completed ${days} days ago"
    fi
}
header "Backups (Time Machine):"
check_backups

# Thaw menu bar layout (config/thaw/layout). On the MacBook's own display
# thaw-layout doesn't judge — that display has its own Thaw profile.
echo ""
check_thaw() {
    if pgrep -x Thaw > /dev/null && pgrep -x Hammerspoon > /dev/null; then
        if THAW_OUT="$("$DOTFILES/thaw-layout" 2>&1)"; then
            echo -e "  ${GREEN}OK${RESET}       $(head -1 <<< "$THAW_OUT")"
        else
            echo -e "  ${YELLOW}CHANGED${RESET}  Thaw's menu bar layout; run ./thaw-layout for details:"
            while IFS= read -r line; do echo "           $line"; done <<< "$THAW_OUT"
            DRIFTED=1
        fi
    else
        echo -e "  ${YELLOW}SKIPPED${RESET} (Thaw or Hammerspoon not running)"
    fi
}
header "Menu bar layout (Thaw):"
if slow; then check_thaw; fi

# Check VS Code extensions
echo ""
check_vscode() {
    if command -v code &>/dev/null; then
        INSTALLED_EXTS="$(code --list-extensions 2>/dev/null)" \
            || { error "couldn't list VS Code extensions ('code --list-extensions' failed)"; return 0; }
        MISSING_EXTS=""
        while IFS= read -r ext || [ -n "$ext" ]; do
            [[ -z "$ext" || "$ext" == \#* ]] && continue
            # -x so a shorter id can't be satisfied by a longer installed one
            # (e.g. ms-python.python vs ms-python.vscode-python-envs)
            if ! grep -qxFi "$ext" <<< "$INSTALLED_EXTS"; then
                MISSING_EXTS="$MISSING_EXTS $ext"
                DRIFTED=1
            fi
        done < "$DOTFILES/config/vscode/extensions.txt"
        if [ -n "$MISSING_EXTS" ]; then
            echo -e "  ${RED}MISSING${RESET} extensions:$MISSING_EXTS"
        else
            echo -e "  ${GREEN}All extensions installed.${RESET}"
        fi
        # Extras: installed but neither listed nor pulled in by a listed one (an
        # extensionDependencies / extensionPack entry, followed recursively).
        # Extensions arrive by recommendation prompts too, so list or uninstall.
        EXPECTED_EXTS="$(cat "$HOME"/.vscode/extensions/*/package.json 2>/dev/null | jq -rn \
            --rawfile list "$DOTFILES/config/vscode/extensions.txt" '
            ([inputs | {key: ("\(.publisher).\(.name)" | ascii_downcase),
                        value: [(.extensionDependencies // [])[], (.extensionPack // [])[]] | map(ascii_downcase)}]
             | from_entries) as $deps
            | def closure: . as $s | ($s + [$s[] | $deps[.] // [] | .[]] | unique) as $n
                           | if $n == $s then $s else $n | closure end;
            $list | split("\n") | map(ascii_downcase | select(length > 0 and (startswith("#") | not)))
            | closure | .[]' 2>/dev/null)" || EXPECTED_EXTS=""
        EXTRA_EXTS=""
        while IFS= read -r ext; do
            [ -z "$ext" ] && continue
            grep -qxFi "$ext" <<< "$EXPECTED_EXTS" || EXTRA_EXTS="$EXTRA_EXTS $ext"
        done <<< "$INSTALLED_EXTS"
        if [ -n "$EXTRA_EXTS" ]; then
            echo -e "  ${YELLOW}EXTRA${RESET}   not in extensions.txt:$EXTRA_EXTS (list them or 'code --uninstall-extension')"
            DRIFTED=1
        fi
    else
        echo -e "  ${YELLOW}SKIPPED${RESET} ('code' CLI not in PATH)"
    fi
}
header "VS Code extensions:"
if slow; then check_vscode; fi

echo ""
[ "$QUICK" -eq 1 ] && echo -e "${YELLOW}Quick run: the slow checks were skipped.${RESET}"
if [ "$ERRORS" -gt 0 ]; then
    echo -e "${BOLD}${RED}Couldn't check $ERRORS thing(s)${RESET} — see ERROR above; fix the tool and rerun."
fi
if [ "$DRIFTED" -eq 0 ]; then
    [ "$ERRORS" -eq 0 ] && echo -e "${BOLD}${GREEN}No drift detected. Everything matches.${RESET}"
else
    echo -e "${BOLD}${RED}Drift detected!${RESET} Run ${BOLD}./install.sh${RESET} to re-sync, or update the repo."
fi

# The report: the time, then "<kind><tab><text>" per finding (OUTDATED, NOTE
# and SKIP aren't: they need nothing done). Moved into place, never half read.
if [ "$QUICK" -eq 0 ]; then
    exec >&3 3>&-
    wait "$TEE" || true
    mkdir -p "${REPORT%/*}"
    {
        date +%s
        sed -E $'s/\x1b\\[[0-9;]*m//g' "$OUTPUT" | perl -ne '
            s/^  (?:✗|\?)  /  CHANGED  default app /;  # set-default-apps marks its own
            next unless /^  (BROKEN|MISSING|LINK|CHANGED|NOT LINKED|SECRET|DUE|EXTRA|ERROR) +(.+)/;
            my ($kind, $text) = ($1, $2);
            $text =~ s/\Q$ENV{HOME}\E/~/g;
            print "$kind\t$text\n"'
    } > "$REPORT.tmp" && mv "$REPORT.tmp" "$REPORT"
fi
[ "$DRIFTED" -eq 0 ] && [ "$ERRORS" -eq 0 ]
