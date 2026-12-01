# make-setup

Richtet einen Mac für AI Design Coding bei Make Studio ein. Das Skript kann beliebig oft laufen: Was da ist, bleibt oder wird aktualisiert, entfernt wird nichts.

## Einrichten

Im Terminal:

```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/hello-make-studio/make-setup/main/setup.sh)"
```

Aus einem Klon geht dasselbe mit `bash setup.sh`.

Unterwegs fragt es nach dem Mac-Passwort (für Homebrew, beim Tippen erscheint nichts), nach Name und E-Mail für Git, falls noch nicht gesetzt, und öffnet den Browser für die Anmeldung bei GitHub. Danach ein neues Terminalfenster öffnen.

Nur prüfen, ohne etwas zu ändern:

```sh
bash setup.sh --check
```

## Was eingerichtet wird

| Werkzeug | Wofür |
|---|---|
| Homebrew | Grundlage, installiert auch die Xcode Command Line Tools mit Git |
| GitHub Desktop | Klonen, Committen, Pushen ohne Terminal; ein von Hand installiertes bleibt unangetastet |
| Grok Build (vormals Cursor) | Editor, in dem Claude Code als Erweiterung läuft; ein vorhandenes Cursor bleibt unangetastet |
| `gh` | Repositories anlegen, Secrets setzen, Deploys verfolgen |
| Node 24 | Vite, Prüfskript, Hooks des Plugins; dieselbe Hauptversion wie in der Deploy-Action |
| `ffmpeg`, `cwebp` | Videos und Bilder fürs Web aufbereiten |
| Claude Code | über den offiziellen Installer, `~/.local/bin` kommt in den PATH |
| Git-Identität, GitHub-Login | `git config --global`, `gh auth login` |

Wer schon Node 24 oder neuer über nvm, fnm o. Ä. nutzt, behält es; Homebrew installiert dann keinen zweiten Node. Pfade trägt das Skript in `~/.zprofile` ein, jeweils mit der Zeile `# make-setup` davor.

Nicht hier: der Browser für Playwright. Er gehört zur Playwright-Version des Projekts und kommt beim Projektstart mit `npx playwright install chromium`.

## Ändern

Die Werkzeugliste steht nur im `Brewfile`. Ändert sich die Node-Version, ändern sich `Brewfile`, `min_node` in `setup.sh` und die Deploy-Action der Vorlage in `make-plugins` gemeinsam.

Die Anleitung fürs Team steht im Make Wiki auf „AI Design Coding: So arbeiten wir mit dem Plugin make-design-coding“, Abschnitt „Installieren“. Das Plugin `make-design-coding` prüft vor dem Projektstart mit `scripts/check-machine.mjs`, ob alles da ist.

Das Repository ist öffentlich. Hier kommt nichts hinein, das nicht öffentlich sein darf: keine Zugangsdaten, keine Namen von Kund·innen, keine internen Pfade.
