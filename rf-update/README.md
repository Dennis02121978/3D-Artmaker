# Firmware-Update für ATmega2560 über Mainsail

Fügt Mainsail den Menüpunkt **Firmware-Update** hinzu. Die Klipper-Firmware eines ATmega2560-Boards lässt sich damit per Knopfdruck aktualisieren.

Der Ablauf holt den neuesten Stand des Repos, aus dem `~/klipper` stammt, baut die Firmware und schreibt sie mit `avrdude` auf das Board. Der Anschluss kommt aus dem Abschnitt `[mcu]` der `printer.cfg`.

## Mehrere Drucker an einem Raspberry Pi

Laufen mehrere Klipper-Instanzen (`klipper.service`, `klipper-<Name>.service`, zum Beispiel mit dem Paket `rf-multi`), zeigt die Update-Seite alle Drucker zur Auswahl:

- Tippst du einen Drucker an, blinkt auf seinem Display 30 Sekunden ein Rahmen mit „FIRMWARE-UPDATE – DIESER DRUCKER“ und dem Countdown, dazu blinkt die LED rot. Der RF1000 hat keine LED, dort zeigt nur das Display die Meldung. So siehst du, welcher Drucker es ist.
- Während des Updates steht „UPDATE LAEUFT – NICHT AUSSCHALTEN“ auf dem Display und die LED leuchtet rot. Beim Schreiben der Firmware startet das Board neu, dann sind Display und LED kurz aus. Danach zeigt das Display 15 Sekunden „ERFOLGREICH“, die LED leuchtet 5 Sekunden grün.
- Ist das Update fertig, leuchtet sie 5 Sekunden grün.
- Angehalten wird nur der gewählte Drucker. Weil sich alle Drucker `~/klipper` teilen, zeigt die Seite danach, welcher Drucker ebenfalls die neue Firmware braucht.

Die Display-Meldung kommt vom Makro `RF_DISPLAY_SIGNAL` aus `rf_display.cfg` bzw. `rf_display_rf1000.cfg` (ab v1.5.8), die LED-Signale vom Makro `RF_LED_SIGNAL` aus `rf_led.cfg`. Fehlt dieses, schaltet die Seite die LED mit `SET_LED`.

Die Update-Seite prüft Prozessor, Takt und Baudrate gegen `files/mcu-build-config-atmega2560`. Scheitert der Firmware-Bau, geht `~/klipper` auf den alten Stand zurück.

## Hotends ausrichten in Z

Das Paket liefert außerdem eine statische Seite unter `/hotend/` (Dateien in `/usr/share/rf-update-hotend/`, Ordner `hotend/` hier im Repo). nginx bekommt sie in jeder Mainsail-Seite (`/etc/nginx/sites-available/mainsail*`, Markierung `# BEGIN rf-hotend`), also auch bei den Druckern von `rf-multi`. Die Seite spricht direkt mit dem Moonraker des Druckers, über den sie aufgerufen wird. Ins Mainsail-Menü kommt sie bei jedem Drucker mit `[extruder1]`, der Link trägt den Web-Port aus nginx (`/hotend/?web=81`, ermittelt über `moonraker.conf` → Upstream → `listen`). Abgeglichen wird das beim Installieren/Aktualisieren des Pakets und mit `setup_host.py hotend <Benutzer>`; das rufen `3DArtmaker-upgrade` (jedes Mal), der Installer nach dem Einspielen der Config und `rf-multi add/sync/remove` auf. Drucker ohne `[extruder1]` verlieren den Menüpunkt dabei wieder. So springt die Seite zum richtigen Drucker, auch wenn Mainsail über die Druckerauswahl umgeschaltet ist (Moonraker erlaubt keine Anfragen von einem anderen Port, CORS). Die Schritte gibt es bei jedem Dual (RF1000, RF2000, RF2000 v2). Am Y-Fahrweg erkennt sie das Modell und zeigt in Schritt 4 das passende Foto: RF2000 v2 (ab 280 mm) `hotend_rf2000v2.jpg`, RF2000 / RF1000 `hotend_rf2000.jpg`.

Ablauf: Homen, Bettmitte, Bett 65 °C und beide Hotends 220 °C, 2 Minuten durchheizen, Bett in kleinen Schritten an die Düsen fahren (DMS-Kraft live), zweites Hotend lösen und auf das Bett rutschen lassen, festziehen, danach `bed_calibrate`.

Bauen auf einem Linux-System mit `dpkg-deb`: `./build_deb.sh 1.3.0`
