#!/usr/bin/python3
"""Traegt die Update-Seite in nginx und Mainsail ein oder wieder aus."""
import glob
import json
import os
import pwd
import re
import shutil
import subprocess
import sys

import artmaker_updates as updates

NGINX = "/etc/nginx/sites-available/mainsail"
SEED = "/usr/share/rf-update"
FOLDER = "rf-update"
MARKER = "rf-update"
TITLE = "3D-Artmaker Firmware Updater ATmega"
BEGIN = "    # BEGIN rf-update\n"
END = "    # END rf-update\n"
BLOCK = BEGIN + """    location = /update { return 302 /update/; }

    location ^~ /update/ {
        proxy_pass http://127.0.0.1:7682/;
        proxy_http_version 1.1;
        proxy_set_header Host $http_host;
        proxy_set_header Connection "";
        proxy_read_timeout 60s;
    }
""" + END + "\n"
HREF = "/update/"
NAVI_ITEM = {
    "title": "Firmware-Update",
    "href": HREF,
    "target": "_self",
    "position": 95,
    "icon": "M21,10.12H14.22L16.96,7.3C14.23,4.6 9.81,4.5 7.08,7.2C4.35,9.91 4.35,14.28 7.08,17C9.81,19.7 14.23,19.7 16.96,17C18.32,15.65 19,14.08 19,12.1H21C21,14.08 20.12,16.65 18.36,18.39C14.85,21.87 9.15,21.87 5.64,18.39C2.14,14.92 2.11,9.28 5.62,5.81C9.13,2.34 14.76,2.34 18.27,5.81L21,3V10.12M12.5,8V12.25L16,14.33L15.28,15.54L11,13V8H12.5Z",
}


# Seite "Hotends ausrichten in Z" (statisch, spricht mit dem Moonraker des jeweiligen Druckers).
# Sie kommt in jede Mainsail-Seite von nginx (auch die von rf-multi) und ins Menue jedes Druckers mit
# zwei Hotends. Der Link traegt den Web-Port des Druckers (?web=81), damit die Seite auch dann den
# richtigen Drucker steuert, wenn Mainsail ueber die Druckerauswahl auf einen anderen Drucker umgeschaltet
# ist. Die Seite selbst erklaert, ob die Hotends einzeln loesbar sind (RF2000 v2) oder nicht (RF2000).
HOTEND_DIR = "/usr/share/rf-update-hotend/"
HOTEND_BEGIN = "    # BEGIN rf-hotend\n"
HOTEND_END = "    # END rf-hotend\n"
HOTEND_BLOCK = HOTEND_BEGIN + """    location = /hotend { return 302 /hotend/; }

    location ^~ /hotend/ {
        alias %s;
    }
""" % HOTEND_DIR + HOTEND_END + "\n"
HOTEND_HREF = "/hotend/"
HOTEND_ITEM = {
    "title": "Hotends ausrichten",
    "href": HOTEND_HREF,
    "target": "_self",
    "position": 94,
    "icon": "M7,2V4H8V18A4,4 0 0,0 12,22A4,4 0 0,0 16,18V4H17V2H7M11,16C10.4,16 10,15.6 10,15C10,14.4 10.4,14 11,14C11.6,14 12,14.4 12,15C12,15.6 11.6,16 11,16M13,12C12.4,12 12,11.6 12,11C12,10.4 12.4,10 13,10C13.6,10 14,10.4 14,11C14,11.6 13.6,12 13,12M14,7H10V4H14V7Z",
}


# Einheit der DMS-Anzeige in Mainsail (Sonstiges): Mainsail schreibt bei Objekten "load_cell" fest "g"
# hinter den Wert. nginx ersetzt die Stelle beim Ausliefern, dann nimmt Mainsail die Einheit aus Klipper
# ("unit": "F" fuer die Kraft der Load Cell, "µm" fuer Sense Offset). Mainsails Dateien bleiben unveraendert.
# Passt der Text nach einem Mainsail-Update nicht mehr, ersetzt nginx nichts und es steht wieder "g" da.
UNITS_BEGIN = "    # BEGIN rf-units\n"
UNITS_END = "    # END rf-units\n"
UNITS_BLOCK = UNITS_BEGIN + """    sub_filter_types application/javascript text/javascript;
    sub_filter 'value:(r=a.force_g)==null?NaN:r,unit:`g`}' 'value:(r=a.force_g)==null?NaN:r,unit:`unit`in a?a.unit:`g`}';
    sub_filter_once on;
""" + UNITS_END + "\n"


