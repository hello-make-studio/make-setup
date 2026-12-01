# make-setup

Richtet einen Mac für AI Design Coding bei Make Studio ein und hält ihn aktuell. Das Skript kann beliebig oft laufen: Was da ist, bleibt oder wird aktualisiert, entfernt wird nichts.

## Einrichten

Im Terminal:

```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/hello-make-studio/make-setup/main/setup.sh)"
```

Unterwegs fragt es nach dem Mac-Passwort (für Homebrew, beim Tippen erscheint nichts), nach Name und E-Mail für Git, falls noch nicht gesetzt, und öffnet den Browser für die Anmeldung bei GitHub. Danach ein neues Terminalfenster öffnen.

| Aufruf | Was passiert |
|---|---|
| ohne Option | einrichten, mit Rückfragen |
| `_ --update` | aktualisieren, ohne Rückfragen; kann auch Claude ausführen |
| `_ --check` | nur prüfen, nichts ändern |

Die Option kommt hinter den Befehl, z. B. `/bin/bash -c "$(curl -fsSL …/setup.sh)" _ --update`. Aus einem Klon: `bash setup.sh --update`.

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
| Wöchentliches Update | Hintergrundauftrag in macOS, siehe unten |

Wer schon Node 24 oder neuer über nvm, fnm o. Ä. nutzt, behält es; Homebrew installiert dann keinen zweiten Node. Pfade trägt das Skript in `~/.zprofile` ein, jeweils mit der Zeile `# make-setup` davor.

Nicht hier: der Browser für Playwright. Er gehört zur Playwright-Version des Projekts und kommt beim Projektstart mit `npx playwright install chromium`.

## Aktuell bleiben

Zwei Wege, die sich ergänzen:

- **Wöchentlich und still.** Das Setup richtet einen Hintergrundauftrag ein (`~/Library/LaunchAgents/studio.make.setup-update.plist`). Er läuft montags um 9 Uhr; war der Mac aus oder im Ruhezustand, holt er den Lauf beim Aufwachen nach. Er holt `setup.sh` und `Brewfile` von GitHub, aktualisiert die Werkzeuge aus dem `Brewfile` und Claude Code. Die Hauptversion von Node bleibt dabei fest (`node@24`). Apps, die sich selbst aktualisieren, lässt er in Ruhe. Protokoll: `~/Library/Logs/make-setup.log`.
- **Neuer Sollstand.** Ändert sich das `Brewfile` oder eine Anforderung, steigt `setup_version` in `setup.sh`. Das Plugin `make-design-coding` nennt in `scripts/machine.mjs` die Version, die es mindestens braucht. Weil das Plugin bei allen von selbst ankommt, meldet Claude zu Beginn einer Sitzung, wer zurückliegt, und bietet das Update an.

Jeder Lauf schreibt `~/Library/Application Support/make-setup/state.json` (Setup-Version, Zeitpunkt, Ergebnis). Daraus liest das Plugin; die Datei enthält nichts Persönliches. Dort liegt auch die Kopie von `setup.sh`, die der Hintergrundauftrag ausführt.

## Ändern

- Die Werkzeugliste steht nur im `Brewfile`.
- Bei jeder Änderung, die alle Rechner betrifft: `setup_version` in `setup.sh` erhöhen und in `make-plugins` den Wert `MIN_SETUP_VERSION` in `plugins/make-design-coding/scripts/machine.mjs` gleichziehen.
- Ändert sich die Hauptversion von Node, ändern sich gemeinsam: `Brewfile`, `min_node` in `setup.sh`, `MIN_NODE` in `machine.mjs` und die Deploy-Action der Vorlage.

Die Anleitung fürs Team steht im Make Wiki auf „AI Design Coding: So arbeiten wir mit dem Plugin make-design-coding“, Abschnitt „Installieren“.

Das Repository ist öffentlich. Hier kommt nichts hinein, das nicht öffentlich sein darf: keine Zugangsdaten, keine Namen von Kund·innen, keine internen Pfade.
