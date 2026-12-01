#!/bin/bash
# Sets up a Mac for AI Design Coding at Make Studio and keeps it current.
# Safe to run again: installed tools are kept or updated, nothing is removed.
#
#   bash setup.sh            install and set up (asks for password, git identity, GitHub login)
#   bash setup.sh --update   bring tools up to date, never asks; also run weekly by a launchd agent
#   bash setup.sh --check    only report, change nothing
#   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/hello-make-studio/make-setup/main/setup.sh)" [_ --update|--check]
#                            the same without a clone; script and Brewfile come from GitHub
#
# Steps: Homebrew, the tools in Brewfile, PATH for Node and Claude Code, Claude Code,
# git identity, GitHub login, weekly update agent, state file for the make-design-coding plugin.
#
# Raise setup_version whenever the Brewfile or a requirement changes. The plugin
# make-design-coding names the version it needs and asks for an update below it.
set -euo pipefail

setup_version=1
min_node=24
raw_base="https://raw.githubusercontent.com/hello-make-studio/make-setup/main"
support="${MAKE_SETUP_HOME:-$HOME/Library/Application Support/make-setup}"
agent_label="studio.make.setup-update"
agent_plist="$HOME/Library/LaunchAgents/$agent_label.plist"
log_file="$HOME/Library/Logs/make-setup.log"
profile="$HOME/.zprofile"
marker="# make-setup"

mode=install
case "${1:-}" in
  --check) mode=check ;;
  --update) mode=update ;;
  "") ;;
  *) echo "Unbekannte Option: $1"; exit 2 ;;
esac
check_only=false; [[ $mode == check ]] && check_only=true
interactive=false; [[ $mode == install ]] && interactive=true
missing=0

say()  { printf '\n\033[1m%s\033[0m\n' "$*"; }
good() { printf '  ok      %s\n' "$*"; }
miss() { printf '  fehlt   %s\n' "$*"; missing=$((missing + 1)); }
stamp() { date -u +%Y-%m-%dT%H:%M:%SZ; }

# The plugin reads this file; it never contains anything personal.
write_state() {
  mkdir -p "$support"
  printf '{\n  "setupVersion": %s,\n  "lastRun": "%s",\n  "mode": "%s",\n  "result": "%s"\n}\n' \
    "$setup_version" "$(stamp)" "$mode" "$1" > "$support/state.json"
}
# An update that stops halfway is recorded as an error, so the plugin can say so.
on_exit() {
  local status=$?
  if [[ $mode != check && $status -ne 0 && ! -f "$support/.state-written" ]]; then write_state error || true; fi
  rm -f "$support/.state-written"
}
trap on_exit EXIT

# Appends a line to ~/.zprofile once and runs it in this shell.
add_to_profile() {
  local line="$1"
  touch "$profile"
  if ! grep -qxF "$line" "$profile"; then
    printf '%s\n%s\n' "$marker" "$line" >> "$profile"
  fi
  eval "$line"
}

# Node as the person's own login shell sees it (nvm, fnm etc. load there).
login_node_major() {
  zsh -lic 'node -v' </dev/null 2>/dev/null | tail -1 | sed -nE 's/^v([0-9]+)\..*/\1/p'
}

[[ "$(uname -s)" == "Darwin" ]] || { echo "Dieses Skript ist für macOS."; exit 1; }
if [[ "$(id -u)" -eq 0 ]]; then echo "Bitte ohne sudo ausführen."; exit 1; fi
[[ $mode == update ]] && echo "--- make-setup update $(stamp)"

# --- Script and Brewfile ---
# Run from a clone: use the files next to the script. Otherwise keep a local copy in the
# support folder, refreshed from GitHub on every run; the weekly agent runs that copy.
script="${BASH_SOURCE[0]:-}"
script_dir=""; [[ -n "$script" && -f "$script" ]] && script_dir="$(cd "$(dirname "$script")" && pwd)"
if [[ -n "$script_dir" && "$script_dir" != "$support" && -f "$script_dir/Brewfile" ]]; then
  brewfile="$script_dir/Brewfile"