def strip_units(text):
    return re.sub(re.escape(UNITS_BEGIN) + r".*?" + re.escape(UNITS_END) + r"\n?", "", text, flags=re.S)


def install_units_nginx():
    marker = "    location / {\n"
    def change(text):
        text = strip_units(text)
        return text.replace(marker, UNITS_BLOCK + marker, 1) if text.count(marker) == 1 else text
    for path in mainsail_sites():
        edit_site(path, change)


def remove_units_nginx():
    for path in mainsail_sites():
        edit_site(path, strip_units)


def strip_hotend(text):
    return re.sub(re.escape(HOTEND_BEGIN) + r".*?" + re.escape(HOTEND_END) + r"\n?", "", text, flags=re.S)


def mainsail_sites():
    return sorted(p for p in glob.glob("/etc/nginx/sites-available/mainsail*") if os.path.isfile(p))


def edit_site(path, change):
    with open(path) as f:
        old_text = f.read()
    new_text = change(old_text)
    if new_text == old_text:
        return
    with open(path, "w") as f:
        f.write(new_text)
    if subprocess.run(["nginx", "-tq"]).returncode:
        with open(path, "w") as f:
            f.write(old_text)
        print("nginx-Pruefung fehlgeschlagen, %s unveraendert." % path)
        return
    subprocess.run(["systemctl", "reload", "nginx"])


def install_hotend_nginx():
    marker = "    location / {\n"
    def change(text):
        text = strip_hotend(text)
        return text.replace(marker, HOTEND_BLOCK + marker, 1) if text.count(marker) == 1 else text
    for path in mainsail_sites():
        edit_site(path, change)


def remove_hotend_nginx():
    for path in mainsail_sites():
        edit_site(path, strip_hotend)


def data_dirs(user):
    home = pwd.getpwnam(user).pw_dir
    dirs = [home + "/printer_data"] + sorted(glob.glob(home + "/printer_*_data"))
    return [d for d in dirs if os.path.isdir(d + "/config")]


def needs_hotend(data):
    """Drucker mit zwei Hotends ([extruder1] in der printer.cfg)."""
    try:
        with open(data + "/config/printer.cfg", encoding="utf-8", errors="replace") as f:
            text = f.read().split("\n#*# <")[0]
    except OSError:
        return False
    return bool(re.search(r"(?m)^\[extruder1\]", text))


def moonraker_port(data):
    try:
        with open(data + "/config/moonraker.conf", encoding="utf-8", errors="replace") as f:
            text = f.read()
    except OSError:
        return 7125
    m = re.search(r"(?ms)^\[server\][ \t]*$(.*?)(?=^\[|\Z)", text)
    v = m and re.search(r"(?m)^port[ \t]*[:=][ \t]*(\d+)", m.group(1))
    return int(v.group(1)) if v else 7125


def web_ports():
    """Moonraker-Port -> Web-Port (listen) der Mainsail-Seite in nginx, die zu ihm fuehrt."""
    upstreams = {}
    texts = {}
    for path in mainsail_sites() + glob.glob("/etc/nginx/conf.d/*.conf"):
        try:
            with open(path) as f:
                texts[path] = f.read()
        except OSError:
            continue
        for name, body in re.findall(r"(?ms)^upstream[ \t]+(\S+)[ \t]*\{(.*?)\}", texts[path]):
            port = re.search(r"server[ \t]+[^:;\s]+:(\d+)", body)
            if port:
                upstreams[name] = int(port.group(1))
    result = {}
    for path in mainsail_sites():
        text = texts.get(path, "")
        listen = re.search(r"(?m)^[ \t]*listen[ \t]+(\d+)", text)
        up = re.search(r"proxy_pass[ \t]+http://([\w.-]+)/websocket", text)
        if listen and up and up.group(1) in upstreams:
            result.setdefault(upstreams[up.group(1)], int(listen.group(1)))
    return result


def is_hotend_item(item):
    return str(item.get("href", "")).startswith(HOTEND_HREF)


