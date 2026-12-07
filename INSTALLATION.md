# Installationsanleitung für Einsteiger

Diese Anleitung führt dich Schritt für Schritt durch die Installation. Du brauchst keine Linux-Kenntnisse. Alle Befehle kannst du einfach kopieren und einfügen.

**Das dauert etwa 10 Minuten pro Paket.** Beim Firmware Updater kann es etwas länger dauern, weil dein Drucker dafür zusätzliche Programme herunterlädt.

## Am einfachsten: der 3D-Artmaker Installer

Der Installer prüft dein System, stellt dieselben Fragen wie der [Config Creator](https://3d-artmaker.de/config-creator.php), erzeugt daraus die Klipper-Config und installiert alles, was du auswählst. Das geht für das **Renkforce-Board (ATmega2560) mit Raspberry Pi** und für das **MKS SKIPR**. Marlin ist nicht dabei, die Firmware dafür gibt es fertig bei [Marlin-RFxxxx](https://github.com/Dennis02121978/Marlin-RFxxxx/releases/latest). [Verbinde dich mit dem Drucker](#3-mit-dem-drucker-verbinden) und gib ein:

```bash
cd ~
wget -q --show-progress -O 3dartmaker-install.sh https://github.com/Dennis02121978/3D-Artmaker/releases/download/v1.7.54/3dartmaker-install.sh
echo "cc082e623c72e42cf77e360cffb40923b3b5466b1d60bc7fc58ee01933bcbe2b  3dartmaker-install.sh" | sha256sum -c
bash 3dartmaker-install.sh
```

- Bedienung: Pfeiltasten zum Auswählen, **Leertaste** zum An- und Abwählen, **Enter** für Weiter. Vor jeder Änderung fragt der Installer nach.
- Ab 1.7.21 zeigt er Ladebalken beim Laden und Installieren und eine kurze Erklärung zu jedem Schritt. Beim Start steht oben „3D-Artmaker Installer · Version …“ (das Logo als Textgrafik gibt es ab 1.7.26 nicht mehr).
- Die Config erzeugt er mit **demselben Programmcode wie der Config Creator**: gleiche Fragen, gleiche Vorgaben, gleiche Dateien. Werte wie Maße oder Extruder-Schritte zeigt er als Liste. Einen Wert änderst du, indem du ihn auswählst und Enter drückst.
- **Eine vorhandene `printer.cfg` bleibt erhalten (ab 1.7.8).** Vorausgewählt ist „Vorhandene Config behalten, nur Fehlendes ergänzen“: Dazu kommen nur fehlende Teile wie der Z-Max-Endstop (`[rf_z_max]`). Ersetzt wird die Datei nur, wenn du „Config erzeugen“ oder „ZIP“ wählst **und** die Rückfrage ausdrücklich mit Ja beantwortest (Vorgabe Nein, auch mit `--ja`). Fehlt das RF-Display-Menü oder beim RF2000 / v2 die LED, setzt der Installer dafür die Abschnitte `[display]`, `[save_variables]` und `[led led]` neu. `3DArtmaker-upgrade` fügt für den Z-Max-Endstop nur Zeilen hinzu.
- Vorher sichert er den ganzen Config-Ordner nach `~/3dartmaker-backup/`. Ab 1.7.47 verschiebt er alle bisherigen `.cfg`-Dateien nach `~/3dartmaker-backup/config-DATUM_ZEIT/`, danach gibt es nur die neuen Dateien (es bleiben `*.conf`, `mainsail.cfg`, `timelapse.cfg`, `.theme` und `rf_variables.cfg`). Gespeicherte Kalibrierwerte (SAVE_CONFIG: PID, Bed Mesh, Z-Endstop) übernimmt er auf Wunsch in die neue `printer.cfg`. Deine Antworten merkt er sich als Vorgabe für das nächste Mal.
- Für den Generator braucht er quickjs (Debian 13: wird nur geladen, nicht installiert) oder Node.js (ältere Systeme: er fragt vor der Installation).
- Mit `bash 3dartmaker-install.sh --probe` siehst du nur, was er tun würde. Dabei wird nichts verändert.
- Danach gibt es den Befehl **`3DArtmaker-upgrade`**. Er holt neue Versionen aller installierten 3D-Artmaker-Pakete, prüft Klipper und das Betriebssystem und fragt vor jedem Schritt.
- **Befehl gelöscht? (ab 1.7.20)** Installer wie oben laden und prüfen, dann nur die Befehle wieder anlegen. Config und Pakete bleiben unverändert:
  ```bash
  bash 3dartmaker-install.sh befehle
  ```
  Auch `bash 3dartmaker-install.sh upgrade` legt fehlende Befehle wieder an und aktualisiert gleich alles.
- **RF2000 / RF2000 v2, Z-Max-Endstop (ab 1.7.7):** `3DArtmaker-upgrade` trägt den unteren Endschalter (`[rf_z_max]`, Pin PH1) in die Config ein, damit das Bett nie weiter als bis zum Schalter fährt. Dafür muss Klipper neu genug sein: erst in Mainsail **Firmware-Update → Update starten**, danach `3DArtmaker-upgrade` ausführen. Teste den Schalter danach mit `QUERY_ENDSTOPS`: frei `z_max:open`, von Hand gedrückt `z_max:TRIGGERED`. Mehr dazu unter [Z-Max-Endstop](#z-max-endstop-am-rf2000-und-rf2000-v2).
- Auf Wunsch spielt er das **Mainsail-Design** ein (Marineblau mit dem 3D-Artmaker Logo, siehe [Mainsail-Design](#mainsail-design)). Ab 1.7.9 bekommen es bei mehreren Druckern **alle** Instanzen, `3DArtmaker-upgrade` hält es aktuell.
- Protokoll: `~/3dartmaker-install.log`. Sicherungen der Config: `~/3dartmaker-backup/`.

Was der Installer macht:

| Auswahl | Was passiert |
|---|---|
| Renkforce-Board (ATmega2560) | Klipper auf den RF-Fork umstellen (mit Sicherung), Pakete `rf-update`, `rf-terminal`, `rf-bootlogo`, `rf-multi` nach Wahl. Config erzeugen wie im Config Creator (`printer.cfg`, `macros.cfg`, `z_tasten.cfg`, je nach Auswahl `offset_test.cfg`, `rf_led.cfg`, `rf_display.cfg`), aus einer ZIP des Config Creators oder unverändert. Bei mehreren Druckern (rf-multi) wählst du den Drucker. |
| MKS SKIPR | Pakete `skipr-update`, `rf-terminal`, `skipr-filament`, `skipr-bootlogo` nach Wahl. Config erzeugen wie im Config Creator (`printer.cfg`, `macros.cfg`, `gcode_ignore.cfg`, mit LED `led_progress.cfg`, beim 2in1-Hotend `2in1_hotend.cfg` und `adaptives_mesh.cfg`), aus einer ZIP oder unverändert. |
| fehlt Klipper, Moonraker oder Mainsail | Er bietet an, [KIAUH](https://github.com/dw-0/kiauh) zu laden und zu starten |

Möchtest du lieber jedes Paket einzeln installieren, geht das wie unten beschrieben.

## Inhalt

1. [Welches Paket brauche ich?](#1-welches-paket-brauche-ich)
2. [Das brauchst du vorher](#2-das-brauchst-du-vorher)
3. [Mit dem Drucker verbinden](#3-mit-dem-drucker-verbinden)
4. [Paket installieren](#4-paket-installieren)
   - [2in1-Config für Klipper](#2in1-config-für-klipper)
   - [3D-Artmaker 2in1 Hotend](#3d-artmaker-2in1-hotend)
   - [3D-Artmaker Firmware Updater](#3d-artmaker-firmware-updater)
   - [3D-Artmaker Firmware Updater ATmega](#3d-artmaker-firmware-updater-atmega)
   - [Mehrere Drucker an einem Raspberry Pi](#mehrere-drucker-an-einem-raspberry-pi)
   - [3D-Artmaker BootScreen](#3d-artmaker-bootscreen)
   - [3D-Artmaker BootScreen Pi](#3d-artmaker-bootscreen-pi)
   - [System Terminal](#system-terminal)
   - [Mainsail-Design](#mainsail-design)
- [Z-Max-Endstop am RF2000 und RF2000 v2](#z-max-endstop-am-rf2000-und-rf2000-v2)
5. [Updates installieren](#5-updates-installieren)
6. [Wenn etwas nicht klappt](#6-wenn-etwas-nicht-klappt)
7. [Paket wieder entfernen](#7-paket-wieder-entfernen)
8. [Häufige Fragen](#8-häufige-fragen)

## 1. Welches Paket brauche ich?

Du kannst dir aussuchen, was du haben möchtest. Jedes Paket funktioniert allein, du musst also nicht alle installieren.

| Paket | Was es macht | Passt für dich, wenn … |
|---|---|---|
| **3D-Artmaker 2in1 Hotend** | Zeigt in Mainsail die beiden Extruder, die Filamentschalter und das Hotend live an. Mit Knöpfen startest du das Laden des Filaments. | du zwei Extruder an einem 2in1-Hotend hast und deine Klipper-Config [die nötigen Einträge](#3d-artmaker-2in1-hotend) enthält. |
| **3D-Artmaker Firmware Updater** | Aktualisiert die Klipper-Firmware deines Boards per Knopfdruck in Mainsail. | du ein MKS-SKIPR-Board mit Micro-SD im MCU-Slot hast. |
| **3D-Artmaker Firmware Updater ATmega** | Aktualisiert die Klipper-Firmware deines ATmega-Boards per Knopfdruck in Mainsail. | dein Board einen ATmega2560 mit 16 MHz hat und mit 250000 Baud läuft, zum Beispiel beim RF1000 oder RF2000. |
| **3D-Artmaker BootScreen** | Zeigt beim Einschalten das 3D-Artmaker-Logo auf dem Display. | du Armbian, KlipperScreen und ein 480x320-Display mit dem Treiber `fb_st7796` hast. |
| **3D-Artmaker BootScreen Pi** | Zeigt beim Einschalten das 3D-Artmaker-Logo auf dem Display. | du einen Raspberry Pi mit KlipperScreen und einem funktionierenden 480x320-SPI-Display hast, zum Beispiel einem 3,5-Zoll-RPi-LCD. |
| **System Terminal** | Fügt Mainsail den Menüpunkt **System Terminal** hinzu: ein Terminal im Browser wie per SSH, mit Anmeldung wie per SSH. Mit dem Standard-Zugang (`pi` / `raspberry`, beim MKS `mks` / `makerbase`) bist du ab 1.7.24 ohne Eingabe angemeldet, sonst fragt es nach Benutzer und Passwort. | du ohne PowerShell oder Terminal-Programm Befehle auf dem Drucker eingeben willst. |
| **Mehrere Drucker (rf-multi)** | Betreibt bis zu 4 Drucker an einem Raspberry Pi, jeden mit eigenem Mainsail und mit Druckerauswahl in KlipperScreen. | du weitere RF-Drucker per USB an denselben Raspberry Pi anschließen willst. |

Für das 2in1-Hotend gibt es außerdem eine fertige [Klipper-Config](#2in1-config-für-klipper) mit den Makros für Werkzeugwechsel, Druckstart und Laden. Sie ist für den RF2000 mit 2in1-Umbau gemacht. Hast du schon eine passende Config, brauchst du sie nicht.

> [!CAUTION]
> Den **Firmware Updater** nur auf dem **MKS-SKIPR-Board** verwenden. Die Update-Seite prüft den Prozessor des Boards und sperrt das Update bei anderen Prozessoren. Installiere das Paket trotzdem nicht auf anderen Druckern.

## 2. Das brauchst du vorher

- [ ] Dein Drucker ist **eingeschaltet** und mit dem **Internet** verbunden.
- [ ] Dein Computer ist im **selben Netzwerk** wie der Drucker.
- [ ] Du nutzt **Klipper** und **Mainsail**.
- [ ] Es läuft gerade **kein Druck**.
- [ ] Du hast deine Einstellungen gesichert: Öffne in Mainsail links **Maschine** und lade zumindest die `printer.cfg` und die `moonraker.conf` herunter.

### Die IP-Adresse deines Druckers finden

Die IP-Adresse ist die „Hausnummer“ deines Druckers im Netzwerk. Öffne Mainsail im Browser und schau in die Adresszeile ganz oben. Dort steht zum Beispiel:

```text
http://192.168.1.50
```

Dann ist **192.168.1.50** deine IP-Adresse. Merke sie dir, du brauchst sie gleich.

> [!NOTE]
> Steht dort ein Name statt einer Zahl, zum Beispiel `mkspi.local`, kannst du diesen Namen genauso verwenden.

## 3. Mit dem Drucker verbinden

Die Befehle gibst du in einem Terminal ein. Das ist ein Fenster, in dem du deinem Computer oder Drucker Befehle als Text gibst.

### Terminal öffnen

| Dein Computer | So geht es |
|---|---|
| **Windows** | Windows-Taste drücken, `PowerShell` eingeben und mit Enter öffnen. |
| **Mac** | Cmd + Leertaste drücken, `Terminal` eingeben und mit Enter öffnen. |
| **Linux** | Das Programm **Terminal** öffnen. |

### Befehle einfügen

Auf GitHub erscheint rechts oben an jedem Befehlsblock ein kleines Kopier-Symbol, wenn du mit der Maus darüberfährst. Klicke darauf und füge den Befehl dann im Terminal ein:

| Dein Computer | Einfügen im Terminal |
|---|---|
| **Windows** | Rechtsklick ins Fenster |
| **Mac** | Cmd + V |
| **Linux** | Strg + Umschalt + V |

Drücke danach **Enter**, damit der Befehl startet.

### Verbindung herstellen

Gib diesen Befehl ein und **ersetze die Beispiel-IP durch deine eigene**:

```bash
ssh mks@192.168.1.50
```

Jetzt passiert Folgendes:

1. Bei der ersten Verbindung fragt das Terminal etwas mit `yes/no`. Tippe `yes` aus und drücke Enter.
2. Dann fragt es nach dem Passwort. Bei MKS-Boards ist es oft `makerbase`.
3. Tippe das Passwort ein und drücke Enter.

> [!IMPORTANT]
> Beim Tippen des Passworts siehst du **gar nichts**, auch keine Sternchen. Das ist normal, dein Tippen kommt trotzdem an.

**Geklappt?** Vorne in der Zeile steht jetzt so etwas wie `mks@mkspi:~$`. Alle weiteren Befehle laufen jetzt auf deinem Drucker und nicht auf deinem Computer.

## 4. Paket installieren

Wähle unten dein Paket aus und führe die Blöcke **der Reihe nach** aus. Warte jeweils, bis wieder die Zeile mit `mks@…:~$` erscheint.

Möchtest du mehrere Pakete haben, gehst du die Abschnitte einfach nacheinander durch. Die Verbindung aus Schritt 3 kann dabei offen bleiben.

---

### 2in1-Config für Klipper

Diese Datei bringt alles mit, was das 2in1-Hotend in Klipper braucht: Werkzeugwechsel, `PRINT_START`, `PRINT_END`, die Filamentschalter und `EXTRUDER_LADEN`.

> [!WARNING]
> Die Config ist für einen **RF2000 mit MKS-SKIPR-Board und 2in1-Umbau** gemacht und dort gemessen. Auf einem anderen Drucker können falsche Werte zu Filamentstau oder einer Kollision führen. Prüfe deshalb die folgende Liste, bevor du die Datei aktivierst.

**1. Das muss schon in deiner `printer.cfg` stehen:**

```ini
[extruder]
max_extrude_only_distance: 150.0

[extruder_stepper extruder1]
extruder:
```

Unter `[extruder_stepper extruder1]` kommen noch die Pins deines zweiten Extruders. Wichtig ist, dass hinter `extruder:` nichts steht. Außerdem muss deine `printer.cfg` die Zeile `[include mainsail.cfg]` enthalten, weil die Config die Pause und Meldungen von dort nutzt.

**2. Passe diese Werte in `2in1_hotend.cfg` an, falls dein Drucker abweicht:**

| Eintrag | Wert in der Datei | Bedeutung |
|---|---|---|
| `pin:` bei den beiden `gcode_button` | `PE15` und `PD9` | Anschlüsse der Filamentschalter |
| `variable_prime_dist`, `variable_load_dist` | `65` | Strecke vom Schalter bis zum Hotend in mm. **Miss sie an deinem Drucker nach.** |
| `variable_park_dist` | `70` | Parkposition: 5 mm hinter dem Schalter |
| `variable_purge_y` | `-25` | Geht nur, wenn deine Y-Achse `position_min: -25` hat |
| `G1 X0 Y200` in `PRINT_END` | | Position am Druckende, muss auf deinem Bett erreichbar sein |
| `SET_LED LED=Led …` in `PRINT_END` | | Braucht `[neopixel Led]`. Ohne diese LED löschst du die Zeile. |

**3. Prüfe, ob etwas doppelt vorkommt.** Entferne aus deinen anderen Config-Dateien:

- einen `filament_switch_sensor`, der dieselben Pins nutzt
- eigene Makros mit diesen Namen: `PRINT_START`, `PRINT_END`, `T0`, `T1`, `EXTRUDER_LADEN`

**4. Datei auf den Drucker laden.** Sie kommt in den Ordner `3D-Artmaker-RF` im Config-Ordner, wie alle Dateien von 3D-Artmaker. Gibt es dort schon eine Datei mit diesem Namen, wird sie vorher als `.bak` gesichert:

```bash
mkdir -p ~/printer_data/config/3D-Artmaker-RF
cd ~/printer_data/config/3D-Artmaker-RF
[ -f 2in1_hotend.cfg ] && cp 2in1_hotend.cfg 2in1_hotend.cfg.bak
wget -O 2in1_hotend.cfg https://raw.githubusercontent.com/Dennis02121978/3D-Artmaker/daed2b385afee31a7bedb5aa57c71a7baa1e25c3/config/2in1_hotend.cfg
cd ~
```

**5. Datei prüfen:**

```bash
echo "d81b733856940bb97470061e5e34f7f0d9aae584a6dbf8814744c70239a6e675  printer_data/config/3D-Artmaker-RF/2in1_hotend.cfg" | sha256sum -c
```

Am Ende der Ausgabe muss `OK` stehen. Änderst du die Datei später, passt die Prüfsumme natürlich nicht mehr.

**6. Config aktivieren:**

1. Öffne in Mainsail links **Maschine**.
2. Öffne unter **Konfigurationsdateien** die Datei `printer.cfg`.
3. Füge bei den anderen `[include …]`-Zeilen diese Zeile hinzu:

   ```ini
   [include 3D-Artmaker-RF/2in1_hotend.cfg]
   ```

4. Klicke oben auf **Speichern & Neustart**.

**Geklappt?** Klipper startet ohne Fehlermeldung neu. Meldet Klipper einen Fehler, lies zuerst den Text. Schau dazu in die [Fehlertabelle](#bei-der-2in1-config). Um alles rückgängig zu machen, löschst du die Zeile wieder und klickst noch einmal auf **Speichern & Neustart**.

**7. Slicer einstellen.** Trage in OrcaSlicer beim Drucker unter **Maschinen-G-Code** ein:

Start-G-Code:

```text
PRINT_START EXTRUDER_TEMP=[nozzle_temperature_initial_layer] BED_TEMP=[bed_temperature_initial_layer_single] PRINT_MIN={first_layer_print_min[0]},{first_layer_print_min[1]} PRINT_MAX={first_layer_print_max[0]},{first_layer_print_max[1]} INITIAL_TOOL=[initial_tool] USED_T0={is_extruder_used[0]} USED_T1={is_extruder_used[1]}
```

End-G-Code:

```text
PRINT_END
```

> [!NOTE]
> `PRINT_MIN` und `PRINT_MAX` sind für ein adaptives Bettnetz gedacht, das ein eigenes `BED_MESH_CALIBRATE`-Makro braucht. Hast du keines, lass diese beiden Angaben weg. Dann wird das normale Bettnetz gemessen.

**8. Vorsichtig testen:**

1. Lege beide Filamente ein. Die Düse muss frei über dem Bett stehen.
2. Halte den **Not-Halt** in Mainsail bereit.
3. Gib in der Mainsail-Konsole `EXTRUDER_LADEN` ein. Der Drucker heizt selbst auf mindestens 190 °C und lädt dann beide Filamente.
4. Dreht das Filament durch oder staut es sich, drücke den Not-Halt und prüfe die Strecken aus Schritt 2.

> [!IMPORTANT]
> Bleib beim ersten Druck mit Werkzeugwechsel am Drucker und beobachte die Wechsel.

---

### 3D-Artmaker 2in1 Hotend

**Prüfe zuerst deine Klipper-Config.** Die Seite ändert sie nicht, deshalb müssen diese Einträge schon vorhanden sein. Mit der [2in1-Config](#2in1-config-für-klipper) sind sie es bereits:

```ini
[gcode_button filament_sensor_left]
[gcode_button filament_sensor_right]
[gcode_macro _TOOL_STATE]
[gcode_macro EXTRUDER_LADEN]
```

- `_TOOL_STATE` muss die Variablen `active_tool`, `prime_dist` und `park_dist` enthalten.
- `EXTRUDER_LADEN` muss den Parameter `TOOL` kennen, sonst funktionieren die Knöpfe **Nur T0 laden** und **Nur T1 laden** nicht.

**1. Paket herunterladen:**

```bash
cd ~
wget https://github.com/Dennis02121978/3D-Artmaker/releases/download/v1.7.54/skipr-filament_1.7.54_all.deb
```

**2. Datei prüfen:**

```bash
echo "c9932f6f989bd8844a4fb8188acaba1ca2e917617a124cc1a1d0169dc68ec098  skipr-filament_1.7.54_all.deb" | sha256sum -c
```

Am Ende der Ausgabe muss `OK` stehen. Steht dort etwas anderes, installiere nicht weiter.

**3. Installieren:**

```bash
sudo apt update
sudo apt install ./skipr-filament_1.7.54_all.deb
```

Wird nach einem Passwort gefragt, gib es noch einmal ein. Kommt eine Frage mit `J/n` oder `Y/n`, drücke `J` oder `Y` und dann Enter.

**Geklappt?** Am Ende steht `Filament-Anzeige ist installiert`. Mainsail verliert dabei kurz die Verbindung, das ist normal.

**4. Seite öffnen:** Lade Mainsail mit **F5** neu. Links erscheint der Menüpunkt **Filament 2in1**.

> [!WARNING]
> Das Laden startet **sofort nach dem Klick**, ohne Rückfrage. Die Düse muss frei über dem Bett stehen, weil Material austreten kann. Zum Stoppen benutzt du den **Not-Halt** in Mainsail.

---

### 3D-Artmaker Firmware Updater

**1. Paket herunterladen:**

```bash
cd ~
wget https://github.com/Dennis02121978/3D-Artmaker/releases/download/v1.7.54/skipr-update_1.7.54_all.deb
```

**2. Datei prüfen:**

```bash
echo "3a099260190e5164df3b774c44c6ad9d4e673475d836a2c7739de0f6bd51a6a1  skipr-update_1.7.54_all.deb" | sha256sum -c
```

Am Ende der Ausgabe muss `OK` stehen. Steht dort etwas anderes, installiere nicht weiter.

**3. Installieren:**

```bash
sudo apt update
sudo apt install ./skipr-update_1.7.54_all.deb
```

Wird nach einem Passwort gefragt, gib es noch einmal ein. Kommt eine Frage mit `J/n` oder `Y/n`, drücke `J` oder `Y` und dann Enter. Das kann ein paar Minuten dauern.

**Geklappt?** Am Ende steht `Firmware-Update ist installiert`. Mainsail verliert dabei kurz die Verbindung, das ist normal.

**4. Firmware aktualisieren:**

1. Lade Mainsail mit **F5** neu.
2. Klicke links auf **Firmware-Update**. Fehlt der Punkt, öffne direkt `http://192.168.1.50/update/` mit deiner eigenen IP.
3. Klicke auf **Update starten** und dann auf **Ja, jetzt starten**.
4. Warte, bis der Drucker neu gestartet hat und **Update erfolgreich** erscheint.

> [!CAUTION]
> **Schalte den Drucker während des Firmware-Updates nicht aus!** Das Browserfenster darfst du schließen, das Update läuft trotzdem weiter. Mainsail ist zwischendurch nicht erreichbar, das ist normal.

---

### 3D-Artmaker Firmware Updater ATmega

Dieses Paket gehört zu Boards mit **ATmega2560**. Pro Drucker kannst du nur einen der beiden Firmware Updater installieren.

> [!IMPORTANT]
> Der Knopf holt den neuesten Stand des Repos, aus dem dein `~/klipper` stammt, und schreibt ihn auf das Board. Der Update-Stand hängt also von diesem Repo ab. Dein Klipper-Ordner darf keine eigenen Änderungen enthalten.

**1. Paket herunterladen:**

```bash
cd ~
wget https://github.com/Dennis02121978/3D-Artmaker/releases/download/v1.7.54/rf-update_1.7.54_all.deb
```

**2. Datei prüfen:**

```bash
echo "27ed197399f3fd0d68991296e093324c7b590d254fea45c1e905115f64eddc20  rf-update_1.7.54_all.deb" | sha256sum -c
```

Am Ende der Ausgabe muss `OK` stehen. Steht dort etwas anderes, installiere nicht weiter.

**3. Installieren:**

```bash
sudo apt update
sudo apt install ./rf-update_1.7.54_all.deb
```

Wird nach einem Passwort gefragt, gib es noch einmal ein. Kommt eine Frage mit `J/n` oder `Y/n`, drücke `J` oder `Y` und dann Enter.

**Geklappt?** Am Ende steht `Firmware-Update ist installiert`. Mainsail verliert dabei kurz die Verbindung, das ist normal.

**4. Firmware aktualisieren:**

1. Lade Mainsail mit **F5** neu.
2. Klicke links auf **Firmware-Update**.
3. Hängen mehrere Drucker am Raspberry Pi, tippe den Drucker an, den du aktualisieren willst. Auf seinem Display blinkt dann 30 Sekunden ein Rahmen mit **FIRMWARE-UPDATE – DIESER DRUCKER**, dazu blinkt die LED rot. Der RF1000 hat keine LED, dort zeigt nur das Display die Meldung. So siehst du, welcher es ist. Ist schon ein Drucker gewählt (zum Beispiel nach einem Update), blinkt er gleich beim Öffnen der Seite. Sind alle Drucker aktuell, steht dort **Alle Drucker sind auf dem neuesten Stand**.
4. Klicke auf **Update starten** und dann auf **Ja, jetzt starten**. Während des Updates steht **UPDATE LAEUFT – NICHT AUSSCHALTEN** auf dem Display und die LED leuchtet rot. Beim Schreiben der Firmware sind beide kurz aus, weil das Board neu startet.
5. Warte, bis **Update erfolgreich** erscheint. Bei mehreren Druckern bleibt die Auswahl darunter stehen, du kannst gleich den nächsten Drucker aktualisieren. Auch ein Drucker, der schon die aktuelle Firmware hat, lässt sich mit **Firmware neu aufspielen** noch einmal flashen. Das Display zeigt dann kurz **ERFOLGREICH**, die LED leuchtet 5 Sekunden grün. Das dauert meist nur wenige Minuten. Der Raspberry Pi startet dabei nicht neu.
6. Bei zwei Druckern: Zeigt die Seite danach an, dass auch der andere Drucker die neue Firmware braucht, aktualisiere ihn gleich mit. Beide nutzen dasselbe Klipper.

Ab v1.5.6 stellt das Paket außerdem die USB-Wandler (FTDI) der Drucker auf 1 ms Wartezeit. Klipper reagiert dadurch schneller, und die SD-Karte im Drucker lässt sich etwa dreimal so schnell lesen.

Die Display-Meldung braucht die `rf_display.cfg` (RF1000: `rf_display_rf1000.cfg`) ab v1.6.2, die LED-Signale die `rf_led.cfg` ab v1.5.0. Ohne sie schaltet die Seite die LED nur ein und aus. Läuft auf einem Drucker noch die Repetier-Firmware, gibt es weder Meldung noch LED-Signal. Das Update schreibt die Klipper-Firmware trotzdem.

> [!CAUTION]
> **Schalte den Drucker während des Firmware-Updates nicht aus!** Bricht das Schreiben trotzdem ab, schalte den Drucker aus und wieder ein und starte das Update erneut.

#### Hotends ausrichten in Z (jeder Dual mit zwei Hotends, ab 1.7.15)

Das Paket bringt außerdem die Seite **Hotends ausrichten** mit. Sie steht links in Mainsail bei jedem Drucker mit zwei Hotends (`[extruder1]`), auch bei mehreren Druckern an einem Pi. Die Seite erkennt das Modell am Y-Fahrweg und zeigt das passende Foto. Bei jedem Dual (**RF1000, RF2000, RF2000 v2**) führt sie Schritt für Schritt durch das Ausrichten der beiden Düsen in Z:

1. **Vorbereiten:** Homen, Bett auf Z 10, beide Düsen in die Bettmitte, Bett auf **65 °C** und **beide** Hotends auf **220 °C** heizen (änderbar). Das Bettnetz ist dabei aus.
2. **Durchheizen:** Sind alle Temperaturen erreicht, läuft eine Wartezeit von **2 Minuten**.
3. **Absenken:** Das Bett in kleinen Schritten (1 / 0,1 / 0,05 / 0,01 mm) an die Düsen fahren, bis die tiefere Düse das Bett gerade berührt. Die Seite zeigt dazu live die Kraft der Wägezelle (DMS).
4. **Ausrichten:** Die Klemmschraube des anderen Hotends lösen, es rutscht auf das Bett wie das erste. Beide Düsen liegen auf, dann wieder festziehen. Beide Hotends sind dabei heiß.
5. **Fertig:** Bett absenken, Heizungen aus, danach `bed_calibrate` (Z-Bezugspunkt und Bettnetz) und bei Bedarf `OFFSET_TEST` für den X/Y-Versatz.

Der Knopf **Abbrechen** schaltet jederzeit alle Heizungen aus und fährt das Bett 10 mm weg.

Bei mehreren Druckern an einem Pi trägt der Menüpunkt den Web-Port des Druckers (zum Beispiel `/hotend/?web=81`). Hast du in Mainsail über **Drucker** auf einen anderen Drucker umgeschaltet, wechselt die Seite deshalb selbst zu dessen Port und steuert immer den richtigen Drucker.

Fehlt der Menüpunkt (zum Beispiel weil der Drucker erst später auf zwei Hotends umgebaut wurde), starte `3DArtmaker-upgrade`. Es trägt ihn bei jedem Drucker mit zwei Hotends nach, egal ob ein Drucker oder mehrere am Pi.

---

### Mehrere Drucker an einem Raspberry Pi

Mit dem Paket **rf-multi** laufen bis zu 4 Drucker an einem Raspberry Pi. Jeder Drucker bekommt eigenes Klipper, eigenes Moonraker und ein eigenes Mainsail. Der erste Drucker bleibt, wie er ist.

> [!IMPORTANT]
> Der erste Drucker muss schon laufen (Klipper, Moonraker, Mainsail), zum Beispiel mit dem Image für den RF2000 v2. Der zweite Drucker wird per USB angeschlossen und eingeschaltet, bevor du anfängst.

**1. Paket herunterladen:**

```bash
cd ~
wget https://github.com/Dennis02121978/3D-Artmaker/releases/download/v1.7.54/rf-multi_1.7.54_all.deb
```

**2. Datei prüfen:**

```bash
echo "53a8a48b0e86719536da56dcbf45ef68781dca411b6ce559137f1328d3c0e9ff  rf-multi_1.7.54_all.deb" | sha256sum -c
```

Am Ende der Ausgabe muss `OK` stehen.

**3. Installieren:**

```bash
sudo apt install ./rf-multi_1.7.54_all.deb
```

**4. Weiteren Drucker einrichten:**

```bash
sudo rf-multi
```

Der Assistent fragt nacheinander:

1. **Anschluss:** Es erscheinen nur Anschlüsse, die noch keinem Drucker gehören. Hängt nur der neue Drucker zusätzlich am Pi, gibt es genau einen. Drücke Enter.
2. **Config-Vorlage:** `RF2000 v2 Dual Extruder, Filament 1,75 mm` oder `RF2000 Dual Extruder, Filament 3 mm`. Zahl eingeben und Enter.
3. **Name:** zum Beispiel `RF2000`. Nur Buchstaben, Ziffern, `-` und `_`, keine Leerzeichen.
4. **Jetzt einrichten?** Enter.

**Geklappt?** Am Ende steht `Fertig. Der Drucker RF2000 ist eingerichtet` mit der Adresse des neuen Mainsail.

**5. Drucker benutzen:**

- **Mainsail:** Den ersten Drucker erreichst du wie bisher unter `http://<IP>`, den zweiten unter `http://<IP>:81`, den dritten unter `:82` und den vierten unter `:83`. Außerdem steht in jedem Mainsail links ganz oben der Menüpunkt **Drucker**. Dort siehst du beide Drucker und wechselst mit einem Klick.
- **KlipperScreen:** Beim Start erscheint eine Auswahl der Drucker. Später wechselst du über das Drucker-Symbol in der Leiste am linken Rand.
- **Firmware-Update:** Der Menüpunkt **Firmware-Update** zeigt beide Drucker zur Auswahl (siehe oben).

> [!WARNING]
> Prüfe die Config des neuen Druckers vor dem ersten Druck: Endstops, Fahrwege, Temperaturen, PID und Bettnetz. Die Config für den RF2000 Dual mit 3 mm läuft an einem echten RF2000, und es wurde damit schon gedruckt. Jeder Drucker ist etwas anders. Was zu prüfen ist, steht in der README im Config-Ordner.

Für den dritten und vierten Drucker wiederholst du Schritt 4. Ein Raspberry Pi 3 schafft zwei Drucker gut. Sollen drei oder vier gleichzeitig drucken, nimm einen Raspberry Pi 4 oder 5.

**Eigene Config aus dem Config Creator:** Stelle im Creator auf der ersten Seite ein, wie viele Drucker am Raspberry Pi hängen. Jeder Drucker hat eigene Einstellungen (Modell, Single oder Dual, Filament, Anschluss …), oben wechselst du per Leiste zwischen ihnen. Verwende dieselben Namen wie in `sudo rf-multi`. Mit **Alle Drucker als ZIP** lädst du alles auf einmal, mit einem Ordner pro Drucker. Lade die erzeugten Dateien dann im Mainsail dieses Druckers (zum Beispiel `http://<IP>:81`) unter **Maschine** hoch und klicke auf **Speichern & Neustart**.

Einen Drucker wieder entfernen: `sudo rf-multi remove RF2000`. Der Ordner mit Config und G-Codes bleibt dabei erhalten.

---

### 3D-Artmaker BootScreen

**1. Paket herunterladen:**

```bash
cd ~
wget https://github.com/Dennis02121978/3D-Artmaker/releases/download/v1.7.54/skipr-bootlogo_1.7.54_all.deb
```

**2. Datei prüfen:**

```bash
echo "4d21854e8dc0764b0dd09fc1ed8a68edf38ccbad16452809a8edfc691708f074  skipr-bootlogo_1.7.54_all.deb" | sha256sum -c
```

Am Ende der Ausgabe muss `OK` stehen. Steht dort etwas anderes, installiere nicht weiter.

**3. Installieren:**

```bash
sudo apt update
sudo apt install ./skipr-bootlogo_1.7.54_all.deb
```

Wird nach einem Passwort gefragt, gib es noch einmal ein. Kommt eine Frage mit `J/n` oder `Y/n`, drücke `J` oder `Y` und dann Enter.

**Geklappt?** Am Ende steht `Logo ist installiert`. Mainsail verliert dabei kurz die Verbindung, das ist normal.

**4. Drucker neu starten:**

```bash
sudo reboot
```

Das Logo erscheint jetzt beim Start, bis KlipperScreen geladen ist. Dabei wird es kurz animiert: Die Linie läuft einmal durch die 3D, danach wird der Schwung unter „Artmaker“ gezeichnet. Die Animation dauert etwa zwei Sekunden, danach bleibt das Logo stehen. Ein eigenes Logo im Ordner `skipr-bootlogo` wird ohne Animation angezeigt. Die Verbindung im Terminal bricht beim Neustart ab, das Fenster kannst du schließen.

---

### 3D-Artmaker BootScreen Pi

Dieses Paket ist für den Raspberry Pi. Das Display muss schon funktionieren, das Paket richtet es nicht ein.

**1. Paket herunterladen:**

```bash
cd ~
wget https://github.com/Dennis02121978/3D-Artmaker/releases/download/v1.7.54/rf-bootlogo_1.7.54_all.deb
```

**2. Datei prüfen:**

```bash
echo "0c70796f9c05626cf67a7cc6874b95d7d4faa1d9726fcdbb498bb4ad748feedb  rf-bootlogo_1.7.54_all.deb" | sha256sum -c
```

Am Ende der Ausgabe muss `OK` stehen. Steht dort etwas anderes, installiere nicht weiter.

**3. Installieren:**

```bash
sudo apt update
sudo apt install ./rf-bootlogo_1.7.54_all.deb
```

Wird nach einem Passwort gefragt, gib es noch einmal ein. Kommt eine Frage mit `J/n` oder `Y/n`, drücke `J` oder `Y` und dann Enter. Dein Drucker lädt dabei ImageMagick nach, das dauert einen Moment.

**Geklappt?** Am Ende steht `Logo ist installiert`. Mainsail verliert dabei kurz die Verbindung, das ist normal.

**4. Drucker neu starten:**

```bash
sudo reboot
```

Die Verbindung im Terminal bricht dabei ab, das Fenster kannst du schließen.

**So sieht der Start danach aus** (gemessen auf einem Raspberry Pi 3):

1. Das Display bleibt etwa 13 Sekunden weiß, bis der Treiber geladen ist. Das lässt sich mit diesem Paket nicht ändern.
2. Das Logo erscheint und wird kurz animiert: Die Linie läuft einmal durch die 3D, danach wird der Schwung unter „Artmaker“ gezeichnet (etwa zwei Sekunden). Danach bleibt das Logo stehen. Ein eigenes Logo im Ordner `rf-bootlogo` wird ohne Animation angezeigt.
3. Kurz bevor KlipperScreen kommt, wird das Bild für einen Moment schwarz, dann ist das Logo wieder da.
4. KlipperScreen erscheint, auf dem Pi 3 nach etwa 40 Sekunden.

> [!NOTE]
> Die Startmeldungen werden ausgeblendet. Hängt ein HDMI-Monitor am Pi, siehst du dort beim Start voraussichtlich auch keinen Text mehr.

---

### System Terminal

Dieses Paket fügt Mainsail links den Menüpunkt **System Terminal** hinzu. Dort bekommst du ein Terminal im Browser und kannst alles machen wie per SSH. Es passt für den Raspberry Pi und für das MKS-SKIPR-Board.

**1. Paket herunterladen:**

```bash
cd ~
wget https://github.com/Dennis02121978/3D-Artmaker/releases/download/v1.7.54/rf-terminal_1.7.54_all.deb
```

**2. Datei prüfen:**

```bash
echo "ddbb2445889070b323027300de49ea7bcfcf56ec6f4f889f87732498a010b0ef  rf-terminal_1.7.54_all.deb" | sha256sum -c
```

Am Ende der Ausgabe muss `OK` stehen. Steht dort etwas anderes, installiere nicht weiter.

**3. Installieren:**

```bash
sudo apt install ./rf-terminal_1.7.54_all.deb
```

**Geklappt?** Am Ende steht `System-Terminal ist installiert`.

**4. Benutzen:** Lade Mainsail mit **F5** neu und klicke links auf **System Terminal**. Melde dich mit demselben Benutzer und Passwort an wie bei SSH (beim Raspberry-Pi-Image `pi`, beim SKIPR `mks`). Beim Tippen des Passworts siehst du nichts, das ist normal. Mit `exit` meldest du dich ab.

**Befehle per Klick (ab 1.7.21):** Links stehen die wichtigsten Befehle als Karten, zum Beispiel `3DArtmaker-upgrade`, `hostname -I` (IP-Adresse) oder `passwd` (Passwort ändern). Ein Klick auf die Karte schreibt den Befehl ins Terminal, du startest ihn mit **Enter**. Der runde Knopf **▶** startet ihn sofort. Bist du noch nicht angemeldet, wird nichts eingetippt, stattdessen erscheint ein Hinweis. `sudo reboot` fragt vorher nach.

> [!WARNING]
> Wer das Passwort kennt, kann über diese Seite alles auf dem Drucker ändern. Ändere deshalb das Standard-Passwort mit `passwd` und gib den Drucker **nicht** im Router für das Internet frei.

Aktualisierst du Pakete im System Terminal selbst (zum Beispiel mit `3DArtmaker-upgrade`), bleibt die Sitzung ab Version 1.6.4 offen. Die neue Version des Terminals startet erst, wenn du dich abmeldest oder den Tab schließt, spätestens nach einer Stunde.

---

### Mainsail-Design

Das Design gibt Mainsail die Farben des 3D-Artmaker Logos (Marineblau, blauer Akzent) und setzt das Logo in die Seitenleiste. Es ist ein reiner Ordner `.theme` im Config-Ordner des Druckers, kein Paket. Die Menüpunkte **System Terminal** und **Firmware-Update** bleiben erhalten. Die Seiten Firmware-Update, System Terminal und Filament haben die Farben schon ab Version 1.7.4 im Paket.

So sieht Mainsail mit dem Design aus:

![Mainsail mit dem 3D-Artmaker Design](docs/design/01_mainsail.png)

Die Seiten **Firmware-Update** und **System Terminal** haben dieselben Farben:

![Firmware-Update im 3D-Artmaker Design](docs/design/02_firmware_update.png)

![System Terminal im 3D-Artmaker Design](docs/design/03_system_terminal.png)

**Am einfachsten:** `3DArtmaker-upgrade` ausführen (holt zuerst die neue Installer-Version), dann `3DArtmaker-install` starten. Bei der Config **Config nicht ändern** wählen und bei **Mainsail-Design** mit **Ja** antworten. Danach hält `3DArtmaker-upgrade` das Design aktuell.

**Mehrere Drucker (ab 1.7.9):** Das Design kommt in den Config-Ordner **jedes** Druckers. Liegt es erst bei einem, ergänzt `3DArtmaker-upgrade` die anderen. Hat ein Drucker ein eigenes Design (`custom.css` ohne 3D-Artmaker-Kennung), bleibt es unverändert. Neue Drucker aus `rf-multi` übernehmen das Design vom ersten Drucker.

**Von Hand:**

```bash
cd ~
wget https://github.com/Dennis02121978/3D-Artmaker/releases/download/v1.7.54/mainsail-theme.tar.gz
echo "6cd93384690fc34c1c0aaa3b052c55d1947f0207102d527a46163f85665d35be  mainsail-theme.tar.gz" | sha256sum -c
tar xzf mainsail-theme.tar.gz -C ~/printer_data/config/
```

Am Ende der Prüfung muss `OK` stehen. Bei einem weiteren Drucker nimmst du statt `printer_data` den Ordner `printer_<Name>_data`. Lade Mainsail danach mit **Strg+F5** neu. Zusätzlich kannst du in Mainsail unter *Einstellungen → Oberfläche* die Primärfarbe `#2f6bff` eintragen.

### Fertig: Verbindung trennen

Hast du alles installiert, gibst du das hier ein und schließt danach das Fenster:

```bash
exit
```

## Z-Max-Endstop am RF2000 und RF2000 v2

Unten an der Z-Achse sitzt beim RF2000 und RF2000 v2 ein zweiter Endschalter (Pin **PH1**, wie in der RF-Repetier-Firmware). Ab **1.7.7** wird er ausgewertet:

- Das Bett fährt nicht weiter nach unten, wenn der Schalter ausgelöst ist. Steht der Tisch beim Start schon ganz unten, rattert der Motor beim Homing nicht mehr.
- **Objekt ausgeben** fährt das Bett genau bis zum Schalter, höchstens bis Z 210.

**Objekt ausgeben starten** (vorher alle Achsen homen):

- Display: **Schnelleinstellung → Objekt ausgeben**
- Mainsail: Makro-Knopf **OBJEKT_AUSGEBEN** (ab 1.7.9). `3DArtmaker-upgrade` hängt das Makro an eine vorhandene `rf_display.cfg` an, das gibt es auch beim RF1000. Während eines Drucks ist es gesperrt.

Der RF1000 hat diesen Schalter nicht, dort ändert sich nichts.

### Einspielen mit Klipper

1. In Mainsail **Firmware-Update → Update starten** ausführen. Damit kommt das neue Klipper auf den Drucker.
2. Im System Terminal oder per SSH `3DArtmaker-upgrade` ausführen. Er holt die neue Installer-Version, trägt `[rf_z_max]` in die `printer.cfg` ein, passt „Objekt ausgeben“ in der `rf_display.cfg` an und startet Klipper neu. Vorher sichert er die Config nach `~/3dartmaker-backup/`. Gespeicherte Kalibrierwerte bleiben erhalten.
3. Bei mehreren Druckern erledigt er das für jeden RF2000 und RF2000 v2. Meldet er „Klipper ist noch zu alt“, führe zuerst Schritt 1 aus.

Von Hand: diesen Abschnitt in die `printer.cfg` über den Block `SAVE_CONFIG` setzen, aber erst **nach** dem Klipper-Update:

```ini
[rf_z_max]
pin: ^!PH1
seek_limit: 210
```

### Schalter testen (vor der ersten Fahrt)

> [!WARNING]
> Teste den Schalter, bevor du „Objekt ausgeben“ benutzt. Reagiert er nicht (Kabel ab, Schalter defekt), fährt das Bett bis Z 210 und der Motor rattert am Anschlag.

1. Bett **nicht** ganz unten: `QUERY_ENDSTOPS` in der Mainsail-Konsole muss `z_max:open` melden.
2. Schalter von Hand gedrückt halten (oder Bett steht unten): Jetzt muss `z_max:TRIGGERED` erscheinen.

Am Drucker gemessen: Beim RF2000 v2 löste der Schalter bei **Z 184,11** aus, beim RF2000 bei **Z 189,72**. Das kann bei deinem Drucker etwas anders sein, die Meldung in der Konsole zeigt den Wert.

**RF2000 v2: Z max 180 mm (ab 1.7.10).** Neue Configs haben `position_max: 180`, damit keine normale Fahrt den Schalter erreicht. Die Druckhöhe im Slicer ist dann **175 mm**. `3DArtmaker-upgrade` ändert vorhandene Werte nicht. In einer vorhandenen v2-Config änderst du **beides zusammen**: in der `printer.cfg` unter `[stepper_z]` `position_max: 180` und in der `macros.cfg` in `PRINT_END` die zwei Zeilen mit `185` auf `175`. Änderst du nur das Erste, bricht `PRINT_END` mit „Move out of range“ ab.

**Z-Geschwindigkeit höchstens 20 mm/s (ab 1.7.11).** Am Druckende brach Klipper mit `MCU 'mcu' shutdown: Rescheduled timer in the past` ab, wenn die Druckgeschwindigkeit erhöht war (z. B. `M220 S136`). Die überwachte Fahrt nach unten war dann so schnell, dass der ATmega2560 nicht mehr mitkam. Behoben ist das an zwei Stellen:
1. **Klipper-Fork:** Fahrten mit überwachtem Schalter laufen höchstens mit 10 mm/s. In Mainsail unter Firmware-Update → Update starten.
2. **Config:** `max_z_velocity` ist jetzt 20 statt 50. `3DArtmaker-upgrade` fragt nach und ändert vorhandene Configs von RF1000, RF2000 und RF2000 v2 am ATmega2560 (mit Sicherung vorher).

### MKS SKIPR

Beim SKIPR trägt der Installer den Schalter **nicht** selbst ein, weil die Verkabelung dort nicht feststeht. In der `printer.cfg` aus dem Config Creator steht der Abschnitt auskommentiert, vorgeschlagen für den freien Anschluss **Z+ (PB14)**. Schalte ihn nur ein, wenn der Schalter wirklich dort angeschlossen ist, und führe danach den Schaltertest aus. Du brauchst dafür das Klipper aus dem [Klipper-Fork](https://github.com/Dennis02121978/klipper). „Objekt ausgeben“ gibt es beim SKIPR nicht als Menüpunkt, in der Konsole fährt `RF_Z_MAX_SEEK` bis zum Schalter.

### Marlin

[Marlin-RFxxxx](https://github.com/Dennis02121978/Marlin-RFxxxx/releases) wertet den Schalter ab **v1.0.12** aus (`M3079` = Objekt ausgeben). Test mit `M119`: frei `z_max: open`, gedrückt `z_max: TRIGGERED`.

---

## 5. Updates installieren

Jedes installierte Paket hat in Mainsail einen eigenen Eintrag. Für Updates brauchst du kein Terminal:

1. Öffne in Mainsail links **Maschine**.
2. Suche den Bereich **Update Manager**.
3. Klicke dort auf das Symbol **auf Aktualisierungen prüfen**.
4. Steht bei einem 3D-Artmaker-Eintrag ein Update bereit, klicke dort auf **update**.
5. Lade die Seite danach mit **F5** neu.

Starte Updates am besten nur, wenn kein Druck läuft.

**Das Mainsail-Design** ist kein Paket und taucht deshalb nicht im Update Manager auf. Neue Versionen des Designs holt `3DArtmaker-upgrade`: Liegt das Design bei mindestens einem Drucker, spielt es die Dateien in `.theme` bei allen Druckern ein (ab 1.7.9). Eigene Designs und die `navi.json` bleiben unverändert. Danach lädst du Mainsail mit **Strg+F5** neu, damit der Browser die neuen Farben und das Logo nicht aus dem Zwischenspeicher nimmt. Die Seiten Firmware-Update, System Terminal und Filament bekommen ihre Farben dagegen mit dem jeweiligen Paket, also über den Update Manager.

| Eintrag | Was der Klick erneuert | Was du sonst noch tun musst |
|---|---|---|
| **3D-Artmaker 2in1 Hotend** | Die Anzeige-Seite | Bei Änderungen am Installationsteil die neue `.deb` installieren |
| **3D-Artmaker Firmware Updater** | Nur die Webseite | Bei einem Hinweis auf der Update-Seite die neue `.deb` installieren |
| **3D-Artmaker Firmware Updater ATmega** | Nur die Webseite | Bei einem Hinweis auf der Update-Seite die neue `.deb` installieren |
| **3D-Artmaker BootScreen** | Nur das Logo, es erscheint beim nächsten Start | Bei Änderungen an den Start-Einstellungen die neue `.deb` installieren |
| **3D-Artmaker BootScreen Pi** | Nur das Logo, es erscheint beim nächsten Start | Bei Änderungen an den Start-Einstellungen die neue `.deb` installieren |

Ob eine neue `.deb` nötig ist und wie sie heißt, steht beim jeweiligen [Release](https://github.com/Dennis02121978/3D-Artmaker/releases). Du wiederholst dann die Schritte aus [Abschnitt 4](#4-paket-installieren) mit dem neuen Dateinamen und der neuen Prüfsumme aus der Datei `SHA256SUMS`. Das alte Paket musst du vorher nicht entfernen.

> [!NOTE]
> Alle Pakete haben dieselbe Versionsnummer. Mainsail bietet deshalb auch dann ein Update an, wenn sich bei deinem Paket gar nichts geändert hat. Das schadet nicht.

### Filamentwechsel mit M600 (ab 1.7.12)

Mitten im Druck das Filament wechseln (Single Hotend): In Orca unter **Drucker → Maschinen-G-Code → Farbwechsel-G-Code** `M600` eintragen, das Feld „Filamentwechsel-G-Code“ bleibt leer. In der Vorschau am Schichtregler rechts beim gewünschten Layer auf **+** klicken. Der Drucker hält dort an, hebt Z um 10 mm, parkt den Kopf links bei Bett vorne und lässt die Düse 30 Minuten heiß. Filament tauschen, etwas durchschieben, bis die neue Farbe kommt, dann in Mainsail **Fortsetzen**.

Das alte `M600` parkte über dem Druckteil, zog 5 mm zu viel zurück, und nach 10 Minuten Pause gingen Heizung und Motoren aus. `3DArtmaker-upgrade` fragt nach und ersetzt es in vorhandenen Configs (mit Sicherung vorher). Ein selbst geändertes `M600` bleibt unverändert.

### Klon-Druck mit zwei Hotends (ab 1.7.16)

Bei RF1000, RF2000 und RF2000 v2 mit zwei Hotends drucken beide Hotends gleichzeitig dasselbe Teil. Die rechte Düse (T1) sitzt fest um den Düsenversatz neben der linken (T0) und fährt mit. Ihr Extruder läuft synchron mit T0, ihre Temperatur folgt T0. So entstehen zwei gleiche Teile in einem Druck.

- **Einschalten:** in Mainsail unter **Sonstiges** den Schalter **Klon Druck** an, oder im Start-G-Code des Slicers vor `PRINT_START` die Zeile `KLON_DRUCK EIN=1`. Nach dem Druck (Ende oder Abbruch) geht der Schalter von selbst aus.
- **Slicer:** Profil mit einem Extruder (nur T0). Die Teile links auf das Bett legen. Alle Teile zusammen müssen in X schmaler sein als der Düsenversatz minus 2 mm (bei 35 mm also unter 33 mm).
- **Breitenprüfung:** In Orca **Objekte beschriften** (Label objects) auf **Firmware-specific** stellen. Dann prüft Klipper die Breite vor dem Heizen und bricht ab, wenn die Teile zu breit sind.
- Beide Düsen müssen in Z gleich lang sein, siehe [Hotends ausrichten in Z](#hotends-ausrichten-in-z-jeder-dual-mit-zwei-hotends-ab-1715).

Die Funktion steht in `klon.cfg`. Sie braucht Klipper aus dem RF-Fork ab 30.11.2026, weil der Schalter keinen echten Pin hat (`pin: virtual`). `3DArtmaker-upgrade` richtet sie bei vorhandenen Dual-Configs ein, wenn du zustimmst (mit Sicherung). Ist Klipper noch älter, sagt es dir, dass du zuerst in Mainsail **Firmware-Update** ausführen sollst.

### Links und rechts verschiedenes Filament (Dual, ab 1.7.24)

Beim Dual können die beiden Hotends verschiedenes Filament haben, zum Beispiel links 2,85 mm und rechts 1,75 mm. Installer und Config Creator fragen deshalb beim Dual nach dem Filament **links (T0)** und **rechts (T1)**. Vorgabe für rechts ist derselbe Durchmesser wie links.

- Jeder Extruder bekommt seinen eigenen `filament_diameter` (`[extruder]` und `[extruder1]`).
- Prime Line in `PRINT_START` und `OFFSET_TEST` lesen den Durchmesser beim Druck aus der Config, passend zur Düse. Änderst du `filament_diameter` später von Hand, stimmen die Mengen trotzdem.
- **Düse rechts (ab 1.7.27):** Installer und Config Creator fragen beim Dual auch nach der Düse rechts (Vorgabe „wie links“). Jeder Extruder bekommt seinen eigenen `nozzle_diameter`, `OFFSET_TEST` rechnet die Menge je Düse.
- **Klon-Druck nur mit gleichem Filament und gleicher Düse (ab 1.7.27):** Im Klon-Druck bekommt T1 dieselben Schritte wie T0 und würde sonst falsch viel fördern. Sind Filament oder Düse links und rechts verschieden, gibt es keine `klon.cfg` und keinen Schalter „Klon Druck“. `3DArtmaker-upgrade` nimmt den Klon-Druck bei solchen Configs heraus und erneuert sonst eine alte `klon.cfg` (mit Sicherung, dein Mindestabstand bleibt). Ist `klon.cfg` trotzdem eingebunden, meldet Klipper `Klon-Druck gesperrt` und druckt nur mit T0. Bis 1.7.26 rechnete der Klon-Druck die Menge für ein anderes Filament rechts um.
- **Slicer:** In Orca steht der Durchmesser beim Filament. Wähle für jeden Extruder ein Filamentprofil mit dem passenden Durchmesser.

Ältere Configs rechnen die Prime Line weiter mit festen Werten. Für ein anderes Filament rechts trägst du den Durchmesser in `[extruder1]` ein oder erzeugst die Config neu.

### MKS SKIPR mit BMG-Extruder: Varianten und Treiber (ab 1.7.53)

- **Varianten:** Single (ein BMG) und 2in1 (zwei BMG auf einem 2in1-Hotend) unterscheiden sich gewollt bei den Anschlüssen. Bauteillüfter Single an **FAN1** (PA1), 2in1 an **HE1** (PB0, drei Lüfter). Der zweite BMG des 2in1 hängt am Treiberplatz **Z2**, die Filamentschalter an **EXP1** (PE15, PD9). Verkabelungspläne: `docs/skipr-umbau/`.
- **Düse vor dem Bett am Y-Schalter** (Vorgabe für „Y-Home vor dem Bett“, ab 1.7.54 für Single und 2in1 gleich): RF2000 v2 10 mm, RF2000 und RF1000 30 mm. In 1.7.53 stand beim 2in1 noch 25 mm.
- **BMG 415 Steps/mm** (rotation_distance 7,711 bei 16 Mikroschritten) statt 385,08.
- **TMC2240:** X/Y 32 Mikroschritte, Interpolation, `driver_SLOPE_CONTROL: 2`, Stillstand 0,8 A (X/Y/Z), Z in StealthChop, Extruder 1,0 A, `rref: 12300`. Die Treiber blieben im Test beim Halten unter 60 °C (vorher bis 120 °C mit Übertemperatur-Warnung).
- In der printer.cfg stehen jetzt die Anschlussnamen des Boards (X-MOTOR, E0-MOTOR, HE0, TH0, FAN0 …) als Kommentar.

### Neu einrichten setzt Mainsail zurück, Filament-Anzeige nur beim 2in1 (ab 1.7.51)

- **Mainsail zurücksetzen:** Beim Neu-Einrichten (`3DArtmaker-install --neu`, Menüpunkt **r**) fragt der Installer, ob Mainsail komplett zurückgesetzt werden soll. Bei Ja werden alle Mainsail-Einstellungen dieses Druckers gelöscht (Name, Dashboard, Druckerliste oben links, Temperatur-Voreinstellungen, Befehlsverlauf), dazu die Webcams und der Ordner `config/.theme` mit Menüpunkten und Design. Vorher wird alles nach `~/3dartmaker-backup/mainsail-….tar.gz` gesichert. Danach legt der Installer den Namen, die Menüpunkte der installierten Pakete, die Druckerliste von rf-multi und auf Wunsch das Design neu an. Mainsail danach mit Strg+F5 neu laden.
- **Filament-Anzeige (MKS SKIPR):** Die Paketauswahl bietet die Filament-Anzeige nur noch an, wenn das 2in1-Hotend gewählt ist. Ab 1.7.52 wird eine vorhandene Filament-Anzeige samt Menüpunkt „Filament 2in1“ entfernt, wenn die Config ohne 2in1-Hotend neu erzeugt wird. `3DArtmaker-upgrade` entfernt sie automatisch, wenn die printer.cfg keinen zweiten Extruder-Motor mehr hat (Drucker früher 2in1, jetzt Single).
- **KlipperScreen-Design (ab 1.7.52):** Mit dem Mainsail-Design bekommt auch KlipperScreen die 3D-Artmaker Farben und das Logo als Startbild (`~/KlipperScreen/styles/3d-artmaker`). Es wird nur gewählt, wenn am Display noch kein eigenes Design eingestellt ist. `3DArtmaker-upgrade` spielt es überall ein, wo das Mainsail-Design liegt.
- **Für beide Boards:** Mainsail-Reset und Filament-Regel gelten beim Renkforce-Board und beim MKS SKIPR gleich.

### Druckername, Drucker löschen, neu einrichten (ab 1.7.50)

- **Name in Mainsail mit Modell:** Der Installer setzt den Namen auf „3D-Artmaker Renkforce RF1000“, „… RF2000“ oder „… RF2000v2“, passend zur Config. Das geschieht nur, wenn noch kein eigener Name gesetzt ist (leer, „3D-Artmaker Renkforce“, „Drucker 1“ oder der Rechnername). `3DArtmaker-upgrade` ergänzt das Modell bei vorhandenen Installationen (aus der ersten Zeile der printer.cfg). Eigene Namen bleiben.
- **Weiteren Drucker komplett löschen:** `sudo rf-multi delete` bzw. im System Terminal Menüpunkt **l**. Löscht Dienste, eigenes Mainsail, den Eintrag in der Druckerauswahl und den Ordner `~/printer_<Name>_data` mit Config und G-Codes. Zum Bestätigen den Namen eintippen, die Config wird vorher nach `~/3dartmaker-backup/` gesichert. Drucker 1 bleibt immer.
- **Komplett neu einrichten:** `3DArtmaker-install --neu` bzw. im System Terminal Menüpunkt **r**. Der Installer schlägt „Config erzeugen“ vor, nimmt die Vorgaben statt der gespeicherten Eingaben und ersetzt die Config (Vorgabe Ja). Die alten Dateien kommen in den Backup-Ordner, gespeicherte Kalibrierwerte kannst du übernehmen.
- **Druckerauswahl im Installer:** Ordner `~/printer_<Name>_data`, deren Dienste schon entfernt sind (`rf-multi remove`), bietet der Installer nicht mehr als Drucker an.

### Heißmessung vorne auf der Prime-Line-Höhe (ab 1.7.49)

Die Heißmessung (`HOT_Z_PROBE` in PRINT_START) misst nicht mehr an einem Zufallspunkt bis Y 50 auf der Druckfläche, sondern vorne auf dem Streifen der Prime Line, der im Slicer gesperrt ist:

- **Y 3** wie die Prime Line, **X zufällig** zwischen „von“ und „bis“ (Vorgabe 20 bis 40 mm), die 2. Messung **5 mm weiter in X**. Aufruf: `HOT_Z_PROBE MIN=20 MAX=40 Y=3`. Ohne `Y=` misst das Makro wie bisher an einem Zufallspunkt in X und Y.
- Die **Prime Line** beginnt erst 10 mm hinter dem Messbereich (Vorgabe X 55 statt X 20) und fördert entsprechend weniger. Ohne Heißmessung bleibt sie wie bisher.
- Y 3 liegt vor dem Bettnetz (`mesh_min` Y 10), Klipper rechnet dort mit der vordersten Reihe.

**Vorhandene Configs:** `3DArtmaker-upgrade` fragt nach und stellt `macros.cfg` um (Makro, Aufruf in PRINT_START, Prime Line; mit Sicherung, danach Klipper-Neustart). Die alte Vorgabe 30 bis 50 wird zu X 20 bis 40, eigene Werte bleiben als X-Bereich. Ein selbst geändertes PRINT_START oder eine andere Prime Line bleibt unverändert. Marlin kann das ab v1.0.36 (`M3901 L… H… Y…`, Start-G-Code aus dem Config Creator).

### Heißmessung: Messwerte bei einem Abbruch (ab 1.7.48)

Weicht die Heißmessung (`HOT_Z_PROBE` in PRINT_START) mehr als 0,5 mm vom Bettnetz ab, bricht der Druck ab: „HOT_Z_PROBE: Offset … mm ist unplausibel (>0.5)“. Bisher stand nur der Unterschied da. Jetzt zeigt die Konsole in Mainsail vorher:

- die Stelle (X/Y), die 1. und 2. Messung, den Wert des Bettnetzes dort und den Unterschied,
- einen Hinweis: Liegen 1. und 2. Messung mehr als 0,2 mm auseinander, klebt meist Filament an der Düse (heiß reinigen). Sonst passen Bettnetz und Bezugspunkt nicht mehr zum Drucker (Düse oder Hotend gewechselt bzw. verschoben, andere Druckplatte, altes Bettnetz): `bed_calibrate` neu machen.

Die Düse fährt vor dem Abbruch 10 mm nach oben (vorher blieb sie am Bett). Am Messen ändert sich nichts. **Vorhandene Configs:** `3DArtmaker-upgrade` fragt nach und stellt die `macros.cfg` um (mit Sicherung). Ein selbst geändertes Makro bleibt unverändert.

### Neue Config: alte Dateien in den Backup-Ordner (ab 1.7.47)

Wählst du im Installer „Config erzeugen“ oder „ZIP aus dem Config Creator“ und ersetzt die Config, verschiebt er alle bisherigen `.cfg`-Dateien (Config-Ordner und `3D-Artmaker-RF`, auch eigene Dateien und die `printer-DATUM.cfg` von SAVE_CONFIG) und `LIESMICH.txt` nach `~/3dartmaker-backup/config-DATUM_ZEIT/`. Danach liegen nur die neuen Dateien da, keine Reste wie eine alte `offset_test.cfg`.

- Es bleiben: `moonraker.conf`, `crowsnest.conf`, `KlipperScreen.conf` und die anderen `.conf`-Dateien, Verknüpfungen wie `mainsail.cfg` und `timelapse.cfg`, der Ordner `.theme` und die Datei von `[save_variables]` (`rf_variables.cfg`, Einstellungen aus dem Display-Menü).
- Gespeicherte Kalibrierwerte (SAVE_CONFIG: PID, Bettnetz, Z-Endstop) übernimmt er wie bisher nach Rückfrage in die neue `printer.cfg`. Diese Frage kommt jetzt auch beim Einspielen einer ZIP.
- Zusätzlich gibt es weiter die Komplettsicherung `config-DATUM_ZEIT.tar.gz`.

### Dual-Schlitten mit nur einem Hotend (ab 1.7.46)

Manche RF1000 / RF2000 / RF2000 v2 haben den Dual-Schlitten, aber nur das linke Hotend ist eingebaut. Dann passt weder Single noch Dual: Das Hotend sitzt an der Stelle der linken Düse des Dual, darum gilt die X-Geometrie des Dual (X max = Fahrweg des Schlittens: RF1000 200, RF2000 210, RF2000 v2 200 mm, Bettnetz bis X max, Matrix Scan ab X 0). Sonst ist alles wie beim Single: ein Extruder, kein T1, kein Düsenversatz, kein Klon-Druck. In Marlin heißt das `RF_DUAL_CARRIAGE`.

- **Installer:** Bei „Welche Extruder hat dein Drucker?“ **Single auf Dual-Schlitten (nur linkes Hotend)** wählen.
- **Config Creator:** Single Extruder und das Häkchen **Dual-Schlitten mit nur einem Hotend (links, Extruder 1)** (jetzt auch bei Klipper).
- **Vorhandene Configs:** `3DArtmaker-upgrade` ändert daran nichts. Entweder die Config neu erzeugen oder in der `printer.cfg` `position_max` unter `[stepper_x]`, `mesh_max` (X) unter `[bed_mesh]` und `scan_start` / `scan_end` (X) unter `[rf_heatbed_scan]` von Hand anpassen. Danach das Bettnetz bzw. den Matrix Scan neu aufnehmen. Im Slicer die Bettbreite auf X max setzen.

### DMS-Flusskompensation: nur Minus (ab 1.7.45)

Die Flusskompensation gibt bei hoher Kraft nur noch weniger Material und fährt langsamer, nie mehr oder schneller. `dFlow` und `dFeed` im Display gehen bis 0 (= aus). `RF_FLOW_COMP FLOW=30` und `flow_percent: 30` zählen als −30. Das macht das Modul `rf1000_pressure_guard` aus dem RF-Fork (Klipper-Stand vom 06.12.2026 abends, kommt mit **Firmware-Update** in Mainsail oder mit `3DArtmaker-upgrade`).

**Vorhandene Configs:** `3DArtmaker-upgrade` fragt nach, stellt die Display-Menüs auf höchstens 0 und macht positive Werte in `printer.cfg` und im Display-Speicher (`rf_variables.cfg`) negativ. Vorher wird die Config gesichert.

### DMS-Flusskompensation: wirkt erst ab 4000 (ab 1.7.44)

Beim normalen Drucken drückt die Düse schon mit 600 bis 900. Die Flusskompensation wirkte ab `flow_min: 400` und voll ab `flow_max: 800`, also fast immer: Fluss und Tempo liefen bei −30 % dauerhaft bei etwa 75 %, das Teil bekam zu wenig Material und die Oberfläche wurde schlecht. Im Klon-Druck ist die Kompensation aus, darum sah der Klon-Druck besser aus. Neue Vorgabe wie in der RF-Repetier-Firmware: **`flow_min: 4000`, `flow_max: 6000`** (70 % der Notfall-Pause bis zur Notfall-Pause). Die Kompensation greift jetzt nur, wenn die Düse wirklich schabt oder verstopft.

**Vorhandene Configs:** `3DArtmaker-upgrade` fragt nach und setzt `flow_min` / `flow_max` (auch die im Display gespeicherten Werte in `rf_variables.cfg`) nur dann auf 4000 / 6000, wenn dort noch 400 / 800 oder 4000 / 5000 steht. Selbst eingestellte Werte bleiben. Vorher wird die Config gesichert. Läuft gerade ein Druck, überspringt es den Drucker. Sofort und ohne Neustart: `RF_FLOW_COMP MIN=4000 MAX=6000`.

### DMS-Flusskompensation: Vorgabe −30 %, im Klon-Druck aus (ab 1.7.43)

`flow_percent` und `feed_percent` in `[rf1000_pressure_guard]` standen auf **+30**. Positiv heißt: Drückt die Düse stärker, gibt Klipper mehr Material und fährt schneller, dadurch steigt die Kraft weiter. Im Klon-Druck drücken zwei Düsen, die Kraft ist etwa doppelt so hoch, und die Kompensation wirkte sofort voll (130 % Fluss und Tempo). Neue Vorgabe **−30 / −30**: bei hoher Kraft weniger Material und langsamer. Solange der Klon-Druck an ist, schaltet die `klon.cfg` die Kompensation aus und danach mit den alten Werten wieder an.

**Geschw. Mul. / Fluss Mul. am Display und E-Tasten:** Sie zeigten den Wert mit dem Anteil der Kompensation und schrieben ihn beim Ändern als eigenen Wert zurück. Dadurch schaukelte sich der Wert auf (zum Beispiel 130 % × 130 % = 169 % Tempo). Jetzt rechnen sie den Anteil heraus.

**Vorhandene Configs:** `3DArtmaker-upgrade` fragt nach, setzt `flow_percent` / `feed_percent` (auch die im Display gespeicherten Werte in `rf_variables.cfg`) nur dann auf −30, wenn dort noch genau +30 / +30 steht, erneuert die `klon.cfg` (der Mindestabstand bleibt) und passt `rf_display.cfg` und `macros.cfg` an. Vorher wird die Config gesichert. Läuft gerade ein Druck, überspringt es den Drucker.

### Sense Offset: Vorgabe 2500, eigene Schwelle im Klon-Druck (ab 1.7.42)

Die Vorgabe für `force_threshold` in `[z_sense_offset]` ist jetzt **2500** (vorher 4000). Im Klon-Druck drücken zwei Düsen auf das Bett, die Kraft am DMS ist höher. Solange der Klon-Druck an ist, gilt deshalb automatisch **4000** bei 1,75 mm und **4200** bei 2,85 / 3 mm Filament (`filament_diameter` in `[extruder]`). Die Werte stehen in `_KLON_SENSE` in der `klon.cfg`. Ein ausdrücklich angegebenes `Z_SENSE_OFFSET FORCE_THRESHOLD=…` gilt weiter.

**Vorhandene Configs:** `3DArtmaker-upgrade` fragt nach, erneuert die `klon.cfg` (der Mindestabstand `variable_gap` bleibt) und setzt `force_threshold` nur dann auf 2500, wenn dort noch die alte Vorgabe 4000 steht. Eine selbst eingestellte Schwelle bleibt. Vorher wird die Config gesichert.

### Tastenton, Melodie, 230-V-Steckdose und Mosfets (ab 1.7.41)

**Summer:** Bei jedem Tastendruck (Display, Z-, E-, Pause- und Weiter-Taste) kommt ein kurzer, leiser Ton, am Druckende eine kleine Melodie. Beides schaltest du im Display unter **Konfiguration → Tastenton** und **Melodie Ende** an oder aus. Dazu gibt es `M300` und `RF_BEEP`. Klipper schaltet einen Ausgang höchstens alle 100 ms um, kürzere Töne gibt es nicht. Das braucht Klipper aus dem RF-Fork ab 05.12.2026 (Modul `rf_beeper`), also vorher in Mainsail **Firmware-Update**. Die Signaltöne bei Start und Pause aus 1.7.41 entfallen.

**230-V-Steckdose (RF2000 und RF2000 v2):** im Display unter **Schnelleinstellung**, in Mainsail unter **Sonstiges** oder mit `M3301 S1` / `S0` wie in der RF-Firmware. Bei einem Klipper-Stopp geht sie aus.

**24-V-Ausgänge X42 / X44 (Mosfet 1 und 2), nur auf Wunsch:** Installer und Config Creator fragen, ob dort etwas angeschlossen ist. Dann kommen Schalter in Mainsail und ins Display, dazu `M3300 P1 S1` für X42 und `P2` für X44.

**Vorhandene Configs:** `3DArtmaker-upgrade` fragt nach und ergänzt `printer.cfg`, `macros.cfg` und `rf_display.cfg` (mit Sicherung). Configs aus 1.7.41 stellt es auf Tastenton und Melodie um. X42 / X44 fragt es getrennt. Schon belegte Pins lässt es aus.

**Kraft in Mainsail mit „F“:** Unter **Sonstiges** steht hinter Load Cell jetzt „F“ (Kraft in Digits) und hinter Sense Offset „µm“ statt „g“. Dafür sorgt der Firmware Updater (rf-update). Danach einmal Strg+F5.

### Upgrade aus dem Menü hängt oder startet sich immer wieder neu (bis 1.7.35)

Von 1.7.32 bis 1.7.35 lief das Menü im System Terminal ohne steuerndes Terminal. sudo konnte dort nicht nach dem Passwort fragen. `3DArtmaker-upgrade` zeigte dann immer wieder „Neue Installer-Version … wird geladen“, und nach vielen Versuchen kam „Neueste Version nicht gefunden“ (Limit von GitHub erreicht). So kommst du heraus: mit `Strg+C` abbrechen oder die Seite schließen. Dann im System Terminal Punkt **k** wählen und eingeben:

```bash
curl -fsSL -o /tmp/3dartmaker-install.sh https://github.com/Dennis02121978/3D-Artmaker/releases/download/v1.7.54/3dartmaker-install.sh
bash /tmp/3dartmaker-install.sh upgrade
```

Der Installer fragt selbst nach dem Passwort. Danach lädst du die Seite neu. Ab 1.7.36 hat das Menü wieder ein Terminal, und der Installer liest die Version auch ohne die GitHub-Schnittstelle.

### Eigene Dateien im Ordner 3D-Artmaker-RF (ab 1.7.34)

Alle Dateien von 3D-Artmaker liegen jetzt im Unterordner `3D-Artmaker-RF` des Config-Ordners: `macros.cfg`, `z_tasten.cfg`, `rf_display.cfg`, `rf_led.cfg`, `offset_test.cfg`, `klon.cfg`, beim SKIPR `2in1_hotend.cfg`, `adaptives_mesh.cfg`, `gcode_ignore.cfg` und `led_progress.cfg`. Dazu kommen die Einstellungen vom Display (`rf_variables.cfg`). Die `printer.cfg` bleibt direkt im Config-Ordner und bindet die Dateien von dort ein, zum Beispiel mit `[include 3D-Artmaker-RF/macros.cfg]`. So siehst du sofort, welche Dateien von 3D-Artmaker kommen und welche dir gehören. Die `mainsail.cfg`, `moonraker.conf` und eigene Dateien bleiben, wo sie sind.

`3DArtmaker-upgrade` zieht ältere Configs um. Es fragt vorher nach und sichert die Config. Deine Werte und Einstellungen bleiben dabei unverändert. Danach startet Klipper neu. Wird Klipper nicht bereit, legt es alles wieder an den alten Ort. Neue Configs aus dem Installer, aus dem [Config Creator](https://3d-artmaker.de/config-creator.php) (ZIP) und von `rf-multi` haben den Ordner schon.

Lädst du Dateien aus dem Config Creator einzeln hoch, legst du den Ordner in Mainsail unter **Maschine** mit **Neuer Ordner** an. Die `printer.cfg` kommt direkt in den Config-Ordner, alle anderen Dateien in `3D-Artmaker-RF`.

Im System Terminal zeigt das Menü jetzt auch die Punkte **4** und **5** (weiteren Drucker einrichten, alle Drucker anzeigen). In 1.7.32 und 1.7.33 fehlten sie, obwohl `rf-multi` installiert war.

### System Terminal: Menü nach der Anmeldung (ab 1.7.32)

Im System Terminal erscheint nach der automatischen Anmeldung (Standard-Passwort) gleich ein Menü: Taste vor dem Punkt tippen, dann **Enter**. **1** alles aktualisieren, **2** nur anzeigen, was sich ändern würde, **3** Installer, **4**/**5** weitere Drucker (`rf-multi`), **6** IP-Adresse, **7** freier Speicher, **8** Arbeitsspeicher, **9** laufen Klipper und Moonraker, **p** Passwort ändern, **n** neu starten (fragt nach), **k** Kommandozeile (zurück mit `exit`), **x** abmelden.

Hast du das Passwort geändert, meldest du dich wie bisher an und startest das Menü mit `3dartmaker` (auch `3DArtmaker`, auch per SSH, ab 1.7.33; in 1.7.32 hieß der Befehl `menue`). Die Befehlskarten links auf der Seite gibt es dafür nicht mehr. `3DArtmaker-upgrade` bringt das Paket `rf-terminal` auf den neuen Stand, die neue Version gilt ab der nächsten Sitzung.

### Matrix Scan mit dem Messverfahren der RF-Firmware (ab 1.7.31)

Der Matrix Scan am Display (**Konfiguration → Z Kalibrierung → Matrix Scan / PLA / ABS**) läuft jetzt mit dem Ablauf und Messverfahren der RF-Firmware:

- Nach dem Referenzieren fährt der Drucker direkt zum ersten Rasterpunkt. Vorher wurde zuerst die Bettmitte gemessen.
- Gemessen wird alle 20 mm ab dem Schalter, in Schlangenlinie (RF2000 v2 Dual 10 × 13 Punkte, RF2000 Dual 11 × 11).
- Jeder Punkt wird mit dem Verfahren der RF-Firmware gemessen: in 0,02-mm-Schritten bis zum Kontakt, dann in 0,004-mm-Schritten und Einzelschritten zurück, bis die Wägezelle wieder Ruhe meldet. Fehler wie „Heizbett zu uneben“ wiederholen den Punkt bis zu 5 Mal.
- **PLA / ABS:** Bett 60 / 100 °C und Düse 100 °C, 10 Minuten warten, scannen. Danach Düse 210 / 240 °C, 10 Minuten warten und die ganze Matrix bei Drucktemperatur korrigieren.
- Das Bettnetz wird gespeichert, Klipper startet danach neu. **Abbrechen:** Zurück-Taste 1 Sekunde halten.
- In der Konsole: `RF_HEATBED_SCAN MODE=0` (normal), `MODE=1` (PLA), `MODE=2` (ABS). Das Makro `bed_calibrate` in Mainsail misst weiter wie bisher.

Das braucht Klipper aus dem RF-Fork ab 03.12.2026 (Modul `rf_heatbed_scan`, in Mainsail **Firmware-Update**). `3DArtmaker-upgrade` fragt danach nach und ergänzt vorhandene Configs: `[rf_heatbed_scan]` in der `printer.cfg` und das Makro `_RF_MATRIX_SCAN` in der `rf_display.cfg` (mit Sicherung, Klipper startet neu). Ohne das neue Klipper läuft der Matrix Scan wie bisher.

### Display-Tasten halten: erst Einzelschritte, dann 5er-Schritte (ab 1.7.31)

Hältst du am Display die Taste hoch oder runter, wiederholt sie sich nach 0,5 s alle 0,3 s. Beim Ändern eines Werts kommen erst 5 einzelne Schritte, danach geht es in 5er-Schritten auf glatte Werte weiter (Temperatur 200, 201 … 205, 210, 215). Kurz tippen ist ein Schritt. Bisher passierte beim Halten nichts.

Temperaturen und Lüfter ändern sich deshalb jetzt in 1er-Schritten (bisher 5). Das braucht Klipper aus dem RF-Fork ab 03.12.2026. `3DArtmaker-upgrade` stellt vorhandene Configs danach um (mit Sicherung).

### Heißmessung: zweite Messung 5 mm daneben (ab 1.7.30)

Bei der Heißmessung vor dem Druck (`HOT_Z_PROBE`) liegt die zweite Messung 5 mm neben der ersten (bisher 2 mm in X). Der erste Punkt ist wie bisher zufällig (`MIN` bis `MAX`), jetzt auch die Richtung zum zweiten Punkt (zwischen +X und +Y).

`3DArtmaker-upgrade` fragt nach und ändert vorhandene Configs (mit Sicherung, Klipper startet neu). Deine Werte (`MIN`, `MAX`, Wartezeit) bleiben.

### Z-Tasten nie über die Schalter, Z-Offset aus dem Druck speichern (ab 1.7.29)

- **Grenzen:** Die Z-Tasten fahren nicht mehr unter den Z-Schalter (`position_endstop`, meist Z 0). Bisher kamen kurze Schritte bis `position_min` darunter (Überfahrweg). Nach oben höchstens bis 0,5 mm vor `position_max`.
- **Z-Offset aus dem Druck:** Verstellst du Z während des Drucks (Z-Tasten, Mainsail oder Display), fragt Mainsail nach dem Druck in einem Fenster, ob das als Z-Offset für die nächsten Drucke gespeichert wird (**Speichern** / **Verwerfen**). Am Display geht das unter **Konfiguration → Z Kalibrierung → Z … speichern**, in der Konsole mit `Z_OFFSET_SPEICHERN`.
- Der Wert steht in `rf_variables.cfg` (`rf_z_offset`). `PRINT_START` setzt ihn bei jedem Druck nach der Vorbereitung (bei der Heißmessung zusätzlich zu deren Wert). Auf 0 zurück mit `Z_OFFSET_ZURUECKSETZEN`.
- Technik: Die Makros stehen in `z_tasten.cfg`. `PRINT_START` ruft am Anfang `_Z_OFS_BEGIN` und am Ende `_Z_OFS_START` auf, `PRINT_END` am Anfang `_Z_OFS_END`. Ohne `z_tasten.cfg` tun diese Aufrufe nichts.
- `3DArtmaker-upgrade` fragt nach und ergänzt vorhandene Configs (mit Sicherung). Deine Werte in der `z_tasten.cfg` bleiben, angepasst werden nur die untere Grenze und der neue Teil am Ende, dazu die drei Aufrufe in `PRINT_START`/`PRINT_END` und der Menüpunkt in der `rf_display.cfg`. In 1.7.28 schlug dieser Schritt fehl (Klipper wurde nicht bereit, die alte Config kam automatisch zurück), ab 1.7.29 geht er.

### Z-Tasten: kurz tippen und halten (ab 1.7.16)

Die Z-Tasten am Drucker reagieren jetzt wie in der RF-Firmware: **Kurz tippen** fährt 0,01 mm. **Länger als 0,25 s halten** fährt das Bett mit 9 mm/s, bis du loslässt. Bisher fuhr ein kurzer Druck 0,03 mm, und erst nach 2 Sekunden Halten fuhr das Bett durchgehend. Beim Drucken ändert ein Druck weiter den Z-Offset um 0,005 mm.

`3DArtmaker-upgrade` fragt nach und stellt vorhandene Configs um (`hold_delay: 0.25`, `hold_speed: 9.0` und im Makro `_Z_JOG` `variable_step: 0.01` in `z_tasten.cfg`, mit Sicherung vorher). Hast du die Werte selbst geändert, bleibt deine Einstellung.

### Lauftext am Display (ab 1.7.17)

Texte, die länger als die Zeile am Display sind, werden nicht mehr abgeschnitten, sondern laufen durch: kurz stehen, bis zum Ende laufen, kurz stehen, wieder von vorn. Das gilt für lange Menüpunkte, die Statuszeile (zum Beispiel Meldungen mit `M117`) und den Dateinamen auf Seite 4, am RF1000 (16 Zeichen) wie am RF2000 und RF2000 v2 (20 Zeichen).

- Lange Menüpunkte laufen, sobald Klipper aus dem RF-Fork aktuell ist (Mainsail **Firmware-Update**).
- Für Statuszeile und Dateinamen passt `3DArtmaker-upgrade` die vorhandene `rf_display.cfg` an, wenn du zustimmst (mit Sicherung vorher). Neue Configs aus dem Installer oder dem Config Creator haben es schon drin.

### Warum wird nicht alles per Klick aktualisiert?

Das ist Absicht und dient deiner Sicherheit. Manche Teile laufen mit Administratorrechten. Könnte der Update Manager sie einfach ersetzen, wäre das eine Sicherheitslücke auf deinem Drucker.

## 6. Wenn etwas nicht klappt

### Beim Verbinden

| Meldung | Was du tun kannst |
|---|---|
| `Connection refused` oder `Connection timed out` | Prüfe die IP-Adresse und ob dein Computer im selben Netzwerk ist. |
| `Permission denied` | Das Passwort stimmt nicht. Tippe es noch einmal in Ruhe ein. |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | Das kommt oft nach einer Neuinstallation des Druckers vor. Wenn das auf dich zutrifft, gib auf deinem Computer `ssh-keygen -R 192.168.1.50` mit deiner IP ein und verbinde dich neu. Sonst frage lieber zuerst nach. |
| `ssh` wird nicht erkannt (Windows) | Nutze ein aktuelles Windows 10 oder 11 und die PowerShell. |

### Beim Installieren

| Meldung | Was du tun kannst |
|---|---|
| `Unable to locate package` oder `Datei nicht gefunden` | Du bist vermutlich im falschen Ordner, oder `./` fehlt vor dem Dateinamen. Gib `cd ~` ein und kopiere den Befehl noch einmal. |
| `sha256sum` meldet `FAILED` | Die Datei ist beschädigt. Lösche sie mit `rm` und dem Dateinamen, und lade sie neu herunter. Klappt es dann immer noch nicht, installiere nicht weiter. |
| `Failed to fetch` oder `Temporary failure resolving` | Dein Drucker erreicht das Internet nicht. Prüfe die Verbindung und versuche es noch einmal. |
| `Der Dienst klipper.service wurde nicht gefunden` | Klipper ist nicht wie erwartet installiert. |
| `Mainsail mit nginx wurde nicht gefunden` | Die Pakete 2in1 Hotend und Firmware Updater brauchen Mainsail mit nginx. Fluidd allein reicht nicht. |
| `Die nginx-Konfiguration von Mainsail hat ein unbekanntes Format` | Deine Mainsail-Einstellungen weichen vom Standard ab. Es wurde nichts geändert. |
| `Klipper wurde nicht unter … gefunden` | Der Firmware Updater erwartet Klipper im Home-Ordner des Klipper-Benutzers. |
| `Dieses Paket ist nur fuer Armbian` | Der BootScreen läuft auf deinem System nicht. |
| `Der Displaytreiber fb_st7796 wurde nicht gefunden` | Dein Display wird vom BootScreen nicht unterstützt. |
| `Dieses Paket ist nur fuer den Raspberry Pi` | Du hast den BootScreen Pi auf einem anderen System installiert. Unter Armbian nimmst du `skipr-bootlogo`. |
| `Kein SPI-Display gefunden` | Das Display läuft noch nicht. Richte es zuerst ein, oder es wird nicht unterstützt. |
| `Das Logo passt nur auf ein 480x320-Display im Querformat` | Dein Display hat eine andere Auflösung oder steht im Hochformat. |
| `KlipperScreen laeuft mit Wayland` | Der BootScreen Pi funktioniert nur, wenn KlipperScreen mit X11 läuft. |
| `KlipperScreen wurde nicht gefunden` | Installiere zuerst KlipperScreen. |
| `Das Logo passt nur auf ein 480x320-Display` | Dein Display hat eine andere Auflösung. |

> [!TIP]
> Bricht die Installation mit einer dieser Prüfungen ab, wurde an deinem Drucker noch nichts geändert.

Taucht während der Installation eine Zeile auf, die mit `N:` beginnt und `unsandboxed` enthält, kannst du sie ignorieren. Das ist nur ein Hinweis und kein Fehler.

### Bei der 2in1-Config

| Meldung | Was du tun kannst |
|---|---|
| `pin PE15 used multiple times` oder ähnlich | Ein anderer Eintrag nutzt denselben Pin, oft ein alter `filament_switch_sensor`. Entferne ihn. |
| `Unknown pin` oder ein Fehler beim Pin | Der Pin passt nicht zu deinem Board. Trage deine eigenen Pins ein. |
| `Extrude only move too long` | In `[extruder]` fehlt `max_extrude_only_distance: 150.0`. |
| Fehler mit `SYNC_EXTRUDER_MOTION` oder `extruder1` | In deiner `printer.cfg` fehlt `[extruder_stepper extruder1]` oder der Name ist anders. |
| `Move out of range` | Eine Position passt nicht zu deinem Drucker, oft `variable_purge_y` oder `G1 X0 Y200`. |
| Fehler mit `SET_LED` | Du hast keine LED namens `Led`. Lösche die Zeile in `PRINT_END`. |
| `T0 Filament erreicht den Sensor nicht` oder ein ähnlicher Abbruch | Prüfe, ob das Filament eingelegt ist und der Schalter auslöst. Das gilt genauso für T1. |
| `T0 Sensor wird nicht frei` | Das Filament kommt beim Rückzug nicht vom Schalter weg. Prüfe Filament, Schalter und die Strecken. |

### Nach der Installation

| Problem | Was du tun kannst |
|---|---|
| Der Menüpunkt fehlt | Lade Mainsail mit **F5** neu. |
| Die Filament-Anzeige bleibt leer, oder ein Knopf meldet einen Fehler | In deiner Klipper-Config fehlt einer der [nötigen Einträge](#3d-artmaker-2in1-hotend). |
| `Dieses Update ist nur für das MKS-SKIPR-Board` | Das Paket passt nicht zu deinem Board. Bitte nicht weiter versuchen. |
| `Gerade läuft ein Druck` | Warte, bis der Druck fertig ist. |
| `Dieses Update ist nur für Boards mit ATmega2560` oder `Die Firmware passt nicht zu deinem Board` | Das ATmega-Paket passt nicht zu deinem Board. Bitte nicht weiter versuchen. |
| `Im Klipper-Ordner gibt es eigene Änderungen` | Im Ordner `~/klipper` wurden Dateien geändert. Kläre das zuerst, sonst könnten deine Änderungen verloren gehen. |
| Das Firmware-Update hat nicht geklappt | Befolge den Hinweis auf der Seite und klicke auf **Erneut versuchen**. Hilft das nicht, öffne **Technische Details anzeigen**. |
| Die Seite bleibt lange bei „Der Drucker startet neu“ | Warte mindestens 5 Minuten. Schalte den Drucker dann einmal aus und wieder ein. |
| Das Logo erscheint nicht | Hast du den Drucker neu gestartet? Das Logo erscheint erst danach. |

### Hilfe bekommen

Kommst du nicht weiter, öffne ein [Issue auf GitHub](https://github.com/Dennis02121978/3D-Artmaker/issues). Schreibe dazu, welches Paket du installieren wolltest, und kopiere die genaue Fehlermeldung hinein.

> [!WARNING]
> Poste dabei niemals dein Passwort.

## 7. Paket wieder entfernen

[Verbinde dich mit dem Drucker](#verbindung-herstellen) und gib den passenden Befehl ein. Deine Klipper-Config bleibt dabei unverändert.

**3D-Artmaker 2in1 Hotend:**

```bash
sudo apt remove skipr-filament
```

**2in1-Config:** Die wird nicht mit einem Befehl entfernt. Lösche in der `printer.cfg` die Zeile `[include 3D-Artmaker-RF/2in1_hotend.cfg]` (bei älteren Configs `[include 2in1_hotend.cfg]`) und klicke auf **Speichern & Neustart**. Danach fehlen die Makros und Schalter wieder, dein Drucker braucht dann eine andere Config für den Betrieb.

**3D-Artmaker Firmware Updater:**

```bash
sudo apt purge skipr-update
```

**3D-Artmaker Firmware Updater ATmega:**

```bash
sudo apt purge rf-update
```

**Mehrere Drucker (rf-multi):** Erst die weiteren Drucker entfernen, dann das Paket:

```bash
sudo rf-multi remove RF2000
sudo apt remove rf-multi
```

**3D-Artmaker BootScreen:**

```bash
sudo apt remove skipr-bootlogo
sudo reboot
```

**3D-Artmaker BootScreen Pi:**

```bash
sudo apt remove rf-bootlogo
sudo reboot
```

**Mainsail-Design:** Lösche nur die Design-Dateien und lass die `navi.json` stehen, sonst verschwinden auch die Menüpunkte System Terminal und Firmware-Update:

```bash
for d in ~/printer_data ~/printer_*_data; do
  (cd "$d/config/.theme" 2>/dev/null && rm -f custom.css logo.svg sidebar-logo.svg sidebar-background.svg favicon.png)
done
```

Bei mehreren Druckern muss das Design bei **allen** gelöscht werden (das macht der Befehl oben), sonst spielt `3DArtmaker-upgrade` es wieder ein. Lade Mainsail danach mit **Strg+F5** neu.

**System Terminal:**

```bash
sudo apt remove rf-terminal
```

ImageMagick bleibt dabei installiert. Mit `sudo apt autoremove` kannst du es ebenfalls entfernen, falls nichts anderes es braucht.

Der Eintrag im Update Manager und der Menüpunkt verschwinden damit ebenfalls. Lade Mainsail danach mit **F5** neu.

## 8. Häufige Fragen

**Kann ich etwas kaputt machen?**
Die Installation prüft vorher, ob das Paket zu deinem Drucker passt. Am riskantesten ist das eigentliche Firmware-Update, deshalb den Drucker dabei nicht ausschalten. Sichere vorher deine Config-Dateien wie in [Abschnitt 2](#2-das-brauchst-du-vorher) beschrieben.

**Ändert ein Paket meine `printer.cfg`?**
Nein. Die [2in1-Config](#2in1-config-für-klipper) aktivierst du selbst. In die `moonraker.conf` kommt aber der Eintrag für den Update Manager. Beim Entfernen des Pakets wird er wieder gelöscht.

**Muss ich danach Klipper neu starten?**
Nein. Nur beim BootScreen ist ein Neustart des Druckers nötig, damit das Logo erscheint.

**Darf ich die Pakete während eines Drucks installieren?**
Nein, warte das Ende des Drucks ab.

**Ist die Update-Seite im Internet erreichbar?**
Gib deinen Drucker **nicht** im Router für das Internet frei. Die Update-Seite hat kein eigenes Passwort. Jeder in deinem Netzwerk kann sie öffnen, genau wie Mainsail meist auch.

**Ich nutze noch das Standard-Passwort. Soll ich es ändern?**
Am besten ja. Gib nach dem Verbinden `passwd` ein und folge den Anweisungen.