else
  brewfile="$support/Brewfile"
  if ! $check_only; then
    mkdir -p "$support"
    tmp="$(mktemp -d)"
    if curl -fsSL "$raw_base/Brewfile" -o "$tmp/Brewfile" && curl -fsSL "$raw_base/setup.sh" -o "$tmp/setup.sh"; then
      mv "$tmp/Brewfile" "$support/Brewfile"; mv "$tmp/setup.sh" "$support/setup.sh"
    elif [[ ! -f "$brewfile" ]]; then
      echo "Brewfile konnte nicht geladen werden."; exit 1
    else
      echo "  GitHub nicht erreichbar, es gilt die lokale Kopie."
    fi
    rm -rf "$tmp"
  elif [[ ! -f "$brewfile" ]]; then
    brewfile="$(mktemp -d)/Brewfile"
    curl -fsSL "$raw_base/Brewfile" -o "$brewfile" || { echo "Brewfile konnte nicht geladen werden."; exit 1; }
  fi
fi
# The agent always runs the support copy; from a clone, place one there too.
if ! $check_only && [[ ! -f "$support/setup.sh" ]]; then
  mkdir -p "$support"; cp "$script_dir/setup.sh" "$support/setup.sh"; cp "$brewfile" "$support/Brewfile"
fi

# --- Homebrew ---
say "Homebrew"
brew_bin=""
for candidate in /opt/homebrew/bin/brew /usr/local/bin/brew; do
  [[ -x "$candidate" ]] && { brew_bin="$candidate"; break; }
done
if [[ -z "$brew_bin" ]]; then
  if ! $interactive; then
    miss "Homebrew (einrichten mit dem Setup-Befehl ohne Option)"
    [[ $mode == update ]] && exit 1
  else
    echo "  Homebrew wird installiert. Gleich fragt der Installer nach deinem Mac-Passwort"
    echo "  (beim Tippen erscheint nichts) und ggf. nach den Xcode Command Line Tools."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    for candidate in /opt/homebrew/bin/brew /usr/local/bin/brew; do
      [[ -x "$candidate" ]] && { brew_bin="$candidate"; break; }
    done
    [[ -n "$brew_bin" ]] || { echo "Homebrew wurde nicht gefunden. Bitte Ausgabe oben prüfen."; exit 1; }
  fi
fi
if [[ -n "$brew_bin" ]]; then
  if $check_only; then eval "$("$brew_bin" shellenv)"; else add_to_profile "eval \"\$($brew_bin shellenv)\""; fi
  good "Homebrew $(brew --version | head -1 | awk '{print $2}')"
fi