def install_hotend_navi(user):
    ports = web_ports()
    for data in data_dirs(user):
        theme, path = data + "/config/.theme", data + "/config/.theme/navi.json"
        items = [i for i in read_navi(path) if not is_hotend_item(i)]
        if needs_hotend(data):
            if not os.path.isdir(theme):
                os.makedirs(theme)
                shutil.chown(theme, user, user)
            item = dict(HOTEND_ITEM)
            web = ports.get(moonraker_port(data))
            if web:
                item["href"] = "%s?web=%d" % (HOTEND_HREF, web)
            write_navi(path, items + [item], user)
        elif os.path.exists(path) and len(items) != len(read_navi(path)):
            write_navi(path, items, user)


def remove_hotend_navi(user):
    for data in data_dirs(user):
        path = data + "/config/.theme/navi.json"
        if not os.path.exists(path):
            continue
        items = [i for i in read_navi(path) if not is_hotend_item(i)]
        if len(items) != len(read_navi(path)):
            write_navi(path, items, user)


def strip_nginx(text):
    text = re.sub(re.escape(BEGIN) + r".*?" + re.escape(END) + r"\n?", "", text, flags=re.S)
    # Eintraege einer aelteren Installation ohne Markierung
    text = re.sub(r"    location = /update \{[^}]*\}\n+", "", text)
    text = re.sub(r"    location \^~ /update/ \{[^}]*\}\n+", "", text)
    return text


def write_nginx(new_text):
    if not os.path.exists(NGINX):
        return
    with open(NGINX) as f:
        old_text = f.read()
    if new_text(old_text) == old_text:
        return
    with open(NGINX, "w") as f:
        f.write(new_text(old_text))
    if subprocess.run(["nginx", "-tq"]).returncode:
        with open(NGINX, "w") as f:
            f.write(old_text)
        sys.exit("nginx-Pruefung fehlgeschlagen, Aenderung zurueckgenommen.")
    subprocess.run(["systemctl", "reload", "nginx"])


def install_nginx():
    marker = "    location / {\n"
    def change(text):
        text = strip_nginx(text)
        if text.count(marker) != 1:
            sys.exit("nginx: Einfuegestelle in %s nicht eindeutig." % NGINX)
        return text.replace(marker, BLOCK + marker)
    write_nginx(change)


def navi_paths(user):
    home = pwd.getpwnam(user).pw_dir
    theme = home + "/printer_data/config/.theme"
    return theme, theme + "/navi.json"


def read_navi(path):
    try:
        with open(path) as f:
            items = json.load(f)
        return items if isinstance(items, list) else []
    except (OSError, ValueError):
        return []


def write_navi(path, items, user):
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        json.dump(items, f, indent=2)
        f.write("\n")
    shutil.chown(tmp, user, user)
    os.chmod(tmp, 0o644)
    os.replace(tmp, path)


def install_navi(user):
    theme, path = navi_paths(user)
    if not os.path.isdir(theme):
        os.makedirs(theme)
        shutil.chown(theme, user, user)
    items = [i for i in read_navi(path) if i.get("href") != HREF]
    write_navi(path, items + [NAVI_ITEM], user)


def remove_navi(user):
    theme, path = navi_paths(user)
    if not os.path.exists(path):
        return
    items = [i for i in read_navi(path) if i.get("href") != HREF]
    if items:
        write_navi(path, items, user)
    else:
        os.remove(path)
        try:
            os.rmdir(theme)
        except OSError:
            pass


def main():
    action, user = sys.argv[1], sys.argv[2]
    if action == "install":
        updates.install_folder(user, FOLDER, SEED)
        install_nginx()
        install_navi(user)
        install_hotend_nginx()
        install_hotend_navi(user)
        install_units_nginx()
        updates.register(user, MARKER, TITLE, FOLDER)
    elif action == "hotend":
        # Nur "Hotends ausrichten" neu einrichten (3DArtmaker-upgrade, Installer, rf-multi):
        # jeder Drucker mit [extruder1] bekommt den Menuepunkt mit seinem Web-Port, andere verlieren ihn.
        install_hotend_nginx()
        install_hotend_navi(user)
        install_units_nginx()
    elif action == "remove":
        write_nginx(strip_nginx)
        remove_navi(user)
        remove_hotend_nginx()
        remove_hotend_navi(user)
        remove_units_nginx()
        updates.unregister(user, MARKER)
        updates.remove_folder(user, FOLDER)
    else:
        sys.exit("Unbekannte Aktion: " + action)


if __name__ == "__main__":
    main()
