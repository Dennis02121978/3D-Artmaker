# rf-terminal: System-Terminal in Mainsail

Fügt Mainsail links den Menüpunkt **System Terminal** hinzu. Die Seite zeigt links das 3D-Artmaker-Logo mit kurzer Anleitung und die Knöpfe „Zurück zu Mainsail“ und „Forum“, rechts in einem Rahmen das Terminal, in dem du alles machen kannst wie per SSH. „Neu verbinden“ startet eine neue Sitzung.

- **Menü (`rf-menu`):** Nach der automatischen Anmeldung startet `rf-autosu` `su -l -c /usr/lib/rf-terminal/rf-menu`, das Menü erscheint sofort. Taste plus Enter startet einen Punkt (Aktualisieren, Installer, ab 1.7.50 `r` = Drucker komplett neu einrichten mit `3DArtmaker-install --neu`, rf-multi, ab 1.7.50 `l` = weiteren Drucker komplett löschen mit `sudo rf-multi delete`, IP, Speicher, Dienste, Passwort, Neustart mit Rückfrage), `k` öffnet eine Login-Shell (zurück mit `exit`), `x` beendet die Sitzung. Punkte für nicht installierte Befehle fehlen. Nach einer Anmeldung von Hand startet `3dartmaker` oder `3DArtmaker` (Links in `/usr/bin`) das Menü. Bis 1.7.31 gab es stattdessen Befehlskarten links auf der Seite.
- **Anmeldung ohne Eingabe mit dem Standard-Zugang:** `rf-login` probiert zuerst `pi` / `raspberry` (Raspberry Pi) und `mks` / `makerbase` (MKS), jeweils nur, wenn es den Benutzer gibt. Passt einer, ist man sofort angemeldet. Nur wenn keiner passt (Passwort geändert), fragt das Terminal nach Benutzer und Passwort.
- **Farben:** ttyd bekommt das Dunkelblau der Seite (`-t theme=…`, Hintergrund und ANSI-Schwarz `#0b1226`). Dadurch passen auch die Dialoge des Installers dazu.

## Sicherheit

- Jede Sitzung beginnt mit der normalen Linux-Anmeldung über `su` und PAM, wie bei SSH. Ein falsches Passwort wird abgewiesen. Mit dem unveränderten Standard-Passwort meldet das Terminal selbst an, denn dieses Passwort kennt ohnehin jeder. Nach `passwd` fragt es wieder nach Benutzer und Passwort.
- Das Terminal (ttyd) lauscht nur auf `127.0.0.1:7683` und ist nur über nginx unter `/terminal/` erreichbar.
- Verbindungen von fremden Webseiten lehnt ttyd ab (`--check-origin`). Höchstens 4 Sitzungen gleichzeitig.
- Wer das Passwort kennt, hat vollen Zugriff, genau wie per SSH. Ändere deshalb das Standard-Passwort (`passwd`) und gib den Drucker **nicht** im Router für das Internet frei.

## Technik

- ttyd 1.7.7 von [tsl0922/ttyd](https://github.com/tsl0922/ttyd/releases/tag/1.7.7) (MIT-Lizenz), statisch gebaut für arm64, armhf und amd64. Debian 13 hat kein ttyd-Paket mehr. Die Prüfsummen stehen in `files/SHA256SUMS`, `build_deb.sh` prüft sie.
- Dienst `rf-terminal.service` läuft als `nobody`. Die Anmeldung macht `rf-login`: Es probiert zuerst den Standard-Zugang mit `rf-autosu` (startet `su -l` in einem eigenen Pseudo-Terminal, beantwortet die Passwortfrage und reicht danach Tastatur, Ausgabe und Fenstergröße durch; Code 3 = Passwort passt nicht). Sonst fragt es den Benutzer und startet `su -l`, das das Passwort über PAM prüft wie `login`. `root` ist gesperrt, nach `exit` kommt wieder die Anmeldung. `login` selbst geht nicht: Es trennt beim Start sein Terminal (vhangup), danach kämen weder Ausgabe noch Größenänderungen des Browserfensters an.
- Seite `/terminal/` (`/usr/share/rf-terminal/index.html` mit `logo.png` aus `skipr-bootlogo`), darin als iframe das Terminal unter `/terminal/tty/`.
- nginx: Block `# BEGIN rf-terminal … # END rf-terminal` in jeder Mainsail-Seite (`mainsail` und `mainsail-NAME` von rf-multi).
- Mainsail: Eintrag in `.theme/navi.json` jedes Druckers (`~/printer_data`, `~/printer_NAME_data`).
- Kein Eintrag im Update-Manager. Neue Versionen kommen per `.deb`.

Einen Drucker, den du **nach** rf-terminal mit `sudo rf-multi` einrichtest, bekommt Menüpunkt und nginx-Eintrag automatisch mit, weil rf-multi beides vom ersten Drucker übernimmt.

## Entfernen

```bash
sudo apt remove rf-terminal
```