# --- Tools from the Brewfile ---
say "Werkzeuge aus dem Brewfile"
# Whoever already runs Node >= min_node (nvm, fnm, ...) keeps it; no second Node from Homebrew.
major="$(login_node_major || true)"
own_node=false
[[ -n "$major" && "$major" -ge "$min_node" ]] && own_node=true
# A Homebrew Node of our own counts as installed by us, not as the person's own.
if $own_node && [[ -n "$brew_bin" ]] && zsh -lic 'command -v node' </dev/null 2>/dev/null | tail -1 | grep -q "$(brew --prefix)/opt/node@"; then own_node=false; fi
skip=""
$own_node && skip="node@$min_node"
if [[ -n "$brew_bin" ]]; then
  # Apps installed by hand (e.g. GitHub Desktop) stay as they are; brew would refuse to overwrite them.
  cask_skip=""
  while read -r c; do
    [[ -z "$c" ]] && continue
    brew list --cask "$c" >/dev/null 2>&1 && continue
    # The app's current file name plus every name of the cask (catches renamed apps, e.g. Cursor -> Grok Build).
    info="$(brew info --cask --json=v2 "$c")"
    names="$( { grep -oE '"[^"/]+\.app"' <<< "$info" | tr -d '"'
      sed -nE 's/.*"name": *\[([^]]*)\].*/\1/p' <<< "$(tr -d '\n' <<< "$info")" | tr ',' '\n' | sed -E 's/^ *"//; s/" *$//; s/$/.app/'; } )"
    while read -r app; do
      [[ -n "$app" && -d "/Applications/$app" ]] && { cask_skip="$cask_skip $c"; break; }
    done <<< "$names"
  done <<< "$(brew bundle list --file="$brewfile" --cask)"
  if $check_only; then
    open_tools="$( { brew bundle list --file="$brewfile" --formula | while read -r f; do
        [[ "$f" == "$skip" ]] && continue
        brew list --formula "$f" >/dev/null 2>&1 || echo "$f"; done
      brew bundle list --file="$brewfile" --cask | while read -r c; do
        [[ " $cask_skip " == *" $c "* ]] && continue
        brew list --cask "$c" >/dev/null 2>&1 || echo "$c"; done; } )"
    if [[ -z "$open_tools" ]]; then good "alle installiert"
    else while read -r f; do miss "$f"; done <<< "$open_tools"; fi
    outdated="$(brew outdated --formula --quiet $(brew bundle list --file="$brewfile" --formula | grep -vxF "${skip:-#}") 2>/dev/null || true)"
    [[ -n "$outdated" ]] && echo "  veraltet: $(tr '\n' ' ' <<< "$outdated")(kommt mit dem nächsten Update)"
  else
    # Installs what is missing and upgrades what is outdated; apps that update themselves are left to it.
    HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_BUNDLE_BREW_SKIP="$skip" HOMEBREW_BUNDLE_CASK_SKIP="${cask_skip# }" brew bundle --file="$brewfile"
    good "alle installiert und aktuell"
  fi
fi

# --- Node on the PATH ---
say "Node"
if $own_node; then
  good "Node $major im Terminal (eigene Installation bleibt unangetastet)"
elif [[ -n "$brew_bin" && -d "$(brew --prefix)/opt/node@$min_node/bin" ]]; then
  if $check_only && ! zsh -lic 'echo $PATH' </dev/null 2>/dev/null | tail -1 | tr ':' '\n' | grep -qxF "$(brew --prefix)/opt/node@$min_node/bin"; then
    miss "Node $min_node im PATH (der Setup-Befehl trägt ihn ein)"
  elif ! $check_only; then
    add_to_profile "export PATH=\"$(brew --prefix)/opt/node@$min_node/bin:\$PATH\""; good "Node $(node -v)"
  else
    good "Node $min_node aus Homebrew"
  fi
else
  miss "Node $min_node"
fi

# --- Claude Code ---
say "Claude Code"
claude_bin=""
[[ -x "$HOME/.local/bin/claude" ]] && claude_bin="$HOME/.local/bin/claude"
[[ -z "$claude_bin" ]] && claude_bin="$(command -v claude || true)"
if [[ -n "$claude_bin" ]]; then
  # Claude Code updates itself on start; the command line is rarely started, so update it here.
  if [[ $mode == update ]]; then "$claude_bin" update </dev/null >/dev/null 2>&1 || echo "  Update von Claude Code fehlgeschlagen, holt es beim nächsten Start nach."; fi
  good "installiert ($("$claude_bin" --version 2>/dev/null | awk '{print $1}'))"
elif $check_only; then
  miss "Claude Code"
else
  curl -fsSL https://claude.ai/install.sh | bash
fi
if [[ -d "$HOME/.local/bin" ]] && ! zsh -lic 'echo $PATH' </dev/null 2>/dev/null | tail -1 | tr ':' '\n' | grep -qxF "$HOME/.local/bin"; then
  if $check_only; then miss "~/.local/bin im PATH"
  else add_to_profile 'export PATH="$HOME/.local/bin:$PATH"'; good "~/.local/bin eingetragen"; fi
fi

# --- git identity ---
say "Git"
if [[ -n "$(git config --global user.name || true)" && -n "$(git config --global user.email || true)" ]]; then
  good "Name und E-Mail gesetzt"
elif ! $interactive; then
  miss "Name und E-Mail für Git (der Setup-Befehl ohne Option fragt danach)"
else
  read -r -p "  Dein Name für Git (z. B. Vorname Nachname): " git_name </dev/tty
  read -r -p "  Deine E-Mail bei GitHub: " git_email </dev/tty
  git config --global user.name "$git_name"
  git config --global user.email "$git_email"
  good "Name und E-Mail gesetzt"
fi

# --- GitHub login ---
say "GitHub"
if ! command -v gh >/dev/null 2>&1; then
  miss "GitHub CLI"
elif gh auth status >/dev/null 2>&1; then
  good "angemeldet"
elif ! $interactive; then
  miss "Anmeldung bei GitHub (der Setup-Befehl ohne Option meldet an)"
else
  echo "  Gleich öffnet sich der Browser. Code aus dem Terminal eingeben und bestätigen."
  gh auth login --hostname github.com --git-protocol https --web </dev/tty
  gh auth setup-git
  good "angemeldet"
fi

# --- Weekly update ---
say "Wöchentliches Update"
plist="$(cat <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$agent_label</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>$support/setup.sh</string>
    <string>--update</string>
  </array>
  <key>StartCalendarInterval</key>
  <dict><key>Weekday</key><integer>1</integer><key>Hour</key><integer>9</integer><key>Minute</key><integer>0</integer></dict>
  <key>EnvironmentVariables</key>
  <dict><key>PATH</key><string>/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string></dict>
  <key>StandardOutPath</key><string>$log_file</string>
  <key>StandardErrorPath</key><string>$log_file</string>
  <key>ProcessType</key><string>Background</string>
  <key>LowPriorityIO</key><true/>
</dict>
</plist>
EOF
)"
agent_loaded() { launchctl print "gui/$(id -u)/$agent_label" >/dev/null 2>&1; }
if $check_only; then
  if [[ -f "$agent_plist" ]] && agent_loaded; then good "eingerichtet (montags 9 Uhr, Protokoll in ~/Library/Logs/make-setup.log)"
  else miss "wöchentliches Update (der Setup-Befehl richtet es ein)"; fi
  if [[ -f "$support/state.json" ]]; then
    echo "  letzter Lauf: $(sed -nE 's/.*"lastRun": "([^"]+)".*/\1/p' "$support/state.json"), Ergebnis: $(sed -nE 's/.*"result": "([^"]+)".*/\1/p' "$support/state.json"), Setup-Version $(sed -nE 's/.*"setupVersion": ([0-9]+).*/\1/p' "$support/state.json") von $setup_version"
  fi
