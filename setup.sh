#!/bin/bash
# Sets up a Mac for AI Design Coding at Make Studio.
# Safe to run again: installed tools are kept or updated, nothing is removed.
#
#   bash setup.sh            install and set up
#   bash setup.sh --check    only report what is missing, change nothing
#   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/hello-make-studio/make-setup/main/setup.sh)"
#                            the same without a clone; the Brewfile is fetched from GitHub
#
# Steps: Homebrew, the tools in Brewfile, PATH for Node and Claude Code,
# Claude Code, git identity, GitHub login.
set -euo pipefail

raw_base="https://raw.githubusercontent.com/hello-make-studio/make-setup/main"
check_only=false
[[ "${1:-}" == "--check" ]] && check_only=true
min_node=22
profile="$HOME/.zprofile"
marker="# make-setup"
missing=0

say()  { printf '\n\033[1m%s\033[0m\n' "$*"; }
good() { printf '  ok      %s\n' "$*"; }
miss() { printf '  fehlt   %s\n' "$*"; missing=$((missing + 1)); }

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
# Brewfile next to the script, or from GitHub when the script runs without a clone.
script="${BASH_SOURCE[0]:-}"
if [[ -n "$script" && -f "$(dirname "$script")/Brewfile" ]]; then
  brewfile="$(cd "$(dirname "$script")" && pwd)/Brewfile"
else
  brewfile="$(mktemp -d)/Brewfile"
  curl -fsSL "$raw_base/Brewfile" -o "$brewfile" || { echo "Brewfile konnte nicht geladen werden."; exit 1; }
fi
if [[ "$(id -u)" -eq 0 ]]; then echo "Bitte ohne sudo ausführen."; exit 1; fi

# --- Homebrew ---
say "Homebrew"
brew_bin=""
for candidate in /opt/homebrew/bin/brew /usr/local/bin/brew; do
  [[ -x "$candidate" ]] && { brew_bin="$candidate"; break; }
done
if [[ -z "$brew_bin" ]]; then
  if $check_only; then
    miss "Homebrew"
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
  else
    HOMEBREW_BUNDLE_BREW_SKIP="$skip" HOMEBREW_BUNDLE_CASK_SKIP="${cask_skip# }" brew bundle --file="$brewfile"
    good "alle installiert"
  fi
fi

# --- Node on the PATH ---
say "Node"
if $own_node; then
  good "Node $major im Terminal (eigene Installation bleibt unangetastet)"
elif [[ -n "$brew_bin" && -d "$(brew --prefix)/opt/node@$min_node/bin" ]]; then
  if $check_only; then miss "Node $min_node im PATH (bash setup.sh trägt ihn ein)"
  else add_to_profile "export PATH=\"$(brew --prefix)/opt/node@$min_node/bin:\$PATH\""; good "Node $(node -v) eingetragen"; fi
else
  miss "Node $min_node"
fi

# --- Claude Code ---
say "Claude Code"
if [[ -x "$HOME/.local/bin/claude" ]] || command -v claude >/dev/null 2>&1; then
  good "installiert"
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
elif $check_only; then
  miss "Name und E-Mail für Git"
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
elif $check_only; then
  miss "Anmeldung bei GitHub (gh auth login)"
else
  echo "  Gleich öffnet sich der Browser. Code aus dem Terminal eingeben und bestätigen."
  gh auth login --hostname github.com --git-protocol https --web </dev/tty
  gh auth setup-git
  good "angemeldet"
fi

say "Ergebnis"
if [[ "$missing" -eq 0 ]]; then
  echo "  Alles da."
  $check_only || echo "  Neues Terminalfenster öffnen, damit die Pfade gelten."
else
  echo "  $missing Punkt(e) offen."
  $check_only && echo "  Einrichten mit: bash setup.sh"
  exit 1
fi