else
  mkdir -p "$(dirname "$agent_plist")" "$(dirname "$log_file")"
  if [[ ! -f "$agent_plist" ]] || [[ "$(cat "$agent_plist")" != "$plist" ]]; then
    printf '%s\n' "$plist" > "$agent_plist"
    [[ -n "${MAKE_SETUP_NO_AGENT:-}" ]] || { launchctl bootout "gui/$(id -u)/$agent_label" 2>/dev/null || true; }
  fi
  if [[ -z "${MAKE_SETUP_NO_AGENT:-}" ]] && ! agent_loaded; then launchctl bootstrap "gui/$(id -u)" "$agent_plist"; fi
  good "eingerichtet (montags 9 Uhr; verschlafene Termine holt der Mac beim Aufwachen nach)"
fi

say "Ergebnis"
if ! $check_only; then
  if [[ "$missing" -eq 0 ]]; then write_state ok; else write_state incomplete; fi
  touch "$support/.state-written"
fi
if [[ "$missing" -eq 0 ]]; then
  echo "  Alles da."
  [[ $mode == install ]] && echo "  Neues Terminalfenster öffnen, damit die Pfade gelten."
else
  echo "  $missing Punkt(e) offen."
  $check_only && echo "  Einrichten mit dem Setup-Befehl ohne Option."
  exit 1
fi
