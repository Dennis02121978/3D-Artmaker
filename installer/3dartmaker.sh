#!/bin/bash
# 3D-Artmaker Installer fuer Renkforce RF1000 / RF2000 / RF2000 v2
# Klipper auf Raspberry Pi oder MKS SKIPR.
#
#   bash 3dartmaker-install.sh            Fragen wie im Config Creator, Config erzeugen und installieren
#   3DArtmaker-upgrade                    alle 3D-Artmaker-Pakete auf den neuesten Stand
#   bash 3dartmaker-install.sh befehle    nur die Befehle 3DArtmaker-upgrade/-install wieder anlegen
#   Optionen: --probe (nur zeigen, nichts aendern), --text (ohne Dialogfenster), --ja (alle Fragen mit Ja)
#             --neu (komplett neu einrichten: Config neu erzeugen, gespeicherte Eingaben nicht vorschlagen)
#
# Repo: https://github.com/Dennis02121978/3D-Artmaker
set -uo pipefail

VERSION="dev"
REPO="Dennis02121978/3D-Artmaker"
KLIPPER_FORK="https://github.com/Dennis02121978/klipper.git"
CREATOR_URL="https://3d-artmaker.de/config-creator.php"
LIBDIR="/usr/local/lib/3dartmaker"
STATE="/etc/3dartmaker/installer.conf"
STATE_DIR="/etc/3dartmaker"
OUR_PACKAGES="rf-update rf-multi rf-bootlogo rf-terminal skipr-update skipr-filament skipr-bootlogo"
TITLE="3D-Artmaker Installer"

PROBE=0; TEXT=0; YES=0; NEU=0; MODE=install
ARGS=("$@")
case "$(basename "$0")" in *upgrade*) MODE=upgrade ;; esac
for a in "$@"; do
    case "$a" in
        upgrade) MODE=upgrade ;;
        install) MODE=install ;;
        befehle|commands) MODE=commands ;;
        --probe|--dry-run) PROBE=1 ;;
        --text) TEXT=1 ;;
        --ja|--yes|-y) YES=1 ;;
        --neu|--reset) NEU=1 ;;
        --version) echo "$VERSION"; exit 0 ;;
        -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "Unbekannte Option: $a" >&2; exit 2 ;;
    esac
done

case "${LC_ALL:-}${LANG:-}" in *UTF-8*|*utf8*|*UTF8*) ;; *) export LC_ALL=C.UTF-8 ;; esac
[ -t 0 ] && [ -t 1 ] && command -v whiptail >/dev/null && [ "$TEXT" = 0 ] && UI=whiptail || UI=text

WORK=$(mktemp -d /tmp/3dartmaker.XXXXXX)
trap 'rm -rf "$WORK"; [ "${FANCY:-0}" = 1 ] && tput cnorm 2>/dev/null' EXIT
# Wird der Installer mit sudo gestartet, gehoeren Protokoll und Sicherungen trotzdem dem Benutzer
RUSER=${SUDO_USER:-$(id -un)}
RHOME=$(getent passwd "$RUSER" | cut -d: -f6); RHOME=${RHOME:-$HOME}
LOG="$RHOME/3dartmaker-install.log"
touch "$LOG" 2>/dev/null && [ "$(id -u)" = 0 ] && chown "$RUSER": "$LOG" 2>/dev/null
STAMP=$(date +%Y%m%d_%H%M%S)

# ---------------------------------------------------------------- Ausgabe
# Im Terminal farbig mit Symbolen, Ladebalken und Logo, sonst (Protokoll, Pipe) reiner Text.
FANCY=0; [ -t 1 ] && [ "${TERM:-dumb}" != dumb ] && FANCY=1
if [ "$FANCY" = 1 ]; then
    B=$'\e[1m'; N=$'\e[0m'; G=$'\e[38;5;78m'; Y=$'\e[38;5;221m'; R=$'\e[38;5;203m'
    A=$'\e[38;5;75m'; A2=$'\e[38;5;33m'; GR=$'\e[38;5;245m'
else B=; N=; G=; Y=; R=; A=; A2=; GR=; fi
CHK=(); CAPTURE=0
logline() { printf '%s %s\n' "$(date '+%F %T')" "$*" | sed $'s/\e\\[[0-9;]*m//g' >> "$LOG"; }
say()  { echo "$*"; logline "$*"; }
ok()   { say "  ${G}✔${N} $*"; [ "$CAPTURE" = 1 ] && CHK+=("✔ $*"); return 0; }
warn() { say "  ${Y}!${N} ${Y}$*${N}"; [ "$CAPTURE" = 1 ] && CHK+=("! $*"); return 0; }
info() { say "  $*"; [ "$CAPTURE" = 1 ] && CHK+=("$*"); return 0; }
fail() { [ "$FANCY" = 1 ] && printf '\r\e[K'; say "  ${R}✘ $*${N}"; exit 1; }
hint() { say "  ${GR}$*${N}"; }   # kurze Erklaerung unter einer Ueberschrift
term_w() { local c; c=$(tput cols 2>/dev/null || echo 80); [[ "$c" =~ ^[0-9]+$ ]] || c=80; [ "$c" -gt 76 ] && c=76; echo "$c"; }
repeat() { local i; for ((i = 0; i < $2; i++)); do printf '%s' "$1"; done; }
head1() {
    logline "== $* =="
    if [ "$FANCY" = 1 ]; then
        local t="$*" n; n=$(( $(term_w) - ${#t} - 4 )); [ "$n" -lt 3 ] && n=3
        printf '\n%s━━ %s%s%s %s%s\n' "$A2" "$N$B" "$t" "$N$A2" "$(repeat ━ "$n")" "$N"
    else echo; echo "== $* =="; fi
}
# Fortschrittsbalken in einer Zeile: bar Prozent Text
bar() {
    [ "$FANCY" = 1 ] || return 0
    local p=${1:-0} t=${2:-} w=24 f; [[ "$p" =~ ^[0-9]+$ ]] || p=0; [ "$p" -gt 100 ] && p=100
    f=$(( p * w / 100 )); local m=$(( $(term_w) - w - 12 )); [ "${#t}" -gt "$m" ] && t="${t:0:$((m - 1))}…"
    printf '\r\e[K%*s%s%s%s%s%s %3d %%  %s' "${BAR_IND:-2}" "" "$A" "$(repeat █ "$f")" "$GR" "$(repeat ░ $((w - f)))" "$N" "$p" "$t"
}
bar_done() { [ "$FANCY" = 1 ] && printf '\r\e[K'; return 0; }
SPIN=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
# Befehl mit Drehsymbol und Sekunden ausfuehren, seine Ausgabe geht ins Protokoll: spin Text Befehl …
spin() {
    local text="$1" pid rc i=0 t0=$SECONDS; shift
    logline "\$ $*"
    if [ "$FANCY" != 1 ]; then say "  $text …"; "$@" >>"$LOG" 2>&1 </dev/null; return; fi
    "$@" >>"$LOG" 2>&1 </dev/null &
    pid=$!
    tput civis 2>/dev/null
    while kill -0 "$pid" 2>/dev/null; do
        printf '\r\e[K  %s%s%s %s %s%d s%s' "$A" "${SPIN[i++ % 10]}" "$N" "$text" "$GR" $((SECONDS - t0)) "$N"
        sleep 0.12
    done
    wait "$pid"; rc=$?
    printf '\r\e[K'; tput cnorm 2>/dev/null
    return "$rc"
}
# Rahmen mit Abschlusstext: box Zeile …
box() {
    local l w=0
    for l in "$@"; do [ "${#l}" -gt "$w" ] && w=${#l}; done
    for l in "$@"; do logline "$l"; done
    if [ "$FANCY" != 1 ]; then echo; printf '%s\n' "$@"; return 0; fi
    printf '\n  %s╭%s╮%s\n' "$A2" "$(repeat ─ $((w + 4)))" "$N"
    for l in "$@"; do printf '  %s│%s  %s%*s  %s│%s\n' "$A2" "$N" "$l" $((w - ${#l})) "" "$A2" "$N"; done
    printf '  %s╰%s╯%s\n' "$A2" "$(repeat ─ $((w + 4)))" "$N"
}

center() {   # Text (fuer die Laenge) und Ausgabe, mittig im ganzen Fenster
    local w; w=$(tput cols 2>/dev/null || echo 80); [[ "$w" =~ ^[0-9]+$ ]] || w=80
    printf '%*s%s\n' $(( (w - ${#1}) / 2 > 0 ? (w - ${#1}) / 2 : 0 )) "" "$2"
}
logo_show() {   # Untertitel
    logline "3D-Artmaker Installer $VERSION: $1"
    [ "$FANCY" = 1 ] || { echo "3D-Artmaker Installer $VERSION – $1"; return 0; }
    printf '\e[H\e[2J'
    local t="3D-Artmaker Installer  ·  Version $VERSION"
    echo; center "$t" "${B}${A}3D-Artmaker${N}${B} Installer${N}  ${GR}·  Version $VERSION${N}"
    center "$1" "${GR}$1${N}"
}
# Kurzer Ladebalken nach der Kopfzeile
splash_bar() {
    [ "$FANCY" = 1 ] || return 0
    local p cols; cols=$(tput cols 2>/dev/null || echo 80); [[ "$cols" =~ ^[0-9]+$ ]] || cols=80
    BAR_IND=$(( (cols - 32 - ${#1}) / 2 )); [ "$BAR_IND" -lt 2 ] && BAR_IND=2
    echo; tput civis 2>/dev/null
    for p in 0 8 17 29 41 55 68 79 90 100; do bar "$p" "$1"; sleep 0.08; done
    bar_done; tput cnorm 2>/dev/null; BAR_IND=2
}

# Fuehrt einen Befehl aus, im Probelauf wird er nur angezeigt.
run() {
    if [ "$PROBE" = 1 ]; then say "  [Probe] $*"; return 0; fi
    echo "$(date '+%F %T') \$ $*" >> "$LOG"
    "$@" 2>&1 | tee -a "$LOG"
    return "${PIPESTATUS[0]}"
}
srun() { run sudo "$@"; }
# apt als eigener systemd-Auftrag: Bricht die Sitzung ab (SSH, System Terminal in Mainsail),
# laeuft die Installation trotzdem sauber zu Ende. Die Ausgabe geht in eine Datei (kein Abbruch
# durch eine geschlossene Sitzung) und wird hier live mitgelesen.
sapt() {
    if [ "$PROBE" = 1 ]; then say "  [Probe] sudo $*"; return 0; fi
    if ! command -v systemd-run >/dev/null || [ ! -d /run/systemd/system ]; then
        srun env DEBIAN_FRONTEND=noninteractive "$@"; return
    fi
    local u="3dartmaker-apt-$STAMP-$RANDOM" out rc pos=0 st prog=0 last kind pkg pct desc i=0 t0=$SECONDS
    local cmd=("$@")
    # Im Terminal: Fortschritt von apt selbst (APT::Status-Fd) als Balken, die Meldungen gehen ins Protokoll
    if [ "$FANCY" = 1 ] && [ "$1" = apt-get ]; then prog=1; cmd=("$1" -o APT::Status-Fd=1 "${@:2}"); fi
    out=$(sudo mktemp /var/log/3dartmaker-apt.XXXXXX) || { srun env DEBIAN_FRONTEND=noninteractive "$@"; return; }
    sudo chmod 644 "$out"
    echo "$(date '+%F %T') \$ $* (systemd: $u)" >> "$LOG"
    sudo systemd-run --quiet --collect --unit="$u" --setenv=DEBIAN_FRONTEND=noninteractive /bin/sh -c \
        'o="$1"; shift; "$@" >>"$o" 2>&1; echo $? >"$o.rc"' sh "$out" "${cmd[@]}" || { sudo rm -f "$out"; return 1; }
    [ "$prog" = 1 ] && tput civis 2>/dev/null
    while :; do
        st=0; [ -e "$out.rc" ] && st=1
        if [ "$prog" = 1 ]; then
            tail -c +$((pos + 1)) "$out" >> "$LOG"; pos=$(stat -c %s "$out")
            last=$(grep -a '^\(pm\|dl\)status:' "$out" | tail -1)
            if [ -n "$last" ]; then
                IFS=: read -r kind pkg pct desc <<< "$last"
                case "$kind" in dlstatus) desc="Laden: $desc" ;; *) desc="${pkg}: $desc" ;; esac
                bar "${pct%%.*}" "$desc"
            else printf '\r\e[K  %s%s%s Wird vorbereitet %s%d s%s' "$A" "${SPIN[i++ % 10]}" "$N" "$GR" $((SECONDS - t0)) "$N"; fi
        else
            tail -c +$((pos + 1)) "$out" | tee -a "$LOG"; pos=$(stat -c %s "$out")
        fi
        [ "$st" = 1 ] && break
        systemctl is-active --quiet "$u" || [ -e "$out.rc" ] || { sleep 1; [ -e "$out.rc" ] || break; }
        if [ "$prog" = 1 ]; then sleep 0.3; else sleep 1; fi
    done
    rc=$(cat "$out.rc" 2>/dev/null || echo 1)
    if [ "$prog" = 1 ]; then
        bar_done; tput cnorm 2>/dev/null
        # Bei einem Fehler die letzten Meldungen von apt zeigen
        [ "$rc" = 0 ] || grep -av '^\(pm\|dl\|media\)status:' "$out" | tail -15 | sed 's/^/    /'
    fi
    sudo rm -f "$out" "$out.rc"
    return "$rc"
}
# Laeuft der Installer im System Terminal von Mainsail (ttyd)?
in_web_terminal() {
    local p=$$ c
    while [ "${p:-1}" -gt 1 ]; do
        c=$(ps -o comm= -p "$p" 2>/dev/null); [ "$c" = ttyd ] && return 0
        p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')
    done
    return 1
}
# Arbeiten an Dateien des Klipper-Benutzers (git, pip, Config, Sicherungen) als dieser Benutzer
as_user() { if [ "$(id -u)" = 0 ] && [ -n "$KUSER" ] && [ "$KUSER" != root ]; then sudo -u "$KUSER" -H "$@"; else "$@"; fi; }
urun() { run as_user "$@"; }

# ---------------------------------------------------------------- Dialoge
# Dialogfenster mit whiptail, sonst einfache Textfragen.
W_H=22; W_W=76
# Farben wie Mainsail mit 3D-Artmaker Design: dunkel, blauer Rahmen, tuerkis markiert
export NEWT_COLORS='
root=white,black
roottext=brightcyan,black
border=brightblue,black
window=white,black
shadow=black,black
title=brightcyan,black
textbox=white,black
acttextbox=black,brightcyan
button=white,blue
actbutton=black,brightcyan
compactbutton=lightgray,black
listbox=white,black
actlistbox=black,brightcyan
sellistbox=brightcyan,black
actsellistbox=black,brightcyan
checkbox=white,black
actcheckbox=black,brightcyan
entry=white,blue
disentry=gray,black
label=white,black
helpline=black,brightcyan
emptyscale=,gray
fullscale=,brightblue
'
wt() { whiptail --backtitle "3D-Artmaker Installer $VERSION  ·  Pfeiltasten, Leertaste, Enter" "$@"; }

ui_head() {  # Titel Text: Frage im Textmodus
    echo; printf '  %s▸%s %s%s%s\n' "$A" "$N" "$B" "$1" "$N"
    printf '%b\n' "$2" | sed 's/^/    /'
}

ui_msg() {   # Titel Text
    if [ "$UI" = whiptail ]; then wt --title "$1" --ok-button "Weiter" --msgbox "$2" $W_H $W_W
    else ui_head "$1" "$2"; [ "$YES" = 1 ] || { printf "  %sWeiter mit Enter …%s " "$A" "$N"; read -r _; }; fi
}

ui_yesno() { # Titel Text [nein] -> 0 = ja
    if [ "$YES" = 1 ]; then [ "${3:-}" = nein ] && return 1 || return 0; fi
    if [ "$UI" = whiptail ]; then
        if [ "${3:-}" = nein ]; then wt --title "$1" --defaultno --yes-button "Ja" --no-button "Nein" --yesno "$2" $W_H $W_W
        else wt --title "$1" --yes-button "Ja" --no-button "Nein" --yesno "$2" $W_H $W_W; fi
        return $?
    fi
    local d="J/n"; [ "${3:-}" = nein ] && d="j/N"
    ui_head "$1" "$2"; printf "  %sAntwort [%s]:%s " "$A" "$d" "$N"; read -r a
    case "${a:-x}" in j|J|ja|Ja|y|Y) return 0 ;; n|N|nein|Nein) return 1 ;; esac
    [ "${3:-}" = nein ] && return 1 || return 0
}

ui_menu() {  # Titel Text Vorgabe tag text tag text …  -> Auswahl auf stdout
    local t="$1" x="$2" def="$3"; shift 3
    if [ "$YES" = 1 ]; then echo "$def"; return 0; fi
    if [ "$UI" = whiptail ]; then
        local lh=$(( $# / 2 )); [ "$lh" -gt 10 ] && lh=10
        wt --title "$t" --notags --default-item "$def" --ok-button "Weiter" --cancel-button "Abbrechen" \
            --menu "$x" $W_H $W_W "$lh" "$@" 3>&1 1>&2 2>&3 || { echo "__abbruch__"; return 1; }
        return 0
    fi
    local tags=() i=1 a
    ui_head "$t" "$x" >&2
    while [ $# -gt 0 ]; do
        tags+=("$1"); local m=" "; [ "$1" = "$def" ] && m="*"
        printf "  %s%d) %s\n" "$m" "$i" "$2" >&2; shift 2; i=$((i+1))
    done
    printf "  %sNummer [Enter = *]:%s " "$A" "$N" >&2; read -r a
    if [ -z "$a" ]; then echo "$def"
    elif [[ "$a" =~ ^[0-9]+$ ]] && [ "$a" -ge 1 ] && [ "$a" -le ${#tags[@]} ]; then echo "${tags[$((a-1))]}"
    else echo "$def"; fi
}

ui_check() { # Titel Text tag text on|off …  -> ausgewaehlte Tags, durch Leerzeichen getrennt
    local t="$1" x="$2"; shift 2
    if [ "$YES" = 1 ]; then
        local out=""; while [ $# -gt 0 ]; do [ "$3" = on ] && out="$out $1"; shift 3; done; echo "$out"; return 0
    fi
    if [ "$UI" = whiptail ]; then
        wt --title "$t" --separate-output --ok-button "Weiter" --cancel-button "Abbrechen" \
            --checklist "$x\n\nLeertaste = an/aus, Enter = weiter" $W_H $W_W 8 "$@" 3>&1 1>&2 2>&3 | tr '\n' ' ' \
            || { echo "__abbruch__"; return 1; }
        return 0
    fi
    local out="" a
    ui_head "$t" "$x" >&2
    while [ $# -gt 0 ]; do
        local d="j/N"; [ "$3" = on ] && d="J/n"
        printf "  %-16s %s [%s] " "$1" "$2" "$d" >&2; read -r a
        case "${a:-x}" in j|J|y|Y) out="$out $1" ;; n|N) ;; *) [ "$3" = on ] && out="$out $1" ;; esac
        shift 3
    done
    echo "$out"
}

ui_input() {  # Titel Text Vorgabe -> Eingabe auf stdout (Abbrechen = Vorgabe, Rueckgabe 1)
    if [ "$YES" = 1 ]; then echo "$3"; return 0; fi
    if [ "$UI" = whiptail ]; then
        wt --title "$1" --ok-button "OK" --cancel-button "Zurück" --inputbox "$2" $W_H $W_W "$3" 3>&1 1>&2 2>&3 \
            || { echo "$3"; return 1; }
        return 0
    fi
    local a
    { ui_head "$1" "$2"; printf "  %sEingabe [%s]:%s " "$A" "$3" "$N"; } >&2
    read -r a; echo "${a:-$3}"
}

abort_if() { [ "$1" = "__abbruch__" ] && { say "  Abgebrochen. Es wurde nichts weiter geändert."; exit 0; }; }

# ---------------------------------------------------------------- Hilfen
need_sudo() {
    [ "$PROBE" = 1 ] && return 0
    [ "$(id -u)" = 0 ] && return 0
    sudo -n true 2>/dev/null && return 0
    say "  Für die Installation braucht der Installer Administratorrechte (sudo)."
    if ! { : </dev/tty; } 2>/dev/null && [ -t 0 ]; then
        # Kein steuerndes Terminal (System-Terminal-Menue bis 1.7.35 lief per "su -c"): sudo kann
        # dann nicht selbst fragen. Passwort hier ohne Echo lesen und ueber stdin weitergeben.
        local pw rc
        IFS= read -rsp "  [sudo] Passwort für $(id -un): " pw; echo
        printf '%s\n' "$pw" | sudo -S -p "" -v 2>/dev/null; rc=$?; unset pw
        [ "$rc" = 0 ] || fail "Ohne sudo geht es nicht (Passwort falsch?)."
        return 0
    fi
    sudo -v || fail "Ohne sudo geht es nicht."
}

gh_latest() {  # Repo -> Tag der neuesten Version
    local t
    t=$(curl -fsSL --max-time 20 "https://api.github.com/repos/$1/releases/latest" 2>/dev/null \
        | python3 -c 'import json,sys; print(json.load(sys.stdin)["tag_name"])' 2>/dev/null)
    # Ohne API (Limit 60 Anfragen pro Stunde erreicht): Weiterleitung von releases/latest auf .../tag/vX
    [ -n "$t" ] || t=$(curl -fsSI --max-time 20 "https://github.com/$1/releases/latest" 2>/dev/null \
        | sed -n 's#^[Ll]ocation:.*/releases/tag/\([^[:space:]]*\).*#\1#p' | tail -1)
    [ -n "$t" ] && echo "$t"
}

fetch() {      # URL Ziel
    curl -fsSL --retry 3 --max-time 300 -o "$2" "$1"
}

pkg_version() { dpkg-query -W -f='${Version}' "$1" 2>/dev/null || true; }
pkg_installed() { [ "$(dpkg-query -W -f='${Status}' "$1" 2>/dev/null)" = "install ok installed" ]; }

state_get() { [ -f "$STATE" ] && sed -n "s/^$1=//p" "$STATE" | tail -1; }
state_set() {
    [ "$PROBE" = 1 ] && { say "  [Probe] $STATE: $1=$2"; return; }
    sudo mkdir -p "$(dirname "$STATE")"
    { [ -f "$STATE" ] && grep -v "^$1=" "$STATE"; echo "$1=$2"; } > "$WORK/state"
    sudo install -m 644 "$WORK/state" "$STATE"
}

printer_busy() {  # Moonraker-Port -> 0 = Drucker arbeitet (Druck, Pause, laufender Befehl wie Matrix Scan, Heizung an)
    # Grund steht danach in BUSY_WHY. Ein Neustart von Klipper mitten in einem Befehl oder bei
    # eingeschalteter Heizung bricht ab und kann die Platine in den Shutdown bringen.
    BUSY_WHY=$(python3 -c '
import json, sys, urllib.request
base = "http://127.0.0.1:%s/printer/objects/" % sys.argv[1]
def get(q):
    with urllib.request.urlopen(base + q, timeout=3) as r:
        return json.load(r)["result"]
try:
    st = get("query?print_stats=state&idle_timeout=state&heaters=available_heaters")["status"]
except Exception:
    sys.exit(0)
ps = st.get("print_stats", {}).get("state")
if ps in ("printing", "paused"):
    print("Druck" if ps == "printing" else "Druck pausiert"); sys.exit(0)
if st.get("idle_timeout", {}).get("state") == "Printing":
    print("ein Befehl läuft, z. B. Matrix Scan"); sys.exit(0)
heaters = st.get("heaters", {}).get("available_heaters", [])
if heaters:
    try:
        hs = get("query?" + "&".join("%s=target" % h.replace(" ", "%20") for h in heaters))["status"]
    except Exception:
        hs = {}
    on = [h for h in heaters if (hs.get(h) or {}).get("target", 0) > 0]
    if on:
        print("Heizung an: " + ", ".join(on))
' "${1:-7125}" 2>/dev/null)
    [ -n "$BUSY_WHY" ]
}

# ---------------------------------------------------------------- Systempruefung
DEVICE=""; DEVICE_NAME=""; OS_NAME=""; ARCH=""
HAS_KLIPPER=0; HAS_MOONRAKER=0; HAS_MAINSAIL=0; KUSER=""; KHOME=""; FORK=0
FTDI_PORTS=(); STM_PORTS=(); HAS_SPI_LCD=0; HAS_ST7796=0; UPGRADABLE=0

detect() {
    OS_NAME=$( . /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-unbekannt}")
    ARCH=$(dpkg --print-architecture 2>/dev/null || uname -m)
    local model=""
    [ -r /proc/device-tree/model ] && model=$(tr -d '\0' < /proc/device-tree/model)
    if [[ "$model" == Raspberry* ]]; then DEVICE=pi; DEVICE_NAME="$model"
    elif [ -f /etc/armbian-release ] || [[ "$model" == *[Mm]akerbase* ]] || [[ "$model" == *SKIPR* ]] || [[ "$model" == *rk3328* ]]; then
        DEVICE=skipr; DEVICE_NAME="${model:-Armbian} (MKS SKIPR)"
    else DEVICE=other; DEVICE_NAME="${model:-$(uname -m)}"; fi

    systemctl cat klipper.service >/dev/null 2>&1 && HAS_KLIPPER=1
    systemctl cat moonraker.service >/dev/null 2>&1 && HAS_MOONRAKER=1
    [ -f /etc/nginx/sites-available/mainsail ] && HAS_MAINSAIL=1
    KUSER=$(systemctl show -p User --value klipper.service 2>/dev/null || true)
    [ -n "$KUSER" ] || KUSER=$(id -un)
    KHOME=$(getent passwd "$KUSER" | cut -d: -f6)
    [[ "$(as_user git -C "$KHOME/klipper" remote get-url origin 2>/dev/null)" == *Dennis02121978/klipper* ]] && FORK=1

    local p
    for p in /dev/serial/by-id/*; do
        [ -e "$p" ] || continue
        case "$p" in *FTDI*|*FT232*) FTDI_PORTS+=("$p") ;; *stm32*|*Klipper*) STM_PORTS+=("$p") ;; esac
    done
    ls /dev/fb1 >/dev/null 2>&1 && HAS_SPI_LCD=1
    grep -qs fb_st7796 /proc/modules /etc/modules-load.d/* 2>/dev/null && HAS_ST7796=1
    return 0
}

check_system() {
    head1 "Systemprüfung"
    detect
    CAPTURE=1
    info "Gerät:   $DEVICE_NAME"
    info "System:  $OS_NAME ($ARCH)"
    case "$ARCH" in arm64|armhf|amd64) ok "Architektur wird unterstützt" ;; *) warn "Architektur $ARCH ist nicht getestet" ;; esac

    if curl -fsI --max-time 10 https://github.com >/dev/null 2>&1; then ok "Internet erreichbar"
    else fail "Keine Verbindung zu github.com. Prüfe Netzwerk und Internet."; fi

    local free; free=$(df -Pm / | awk 'NR==2{print $4}')
    if [ "${free:-0}" -lt 500 ]; then warn "Nur ${free} MB frei auf der Speicherkarte"; else ok "Speicher frei: ${free} MB"; fi

    local missing=() c
    for c in curl python3 git wget; do command -v "$c" >/dev/null || missing+=("$c"); done
    command -v whiptail >/dev/null || missing+=("whiptail")
    if [ ${#missing[@]} -gt 0 ]; then
        warn "Es fehlen Programme: ${missing[*]}"
        if ui_yesno "Fehlende Programme" "Diese Programme fehlen und werden gebraucht:\n\n  ${missing[*]}\n\nJetzt installieren?"; then
            need_sudo; srun apt-get update -qq; srun apt-get install -y "${missing[@]}"
            [ -t 0 ] && [ -t 1 ] && command -v whiptail >/dev/null && [ "$TEXT" = 0 ] && UI=whiptail
        else fail "Ohne diese Programme geht es nicht weiter."; fi
    else ok "Benötigte Programme vorhanden"; fi

    if [ "$PROBE" = 0 ]; then need_sudo; spin "Suche nach Systemupdates" sudo apt-get update -qq || warn "apt-get update meldet einen Fehler (siehe $LOG)"; fi
    UPGRADABLE=$(apt-get -s upgrade 2>/dev/null | grep -c '^Inst ' || true)
    if [ "${UPGRADABLE:-0}" -gt 0 ]; then warn "$UPGRADABLE Systempakete können aktualisiert werden"
    else ok "System ist aktuell"; fi

    [ "$HAS_KLIPPER" = 1 ] && ok "Klipper gefunden (Benutzer $KUSER)" || info "- Klipper: nicht installiert"
    [ "$HAS_MOONRAKER" = 1 ] && ok "Moonraker gefunden" || info "- Moonraker: nicht installiert"
    [ "$HAS_MAINSAIL" = 1 ] && ok "Mainsail gefunden" || info "- Mainsail: nicht installiert"
    [ "$FORK" = 1 ] && ok "Klipper nutzt schon den RF-Fork (Dennis02121978/klipper)"
    [ ${#FTDI_PORTS[@]} -gt 0 ] && ok "Renkforce-Board (ATmega2560) am USB: ${#FTDI_PORTS[@]}"
    [ ${#STM_PORTS[@]} -gt 0 ] && ok "Klipper-Board (STM32) am USB: ${#STM_PORTS[@]}"
    local p v pk=""
    for p in $OUR_PACKAGES; do v=$(pkg_version "$p"); [ -n "$v" ] && pk+=" $p $v,"; done
    [ -n "$pk" ] && info "Installiert:${pk%,}"
    CAPTURE=0
    [ "$UI" = whiptail ] && ui_msg "Systemprüfung" "$(printf '%s\n' "${CHK[@]}")"

    if [ "${UPGRADABLE:-0}" -gt 0 ]; then
        if ui_yesno "Systemupdates" "$UPGRADABLE Pakete des Betriebssystems können aktualisiert werden.\n\nJetzt aktualisieren (apt upgrade)? Das kann einige Minuten dauern.\nWährend eines Drucks besser später machen." nein; then
            if printer_busy; then warn "Der Drucker arbeitet gerade ($BUSY_WHY), das Systemupdate wird übersprungen."
            else need_sudo; sapt apt-get upgrade -y; fi
        fi
    fi
}

# ---------------------------------------------------------------- Auswahl
FW="klipper"; BOARD=""; MODEL=""; EXTR=""; FIL=""; FIL1=""; PKGS=""; CONFIG_CHOICE=""
TARGET_DIR="printer_data"; SERVICE="klipper"; PCOUNT=1; PNUM=1; PNAME=""

choose() {
    local defb=atmega; [ "$DEVICE" = skipr ] && defb=skipr
    BOARD=$(ui_menu "Schritt 1 von 4: Board" "Welches Board steuert deinen Drucker?" "$defb" \
        atmega "Renkforce-Board mit ATmega2560 (original)" \
        skipr  "MKS SKIPR (Umbau, Klipper direkt auf dem Board)") ; abort_if "$BOARD"

    MODEL=$(ui_menu "Schritt 2 von 4: Drucker" "Welcher Drucker?" rf2000 \
        rf1000   "Renkforce RF1000" \
        rf2000   "Renkforce RF2000" \
        rf2000v2 "Renkforce RF2000 v2") ; abort_if "$MODEL"

    if [ "$BOARD" = skipr ]; then
        EXTR=$(ui_menu "Schritt 3 von 4: Extruder" "Welche Extruder hat dein Drucker?" 2in1 \
            2in1   "2in1-Hotend (zwei Extruder, eine Düse)" \
            single "Single Extruder (eine Düse)") ; abort_if "$EXTR"
    else
        EXTR=$(ui_menu "Schritt 3 von 4: Extruder" "Welche Extruder hat dein Drucker?" dual \
            single  "Single Extruder (eine Düse)" \
            dualcar "Single auf Dual-Schlitten (nur linkes Hotend)" \
            dual    "Dual Extruder (zwei Düsen)") ; abort_if "$EXTR"
    fi
    local deff=2.85; [ "$MODEL" = rf2000v2 ] && deff=1.75
    if [ "$EXTR" = dual ]; then
        # Links und rechts kann verschiedenes Filament laufen (z. B. links 2,85 mm, rechts 1,75 mm)
        FIL=$(ui_menu "Schritt 4 von 4: Filament links" "Welcher Filamentdurchmesser am LINKEN Hotend (T0)?" "$deff" \
            1.75 "1,75 mm" \
            2.85 "2,85 mm" \
            3.00 "3,00 mm") ; abort_if "$FIL"
        FIL1=$(ui_menu "Schritt 4 von 4: Filament rechts" "Welcher Filamentdurchmesser am RECHTEN Hotend (T1)?" "$FIL" \
            1.75 "1,75 mm" \
            2.85 "2,85 mm" \
            3.00 "3,00 mm") ; abort_if "$FIL1"
    else
        FIL=$(ui_menu "Schritt 4 von 4: Filament" "Welcher Filamentdurchmesser?" "$deff" \
            1.75 "1,75 mm" \
            2.85 "2,85 mm" \
            3.00 "3,00 mm") ; abort_if "$FIL"
        FIL1=$FIL
    fi
}

fil_text() {   # "1,75 mm" oder bei Dual mit zwei Durchmessern "links 2,85 mm, rechts 1,75 mm"
    if [ "$EXTR" = dual ] && [ -n "$FIL1" ] && [ "$FIL1" != "$FIL" ]; then
        echo "links ${FIL/./,} mm, rechts ${FIL1/./,} mm"
    else
        echo "${FIL/./,} mm"
    fi
}

choose_packages() {
    local term=on; [ "$HAS_MAINSAIL" = 1 ] || term=off
    if [ "$BOARD" = atmega ]; then
        local logo=off multi=off; [ "$HAS_SPI_LCD" = 1 ] && [ "$DEVICE" = pi ] && logo=on
        PKGS=$(ui_check "Pakete" "Was soll installiert werden? (für Raspberry Pi mit Renkforce-Board)" \
            rf-update   "Firmware-Update per Knopfdruck in Mainsail" on \
            rf-terminal "System Terminal in Mainsail (wie SSH)" "$term" \
            rf-bootlogo "Logo beim Start auf dem Pi-Display" "$logo" \
            rf-multi    "Mehrere Drucker an einem Pi" "$multi") ; abort_if "$PKGS"
    else
        local logo=off fil=(); [ "$HAS_ST7796" = 1 ] && logo=on
        # Filament-Anzeige nur beim 2in1-Hotend anbieten
        [ "$EXTR" = 2in1 ] && fil=(skipr-filament "Filament-Anzeige für das 2in1-Hotend" on)
        PKGS=$(ui_check "Pakete" "Was soll installiert werden? (für MKS SKIPR)" \
            skipr-update   "Firmware-Update per Knopfdruck in Mainsail" on \
            rf-terminal    "System Terminal in Mainsail (wie SSH)" "$term" \
            "${fil[@]}" \
            skipr-bootlogo "Logo beim Start auf dem Display" "$logo") ; abort_if "$PKGS"
    fi
}

find_creator_zips() {
    find "$KHOME/$TARGET_DIR/config" "$KHOME/$TARGET_DIR/gcodes" "$KHOME" -maxdepth 1 -type f \
        \( -iname 'klipper-configs*.zip' -o -iname '*config*.zip' \) 2>/dev/null | sort -u | head -8
}

choose_config() {
    choose_target
    local def=gen note=""
    if [ -f "$KHOME/$TARGET_DIR/config/printer.cfg" ]; then
        if [ "$NEU" = 1 ]; then note="\n\nNeu einrichten: Vorgewählt ist „Config erzeugen“ mit den Vorgaben, die alte Config kommt in den Backup-Ordner."
        elif grep -qs '^# Erzeugt mit dem Renkforce' "$KHOME/$TARGET_DIR/config/printer.cfg"; then def=keep
        else note="\n\nDie vorhandene printer.cfg stammt nicht aus dem Config Creator. Behältst du sie, fehlen danach Dateien wie offset_test.cfg (Dual) oder Teile der Makros. Mit „Config erzeugen“ bekommst du alle Dateien, gespeicherte Kalibrierwerte (SAVE_CONFIG) kannst du übernehmen."; fi
    fi
    CONFIG_CHOICE=$(ui_menu "Klipper-Config" "Woher soll die Klipper-Config kommen?\n\nDer Installer kann sie wie der Config Creator erzeugen. Er stellt dazu dieselben Fragen und sichert vorher den ganzen Config-Ordner.\n($CREATOR_URL)$note" "$def" \
        gen     "Config erzeugen (Fragen wie im Config Creator)" \
        creator "ZIP aus dem Config Creator (vorher in Mainsail hochladen)" \
        keep    "Vorhandene Config behalten, nur Fehlendes ergänzen") ; abort_if "$CONFIG_CHOICE"
    protect_printer_cfg
    [ "$CONFIG_CHOICE" = gen ] && ask_config
    return 0
}

# Eine vorhandene printer.cfg wird nur nach ausdruecklichem Ja ersetzt (Vorgabe Nein, auch mit --ja)
protect_printer_cfg() {
    [ "$CONFIG_CHOICE" != keep ] && [ -f "$KHOME/$TARGET_DIR/config/printer.cfg" ] || return 0
    ui_yesno "printer.cfg ist schon da" "In ~/$TARGET_DIR/config gibt es schon eine printer.cfg.\n\nJA: Die Config wird ERSETZT. Alle bisherigen .cfg-Dateien (auch eigene) kommen nach ~/3dartmaker-backup/config-…, danach gibt es nur die neuen Dateien. Gespeicherte Kalibrierwerte (PID, Bettnetz, Z …) kannst du übernehmen. Es bleiben moonraker.conf, mainsail.cfg und die Display-Einstellungen (rf_variables.cfg).\n\nNEIN: Die printer.cfg bleibt erhalten, es wird nur Fehlendes ergänzt (Z-Max-Endstop, Display, LED).\n\nConfig ersetzen?" "$([ "$NEU" = 1 ] || echo nein)" && return 0
    CONFIG_CHOICE=keep
    say "  printer.cfg bleibt erhalten, es wird nur Fehlendes ergänzt."
}

summary_text() {
    local b m e c t
    case "$BOARD" in atmega) b="Renkforce-Board (ATmega2560)" ;; skipr) b="MKS SKIPR" ;; esac
    case "$MODEL" in rf1000) m="RF1000" ;; rf2000) m="RF2000" ;; rf2000v2) m="RF2000 v2" ;; esac
    case "$EXTR" in single) e="Single" ;; dualcar) e="Single auf Dual-Schlitten (X wie Dual)" ;; dual) e="Dual (zwei Düsen)" ;; 2in1) e="2in1-Hotend" ;; esac
    case "$CONFIG_CHOICE" in gen) c="erzeugen wie im Config Creator" ;; creator) c="ZIP aus dem Config Creator" ;; *) c="behalten, nur Fehlendes ergänzen" ;; esac
    t="Drucker:   $m, $e, $(fil_text)\nBoard:     $b\nFirmware:  Klipper\n"
    t+="Pakete:    $(echo ${PKGS:-keine})\nConfig:    $c\n"
    [ "$TARGET_DIR" != printer_data ] && t+="Ordner:    ~/$TARGET_DIR\n"
    [ "$THEME" = 1 ] && t+="Design:    3D-Artmaker Design für Mainsail\n"
    [ "$MAINSAIL_RESET" = 1 ] && t+="Mainsail:  komplett zurücksetzen (vorher Sicherung)\n"
    [ "$FIL_REMOVE" = 1 ] && t+="Entfernen: Filament-Anzeige (kein 2in1-Hotend)\n"
    [ "$CONFIG_CHOICE" = gen ] && t+="$(config_summary)\n"
    [ "$BOARD" = atmega ] && [ "$FORK" = 0 ] && t+="Klipper:   auf den RF-Fork umstellen\n"
    t+="Befehl:    3DArtmaker-upgrade wird angelegt\n"
    echo "$t"
}

# ---------------------------------------------------------------- Config wie im Config Creator
# Der Generator ist derselbe JavaScript-Code wie im Config Creator (rf_generator.js, beim Release
# hinter "exit" als nie ausgefuehrtes Here-Document angehaengt). Er laeuft mit quickjs (qjs) oder Node.js.
GEN_JS=""; JS=(); FORM=""

prepare_generator() {
    [ -n "$GEN_JS" ] && return 0
    local self here; self=$(readlink -f "$0"); here=$(dirname "$self")
    GEN_JS="$WORK/rf_generator.js"
    if grep -q '^# __RF_GENERATOR__$' "$self"; then
        sed -n '/^# __RF_GENERATOR__$/,/^__RF_GENERATOR_END__$/p' "$self" | sed '1,2d;$d' > "$GEN_JS"
    elif [ -f "$here/rf_generator.js" ]; then cp "$here/rf_generator.js" "$GEN_JS"
    else fail "Der Config-Generator fehlt im Installer"; fi
    if command -v qjs >/dev/null; then JS=(qjs --std)
    elif command -v node >/dev/null; then JS=(node)
    elif command -v nodejs >/dev/null; then JS=(nodejs)
    else
        # quickjs nur herunterladen und entpacken, nicht installieren (1,9 MB, kein sudo noetig)
        say "  Lade quickjs für den Config-Generator (wird nicht installiert) …"
        mkdir -p "$WORK/qjs"
        if (cd "$WORK/qjs" && apt-get download quickjs >>"$LOG" 2>&1) \
            && dpkg-deb -x "$(ls "$WORK"/qjs/quickjs_*.deb | head -1)" "$WORK/qjs/root" 2>>"$LOG" \
            && [ -x "$WORK/qjs/root/usr/bin/qjs" ]; then
            JS=("$WORK/qjs/root/usr/bin/qjs" --std)
        else
            ui_yesno "JavaScript" "Der Config-Generator braucht quickjs oder Node.js.\nquickjs gibt es für dieses System nicht.\n\nNode.js jetzt installieren (apt install nodejs)?" \
                || fail "Ohne quickjs oder Node.js kann der Installer keine Config erzeugen. Nimm dann den Config Creator im Browser und lade die ZIP hoch."
            need_sudo; sapt apt-get install -y nodejs || fail "nodejs konnte nicht installiert werden"
            if command -v node >/dev/null; then JS=(node); else JS=(nodejs); fi
        fi
    fi
    chmod -R a+rX "$WORK"
    gen defaults atmega single rf2000 >/dev/null 2>>"$LOG" || fail "Der Config-Generator läuft nicht (${JS[*]}), siehe $LOG"
    ok "Config-Generator bereit (${JS[0]##*/})"
}
gen() { "${JS[@]}" "$GEN_JS" "$@"; }

# Formularwerte wie im Config Creator (JSON in $FORM): v:feld, c:haken (ja/nein), r:auswahl
fget() {
    python3 -c 'import json,sys
v = json.load(open(sys.argv[1])).get(sys.argv[2], "")
print(("ja" if v else "nein") if isinstance(v, bool) else v)' "$FORM" "$1"
}
fset() {
    python3 - "$FORM" "$1" "$2" <<'PY'
import json, sys
f, k, v = sys.argv[1:4]
d = json.load(open(f))
d[k] = (v in ("ja", "true", "1", "on")) if k.startswith("c:") else v
json.dump(d, open(f, "w"), ensure_ascii=False)
PY
}
st() {   # berechneter Wert aus dem Generator (wie im Creator)
    gen state "$FORM" | python3 -c 'import json,sys; v=json.load(sys.stdin)[sys.argv[1]]; print(("ja" if v else "nein") if isinstance(v,bool) else v)' "$1"
}

is_num() { [[ "$1" =~ ^-?[0-9]+([.][0-9]+)?$ ]]; }

# Mehrere Werte als Liste zeigen, einzeln aendern: Titel Text feld "Bezeichnung" Einheit …
edit_values() {
    local t="$1" x="$2"; shift 2
    local spec=("$@") i sel v
    [ "$YES" = 1 ] && return 0
    if [ "$UI" != whiptail ]; then
        ui_head "$t" "$x" >&2
        for ((i=0; i<${#spec[@]}; i+=3)); do
            while :; do
                v=$(ui_input "$t" "${spec[i+1]}${spec[i+2]:+ ($(unit "${spec[i+2]}"))}" "$(fget "${spec[i]}")"); v=${v/,/.}
                is_num "$v" && break; echo "Bitte eine Zahl eingeben." >&2
            done
            fset "${spec[i]}" "$v"
        done
        return 0
    fi
    while :; do
        local opts=(weiter "➜ Weiter mit diesen Werten")
        for ((i=0; i<${#spec[@]}; i+=3)); do
            opts+=("${spec[i]}" "$(printf '%-36s %s %s' "${spec[i+1]}:" "$(fget "${spec[i]}" | tr . ,)" "$(unit "${spec[i+2]}")")")
        done
        sel=$(ui_menu "$t" "$x\n\nZum Ändern einen Wert wählen, dann Enter." weiter "${opts[@]}"); abort_if "$sel"
        [ "$sel" = weiter ] && return 0
        for ((i=0; i<${#spec[@]}; i+=3)); do [ "${spec[i]}" = "$sel" ] && break; done
        v=$(ui_input "$t" "${spec[i+1]}${spec[i+2]:+ in $(unit "${spec[i+2]}")}:" "$(fget "$sel" | tr . ,)") || continue
        v=${v/,/.}
        if is_num "$v"; then fset "$sel" "$v"; else ui_msg "$t" "„$v“ ist keine Zahl. Der Wert bleibt unverändert."; fi
    done
}
unit() { case "$1" in mm) echo "mm" ;; C) echo "°C" ;; s) echo "s" ;; pc) echo "%" ;; d) echo "Digits" ;; n) echo "Messwerte" ;; st) echo "Steps/mm" ;; *) echo "$1" ;; esac; }

ask_bool() {   # feld Titel Text
    local d=""; [ "$(fget "$1")" = ja ] || d=nein
    if ui_yesno "$2" "$3" $d; then fset "$1" ja; else fset "$1" nein; fi
}

# Drucker an diesem Pi (rf-multi): fuer welchen Ordner wird die Config erzeugt?
choose_target() {
    TARGET_DIR=printer_data; SERVICE=klipper; PCOUNT=1; PNUM=1; PNAME=""
    [ "$BOARD" = atmega ] || return 0
    local d n names=() i=2
    for d in "$KHOME"/printer_*_data; do
        [ -d "$d/config" ] || continue
        n=${d##*/printer_}; n=${n%_data}
        # Ordner ohne Dienst (mit rf-multi remove entfernt) ist kein Drucker mehr
        [ -f "/etc/systemd/system/klipper-$n.service" ] || continue
        names+=("$n")
    done
    [ ${#names[@]} -gt 0 ] || return 0
    local opts=(printer_data "Drucker 1 (~/printer_data, Mainsail ohne Port)")
    for n in "${names[@]}"; do opts+=("printer_${n}_data" "Drucker $i: $n (~/printer_${n}_data)"); i=$((i+1)); done
    TARGET_DIR=$(ui_menu "Drucker an diesem Pi" "An diesem Pi laufen mehrere Drucker (rf-multi).\nFür welchen soll die Config sein?" printer_data "${opts[@]}"); abort_if "$TARGET_DIR"
    PCOUNT=$(( ${#names[@]} + 1 ))
    if [ "$TARGET_DIR" != printer_data ]; then
        PNAME=${TARGET_DIR#printer_}; PNAME=${PNAME%_data}; SERVICE="klipper-$PNAME"
        i=2; for n in "${names[@]}"; do [ "$n" = "$PNAME" ] && PNUM=$i; i=$((i+1)); done
    fi
}

current_serial() {   # serial aus [mcu] der vorhandenen printer.cfg
    awk '/^\[mcu\]/{m=1;next} /^\[/{m=0} m&&/^serial:/{print $2; exit}' "$KHOME/$TARGET_DIR/config/printer.cfg" 2>/dev/null
}

# Alle Fragen des Config Creators, Seite fuer Seite
ask_config() {
    prepare_generator
    FORM="$WORK/form.json"
    gen defaults "$BOARD" "$EXTR" "$MODEL" > "$FORM" 2>>"$LOG" || fail "Vorgaben konnten nicht erzeugt werden (siehe $LOG)"
    local saved="$STATE_DIR/config-$TARGET_DIR.json"
    if [ "$NEU" = 0 ] && [ -f "$saved" ] && python3 - "$saved" "$BOARD" "$EXTR" "$MODEL" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
ext = "dualcar" if d.get("r:ext") == "single" and d.get("c:dualcar") else d.get("r:ext")
sys.exit(0 if (d.get("board"), ext, d.get("v:model")) == tuple(sys.argv[2:5]) else 1)
PY
    then
        ui_yesno "Letzte Eingaben" "Für diesen Drucker gibt es Eingaben vom $(date -r "$saved" '+%d.%m.%Y %H:%M').\n\nAls Vorgabe übernehmen?" && cp "$saved" "$FORM"
    fi
    fset board "$BOARD"; fset fw klipper; fset pcount "$PCOUNT"; fset pnum "$PNUM"
    [ -n "$PNAME" ] && fset v:pname "$PNAME"
    fset r:fil "$FIL"; fset r:fil1 "${FIL1:-$FIL}"
    local mname; case "$MODEL" in rf1000) mname="RF1000" ;; rf2000) mname="RF2000" ;; *) mname="RF2000 v2" ;; esac

    # Seite Drucker: Masse, LED, Display
    edit_values "Drucker: Maße" "Bauraum des $mname. Die Vorgaben sind am Drucker gemessen.\nY-Home vor dem Bett: so weit steht die Düse am Y-Schalter vor der Bettkante.\nY frei vorne: Streifen für die Prime Line (im Slicer gesperrt)." \
        v:xmax "X max" mm v:ytravel "Y-Fahrweg ab Schalter" mm v:zmax "Z max" mm \
        v:yhome "Y-Home vor dem Bett" mm v:yfront "Y frei vorne (Prime Line)" mm
    if [ "$BOARD" = skipr ]; then
        ask_bool c:led "LED" "Ist ein LED-Streifen (Neopixel an PC5, 10 LEDs) angeschlossen?\n\nDann kommen led_progress.cfg und die Makros Licht_an / Licht_aus dazu."
    else
        # RGB-LED (rf_led.cfg) gehört bei RF2000 und RF2000 v2 immer dazu, der RF1000 hat keine
        if [ "$MODEL" = rf1000 ]; then fset c:led nein; else fset c:led ja; fi
        # 24-V-Ausgaenge X42 / X44 (Mosfet 1 / 2), nur RF2000 / RF2000 v2, auf Wunsch
        if [ "$MODEL" = rf1000 ]; then fset c:fets nein
        else ask_bool c:fets "24-V-Ausgänge" "Sind an den 24-V-Ausgängen X42 / X44 (Mosfet 1 und 2) Geräte angeschlossen, zum Beispiel Lüfter oder Licht?\n\nDann kommen Schalter dafür in Mainsail (Sonstiges) und ins Display (Schnelleinstellung), dazu M3300 wie in der RF-Firmware."; fi
        # Display und Menü (rf_display.cfg) gehören beim ATmega2560 immer dazu, ohne Nachfrage:
        # Der Firmware-Updater zeigt seine Meldung über RF_DISPLAY_SIGNAL aus dieser Datei.
        fset c:rfdisp ja
    fi

    # Seite Hotend: Duese, Extruder-Schritte, Duesenversatz
    local nz; nz=$(fget v:nozzle)
    nz=$(ui_menu "Hotend: Düse" "Welche Düse ist eingebaut?" "$nz" 0.2 "0,2 mm" 0.3 "0,3 mm" 0.4 "0,4 mm" 0.5 "0,5 mm" 0.6 "0,6 mm" 0.7 "0,7 mm" 0.8 "0,8 mm"); abort_if "$nz"
    fset v:nozzle "$nz"
    if [ "$EXTR" = dual ]; then
        local nz1; nz1=$(fget v:nozzle1); [ -n "$nz1" ] || nz1=same
        nz1=$(ui_menu "Hotend: Düse rechts" "Welche Düse ist am RECHTEN Hotend (T1) eingebaut?\n\nIst sie anders als links (oder das Filament), gibt es keinen Klon-Druck." "$nz1" \
            same "wie links" 0.2 "0,2 mm" 0.3 "0,3 mm" 0.4 "0,4 mm" 0.5 "0,5 mm" 0.6 "0,6 mm" 0.7 "0,7 mm" 0.8 "0,8 mm"); abort_if "$nz1"
        fset v:nozzle1 "$nz1"
    else
        fset v:nozzle1 same
    fi
    edit_values "Hotend: Extruder" "Schritte des Extrudermotors pro mm Filament bei $(st microsteps) Mikroschritten.\nDaraus wird rotation_distance berechnet (jetzt $(st rot | tr . ,))." \
        v:esteps "Extruder Steps pro mm" st
    if [ "$EXTR" = dual ]; then
        edit_values "Hotend: Düsenversatz" "Versatz der zweiten Düse. Klipper addiert ihn zu den Koordinaten:\nLiegt Düse 2 rechts von Düse 1, ist offset_x negativ. Später mit OFFSET_TEST prüfen." \
            v:offx "offset_x" mm v:offy "offset_y" mm
        # Seite Filament (nur Dual): Vorgaben fuer den Duesenversatz-Test
        local ft; ft=$(fget r:ftype)
        ft=$(ui_menu "Filament" "Filament-Typ für den Düsenversatz-Test (OFFSET_TEST)?" "$ft" \
            pla "PLA (195 °C, Bett 65 °C)" petg "PETG (220 °C, Bett 75 °C)" manual "Manuell (eigene Temperaturen)"); abort_if "$ft"
        fset r:ftype "$ft"
        case "$ft" in
            pla)  fset v:ftemp 195; fset v:fbed 65 ;;
            petg) fset v:ftemp 220; fset v:fbed 75 ;;
            *)    edit_values "Filament" "Temperaturen für OFFSET_TEST." v:ftemp "Düsentemperatur" C v:fbed "Betttemperatur" C ;;
        esac
    fi

    # Seite Anschluesse: MCU serial, Z-Endstop, Heissmessung
    local cur ports=() p opts=() def sel
    cur=$(current_serial); [ -n "$cur" ] || cur=$(fget v:serial)
    if [ "$BOARD" = skipr ]; then ports=(/dev/ttyS0 "${STM_PORTS[@]}"); else ports=("${FTDI_PORTS[@]}"); fi
    def=$cur
    [ "$BOARD" = atmega ] && [ ${#FTDI_PORTS[@]} -eq 1 ] && [ "$TARGET_DIR" = printer_data ] && def=${FTDI_PORTS[0]}
    # SKIPR: interne Verbindung, ausser die alte Config nutzt schon einen passenden Anschluss
    [ "$BOARD" = skipr ] && case "$cur" in /dev/ttyS*|*stm32*|*Klipper*) ;; *) def=/dev/ttyS0 ;; esac
    opts+=("$cur" "$cur  (bisher)")
    for p in "${ports[@]}"; do [ "$p" = "$cur" ] || opts+=("$p" "$p  (gefunden)"); done
    opts+=(__andere__ "Anderen Anschluss eingeben")
    sel=$(ui_menu "Anschlüsse: MCU serial" "Über welchen Anschluss spricht Klipper mit dem Board?\n(Liste: ls /dev/serial/by-id/)" "$def" "${opts[@]}"); abort_if "$sel"
    [ "$sel" = __andere__ ] && sel=$(ui_input "MCU serial" "Anschluss des Boards:" "$cur")
    fset v:serial "$sel"
    edit_values "Anschlüsse: Z-Endstop" "Z min ist der Weg, den Z unter 0 weiterfahren darf (Überfahrweg, negativ).\nRF1000-Endschalter etwa -0,8 mm, Lichtschranke -1,2 mm, SKIPR -0,8 mm." \
        v:zmin "Z min / Überfahrweg" mm
    ask_bool c:zinv "Z-Endstop" "Endstop-Pin $(fget v:zpin) invertieren (\"!\" davor)?\n\nSo ist es bei allen Renkforce-Druckern. Nach dem Start mit QUERY_ENDSTOPS prüfen: frei = open."
    if [ "$EXTR" != 2in1 ]; then
        ask_bool c:hp "Heißmessung" "Vor jedem Druck heiß mit PROBE messen und den Z-Offset setzen?\n\nDie Düse berührt dabei das Bett vorne auf dem Streifen der Prime Line (Y 3), X zufällig. Das Mesh muss wie in bed_calibrate aufgenommen sein."
        [ "$(fget c:hp)" = ja ] && edit_values "Heißmessung" "Gemessen wird vorne bei Y 3 (wie die Prime Line), X zufällig zwischen „von“ und „bis“, die 2. Messung 5 mm weiter in X. Die Prime Line beginnt 10 mm dahinter." \
            v:hpmin "Messpunkt X von" mm v:hpmax "Messpunkt X bis" mm v:hpwait "Wartezeit nach dem Aufheizen" s
    fi

    # Seite DMS (nur Renkforce-Board)
    if [ "$BOARD" = atmega ]; then
        ask_bool c:guard "DMS" "Notfall-Pause und Flow-Kompensation über den DMS einbinden?\n\n(Modul rf1000_pressure_guard aus dem RF-Klipper)"
        if [ "$(fget c:guard)" = ja ]; then
            ask_bool c:eon "DMS: Notfall-Pause" "Notfall-Pause verwenden?\n\nPausiert den Druck, wenn die Kraft an der Düse zu groß wird (Verstopfung, Düse im Bett)."
            [ "$(fget c:eon)" = ja ] && edit_values "DMS: Notfall-Pause" "Grenzen in der Einheit von LCP_READ, Mittelwert über die letzten Messwerte." \
                v:emin "Pause unter (negativ)" d v:emax "Pause über" d v:esamp "Mittelwert über" n
            ask_bool c:fon "DMS: Flow-Kompensation" "Flow-Kompensation verwenden?\n\nPasst Extrusion und Vorschub an, wenn der Druck an der Düse steigt."
            [ "$(fget c:fon)" = ja ] && edit_values "DMS: Flow-Kompensation" "Zwischen „Flow ab“ und „Volle Wirkung“ steigt die Korrektur linear an." \
                v:fmin "Flow ab" d v:fmax "Volle Wirkung bei" d v:fpct "Extrusion bei voller Wirkung" pc v:vpct "Vorschub bei voller Wirkung" pc v:fminz "Korrektur erst ab Z" mm
            ask_bool c:digits "DMS: Kurve" "Kurve „Digits“ in Mainsail anzeigen?\n\nZeigt die Kraft des DMS live, praktisch zum Einstellen der Grenzen."
        fi
    fi

    # Dateien erzeugen (noch nicht einspielen)
    rm -rf "$WORK/gen"; mkdir -p "$WORK/gen"
    gen generate "$FORM" "$WORK/gen" > "$WORK/gen.list" 2>>"$LOG" || fail "Config konnte nicht erzeugt werden (siehe $LOG)"
    chmod -R a+rX "$WORK"
    ok "Config erzeugt: $(tr '\n' ' ' < "$WORK/gen.list")"
}

config_summary() {
    gen state "$FORM" | python3 -c '
import json, sys
s = json.load(sys.stdin)
f = lambda v: ("%g" % v).replace(".", ",")
print("Maße:      X %s × Y %s × Z %s mm, Y-Home %s mm vor dem Bett" % (f(s["xmax"]), f(s["ymax"]), f(s["zmax"]), f(s["yhome"])))
noz = "links %s mm, rechts %s mm" % (f(s["nozzle"]), f(s["nozzle1"])) if s["dual"] and s.get("nozzle1", s["nozzle"]) != s["nozzle"] else "%s mm" % f(s["nozzle"])
print("Hotend:    Düse %s, rotation_distance %s%s" % (noz, f(s["rot"]), ", Versatz X %s / Y %s" % (f(s["offx"]), f(s["offy"])) if s["dual"] else ""))
if s["dual"] and (s.get("nozzle1", s["nozzle"]) != s["nozzle"] or s.get("fil1", s["fil"]) != s["fil"]):
    print("Klon-Druck: keiner (links und rechts verschiedenes Filament oder verschiedene Düse)")
x = ["LED" if s["led"] else "", "RF-Display" if s["rfdisp"] else "", "Heißmessung" if s["hp"] else "", "X42/X44" if s.get("fets") else ""]
if s["board"] == "atmega":
    x.append("DMS-Schutz" if s["guard"] else "ohne DMS-Schutz")
print("Optionen:  %s" % (", ".join(v for v in x if v) or "keine"))
print("Anschluss: %s, Z-Endstop %s" % (s["serial"], s["zpin"]))'
    echo "Dateien:   $(tr '\n' ' ' < "$WORK/gen.list")"
}

# ---------------------------------------------------------------- Klipper
ensure_klipper_base() {
    if [ "$HAS_KLIPPER" = 1 ] && [ "$HAS_MOONRAKER" = 1 ] && [ "$HAS_MAINSAIL" = 1 ]; then return 0; fi
    local miss=""; [ "$HAS_KLIPPER" = 1 ] || miss+=" Klipper"; [ "$HAS_MOONRAKER" = 1 ] || miss+=" Moonraker"; [ "$HAS_MAINSAIL" = 1 ] || miss+=" Mainsail"
    if ui_yesno "Grundinstallation fehlt" "Es fehlen:$miss\n\nDiese installierst du am einfachsten mit KIAUH (Klipper Installation And Update Helper).\nSoll KIAUH jetzt heruntergeladen und gestartet werden?\n\nIn KIAUH: 1) Install → Klipper, Moonraker, Mainsail.\nDanach den 3D-Artmaker Installer noch einmal starten."; then
        [ "$RUSER" = root ] && fail "KIAUH darf nicht als root laufen. Starte den Installer als normaler Benutzer (z. B. pi)."
        local ru=(); [ "$(id -u)" = 0 ] && ru=(sudo -u "$RUSER" -H)
        [ -d "$RHOME/kiauh" ] || run "${ru[@]}" git clone https://github.com/dw-0/kiauh.git "$RHOME/kiauh"
        [ "$PROBE" = 1 ] || "${ru[@]}" "$RHOME/kiauh/kiauh.sh"
        say "  Starte danach den Installer erneut: bash $0"
        exit 0
    fi
    fail "Ohne Klipper, Moonraker und Mainsail kann die Klipper-Variante nicht eingerichtet werden."
}

switch_fork() {
    [ "$BOARD" = atmega ] && [ "$FORK" = 0 ] || return 0
    head1 "Klipper auf den RF-Fork umstellen"
    local k="$KHOME/klipper"
    if [ -n "$(as_user git -C "$k" status --porcelain 2>/dev/null)" ]; then
        warn "Im Klipper-Ordner gibt es eigene Änderungen:"; as_user git -C "$k" status --short | head -10
        ui_yesno "Klipper-Ordner" "Im Ordner $k gibt es eigene Änderungen.\nSie bleiben in der Sicherung erhalten, gehen im neuen Stand aber verloren.\n\nTrotzdem umstellen?" nein || { warn "Klipper bleibt unverändert."; return 0; }
    fi
    ui_yesno "Klipper umstellen" "Der RF1000/RF2000 braucht das Klipper aus\n$KLIPPER_FORK\n(RF-Module für DMS, Display, Z-Tasten …).\n\nVorher wird $k nach $k-backup-$STAMP gesichert.\nJetzt umstellen?" || return 0
    urun cp -a "$k" "$k-backup-$STAMP" || fail "Sicherung von $k fehlgeschlagen"
    urun git -C "$k" remote set-url origin "$KLIPPER_FORK"
    urun git -C "$k" fetch origin --tags || fail "git fetch fehlgeschlagen"
    urun git -C "$k" checkout -B master origin/master || fail "Umstellen fehlgeschlagen. Sicherung: $k-backup-$STAMP"
    urun "$KHOME/klippy-env/bin/pip" install -q -r "$k/scripts/klippy-requirements.txt" || warn "Python-Pakete für Klipper prüfen"
    FORK=1; ok "Klipper nutzt jetzt den RF-Fork. Die Firmware schreibst du danach in Mainsail mit Firmware-Update."
}

LATEST_TAG=""
release_download() {   # Dateien … -> in $WORK, geprueft gegen SHA256SUMS
    [ -n "$LATEST_TAG" ] || LATEST_TAG=$(gh_latest "$REPO")
    [ -n "$LATEST_TAG" ] || fail "Neueste Version von $REPO nicht gefunden"
    local base="https://github.com/$REPO/releases/download/$LATEST_TAG" f
    fetch "$base/SHA256SUMS" "$WORK/SHA256SUMS" || fail "SHA256SUMS nicht geladen"
    local n=$# i=0
    for f in "$@"; do
        bar $(( i * 100 / n )) "Lade $f"
        fetch "$base/$f" "$WORK/$f" || fail "$f nicht geladen"
        (cd "$WORK" && grep " $f\$" SHA256SUMS | sha256sum -c --quiet) || fail "Prüfsumme von $f stimmt nicht"
        i=$((i + 1))
        if [ "$FANCY" = 1 ]; then logline "$f geladen und geprüft"; else ok "$f geladen und geprüft"; fi
    done
    if [ "$FANCY" = 1 ]; then
        bar 100 "fertig"; sleep 0.2; bar_done
        if [ "$n" = 1 ]; then ok "$1 geladen und geprüft"; else ok "$n Dateien geladen, Prüfsummen stimmen"; fi
    fi
}

install_packages() {   # Paketnamen …
    [ $# -gt 0 ] || return 0
    head1 "Pakete installieren"
    [ -n "$LATEST_TAG" ] || LATEST_TAG=$(gh_latest "$REPO")
    local v=${LATEST_TAG#v} files=() p
    for p in "$@"; do files+=("${p}_${v}_all.deb"); done
    release_download "${files[@]}"
    if printer_busy; then fail "Der Drucker arbeitet gerade ($BUSY_WHY). Bitte danach installieren."; fi
    need_sudo
    local debs=(); for p in "${files[@]}"; do debs+=("$WORK/$p"); done
    if [[ " $* " == *" rf-terminal "* ]] && pkg_installed rf-terminal && in_web_terminal; then
        info "Hinweis: Du arbeitest im System Terminal. Es bleibt offen, die neue Version startet nach dem Abmelden."
    fi
    sapt apt-get install -y --allow-downgrades "${debs[@]}" || fail "Installation fehlgeschlagen (siehe $LOG)"
    ok "Installiert: $*"
}

backup_config() {
    local name="config-$STAMP.tar.gz"; [ "$TARGET_DIR" != printer_data ] && name="config-${PNAME}-$STAMP.tar.gz"
    [ -d "$KHOME/$TARGET_DIR/config" ] || return 0
    urun mkdir -p "$KHOME/3dartmaker-backup"
    urun tar czf "$KHOME/3dartmaker-backup/$name" -C "$KHOME/$TARGET_DIR" config
    ok "Config gesichert: ~/3dartmaker-backup/$name"
}

# SAVE_CONFIG-Block (PID, Mesh, Z-Endstop …) der alten printer.cfg an die neue haengen.
# Abschnitte, die es in der neuen Config nicht gibt (z. B. extruder1 nach Wechsel auf Single), fallen weg.
keep_autosave() {   # alte printer.cfg, neue printer.cfg -> Ausgabe: behaltene und entfernte Abschnitte
    python3 - "$1" "$2" <<'PY'
import re, sys
old, new = sys.argv[1], sys.argv[2]
try:
    o = open(old, encoding="utf-8").read()
except OSError:
    sys.exit(0)
mark = "#*# <---------------------- SAVE_CONFIG ---------------------->"
i = o.find(mark)
if i < 0:
    sys.exit(0)
lines = o[i:].splitlines()
head, secs, cur = [], [], None
for l in lines:
    m = re.match(r"#\*# \[([^\]]+)\]\s*$", l)
    if m:
        cur = [m.group(1), [l]]; secs.append(cur)
    elif cur is None:
        head.append(l)
    else:
        cur[1].append(l)
n = open(new, encoding="utf-8").read()
have = set(re.findall(r"(?m)^\[([^\]]+)\]", n))
keep = [x for x in secs if x[0] in have or x[0].startswith("bed_mesh ") or x[0] == "input_shaper"]
drop = [x[0] for x in secs if x not in keep]
if not keep:
    sys.exit(0)
body = "\n".join(head + [l for x in keep for l in x[1]])
open(new, "w", encoding="utf-8").write(n.rstrip("\n") + "\n\n" + body.rstrip("\n") + "\n")
print("behalten: " + ", ".join(x[0] for x in keep))
if drop:
    print("entfernt: " + ", ".join(drop))
PY
}

# Abfrage: SAVE_CONFIG der alten printer.cfg in die neue uebernehmen (alte Datei, neue Datei)
ask_keep_autosave() {
    local r
    grep -qs '^#\*# <-* SAVE_CONFIG' "$1" || return 0
    grep -qs '^#\*# <-* SAVE_CONFIG' "$2" && return 0
    if ui_yesno "Kalibrierwerte" "Die bisherige printer.cfg enthält gespeicherte Kalibrierwerte (SAVE_CONFIG: PID, Bed Mesh, Z-Endstop …).\n\nIn die neue printer.cfg übernehmen?\n(Abschnitte, die es dort nicht mehr gibt, fallen weg.)"; then
        r=$(keep_autosave "$1" "$2") && [ -n "$r" ] && while IFS= read -r l; do ok "SAVE_CONFIG $l"; done <<< "$r"
    fi
    return 0
}

# Neue Config ersetzt die alte ganz: alle bisherigen .cfg-Dateien (Config-Ordner und 3D-Artmaker-RF,
# auch eigene und die printer-DATUM.cfg von SAVE_CONFIG) und LIESMICH.txt nach
# ~/3dartmaker-backup/config-…-ZEIT/ verschieben. Es bleiben: Verknuepfungen (mainsail.cfg,
# timelapse.cfg), die Datei von [save_variables] (rf_variables.cfg, variables.cfg) und alles
# andere (moonraker.conf, crowsnest.conf, KlipperScreen.conf, .theme).
move_old_config() {   # Config-Ordner
    local c="$1" name="config-$STAMP" f rel base n=0 kept=()
    [ "$TARGET_DIR" != printer_data ] && name="config-${PNAME}-$STAMP"
    local dst="$KHOME/3dartmaker-backup/$name"
    for f in "$c"/*.cfg "$c/LIESMICH.txt" "$c/$RFD"/*.cfg "$c/$RFD/LIESMICH.txt"; do
        [ -e "$f" ] || [ -L "$f" ] || continue
        rel=${f#"$c"/}; base=${f##*/}
        if [ -L "$f" ]; then kept+=("$rel"); continue; fi
        case "$base" in rf_variables.cfg|variables.cfg) kept+=("$rel"); continue ;; esac
        case "$rel" in */*) urun mkdir -p "$dst/${rel%/*}" ;; *) urun mkdir -p "$dst" ;; esac
        urun mv -f "$f" "$dst/$rel" && n=$((n+1))
    done
    if [ "$n" -gt 0 ]; then ok "Alte Config-Dateien ($n) verschoben nach ~/3dartmaker-backup/$name"; fi
    if [ ${#kept[@]} -gt 0 ]; then say "  Bleiben: ${kept[*]}"; fi
    return 0
}

# ---------------------------------------------------------------- Ordner 3D-Artmaker-RF
# Unsere Include-Dateien liegen im Unterordner 3D-Artmaker-RF des Config-Ordners, die printer.cfg
# bleibt direkt im Config-Ordner und bindet sie mit [include 3D-Artmaker-RF/...] ein. Aeltere
# Configs (alles direkt im Config-Ordner) zieht upgrade_rfdir um. Bis dahin arbeiten alle
# Schritte am alten Ort: rfdir liefert den Unterordner nur, wenn es ihn gibt.
RFD="3D-Artmaker-RF"
rfdir() { if [ -d "$1/$RFD" ]; then echo "$1/$RFD"; else echo "$1"; fi; }   # Config-Ordner -> Ordner unserer Dateien
rfpath() { if [ "$2" = printer.cfg ]; then echo "$1/printer.cfg"; else echo "$(rfdir "$1")/$2"; fi; }   # Config-Ordner Datei
rfinc() { if [ -d "$1/$RFD" ]; then echo "$RFD/$2"; else echo "$2"; fi; }   # Config-Ordner Datei -> Pfad fuer [include]
has_inc() { grep -qsE "^\[include ($RFD/)?${2//./\\.}\]" "$1"; }   # printer.cfg Datei -> 0 = eingebunden
cfg_all() { local f; for f in "$1"/*.cfg "$1/$RFD"/*.cfg; do [ -f "$f" ] && echo "$f"; done; }   # alle .cfg beider Orte

# check ORDNER          -> 0 = es gibt etwas umzuziehen
# apply ORDNER PROTOKOLL -> umziehen, PROTOKOLL (JSON) erlaubt undo; gibt die umgezogenen Dateien aus
# undo PROTOKOLL        -> alles wie vorher
# Umgezogen werden unsere Dateien, die die printer.cfg direkt einbindet, und die Datei von
# [save_variables]. Liegt dieselbe Datei schon im Unterordner, gilt die eingebundene. Alte Kopien
# direkt im Config-Ordner, die nicht mehr eingebunden sind, aber im Unterordner liegen, fallen weg.
rfdir_tool() {
    as_user python3 - "$RFD" "$@" <<'PY'
import json, os, re, sys
RFD, cmd = sys.argv[1], sys.argv[2]
OURS = ["macros.cfg", "offset_test.cfg", "klon.cfg", "z_tasten.cfg", "rf_display.cfg", "rf_led.cfg",
        "2in1_hotend.cfg", "adaptives_mesh.cfg", "gcode_ignore.cfg", "led_progress.cfg"]
VARS = ["rf_variables.cfg", "variables.cfg"]
def rd(p):
    with open(p, encoding="utf-8", newline="") as f:
        return f.read()
def wr(p, t):
    with open(p, "w", encoding="utf-8", newline="") as f:
        f.write(t)
if cmd == "undo":
    m = json.load(open(sys.argv[3], encoding="utf-8"))
    for a, b in reversed(m["moved"]):
        if os.path.exists(b):
            os.replace(b, a)
    for path, text in m["texts"].items():
        wr(path, text)
    for path in m.get("created", []):
        if os.path.exists(path):
            os.remove(path)
    try:
        os.rmdir(m["dir"])
    except OSError:
        pass
    sys.exit(0)
cfg = os.path.abspath(sys.argv[3]); rdir = os.path.join(cfg, RFD)
pcp = os.path.join(cfg, "printer.cfg")
try:
    pc = rd(pcp)
except (OSError, UnicodeDecodeError):
    sys.exit(1)
cut = pc.find("\n#*# <")
active = pc if cut < 0 else pc[:cut]
incs = set(x.strip() for x in re.findall(r"(?m)^\[include ([^\]]+)\][ \t]*\r?$", active))
move = [n for n in OURS if n in incs and os.path.isfile(os.path.join(cfg, n))]
stale = [n for n in OURS if n not in move and os.path.isfile(os.path.join(cfg, n))
         and os.path.isfile(os.path.join(rdir, n)) and (RFD + "/" + n) in incs]
same = lambda a, b: os.path.realpath(os.path.expanduser(a)) == os.path.realpath(b)
SV = re.compile(r"(?ms)^\[save_variables\][ \t]*\r?\n.*?(?=^\[|\Z)")
FN = re.compile(r"(?m)^(filename[ \t]*[:=][ \t]*)(\S*/)([^/\s]+)([ \t]*\r?)$")
def fix_vars(text, found):
    def sec(m):
        def line(k):
            pre, d, name = k.group(2), k.group(3), None
            name = k.group(3)
            if name in VARS and same(pre, cfg):
                found.append(name)
                return k.group(1) + pre + RFD + "/" + name + k.group(4)
            if name in VARS and pre.rstrip("/").endswith("/" + RFD) and same(pre[:-len(RFD) - 1], cfg):
                found.append("=" + name)
            return k.group(0)
        return FN.sub(line, m.group(0))
    return SV.sub(sec, text)
# Variablen-Datei: wird sie aus der printer.cfg oder einer umziehenden Datei flach eingebunden?
found = []
fix_vars(active, found)
for n in move:
    fix_vars(rd(os.path.join(cfg, n)), found)
for n in os.listdir(rdir) if os.path.isdir(rdir) else []:
    if n.endswith(".cfg") and n not in move:
        # Dateien, die schon im Unterordner liegen, werden nicht geaendert: nur ihr Ziel dort zaehlt
        f2 = []
        try:
            fix_vars(rd(os.path.join(rdir, n)), f2)
        except (OSError, UnicodeDecodeError):
            pass
        found += [f for f in f2 if f.startswith("=")]
vmove = sorted(set(f.lstrip("=") for f in found
                   if os.path.isfile(os.path.join(cfg, f.lstrip("=")))
                   and (not f.startswith("=") or not os.path.exists(os.path.join(rdir, f.lstrip("="))))))
if cmd == "check":
    sys.exit(0 if (move or stale) else 1)
log = {"dir": rdir, "moved": [], "texts": {}, "created": []}
os.makedirs(rdir, exist_ok=True)
names = set(move)
def fix_text(t):
    t = fix_vars(t, [])
    for n in names:
        t = t.replace("[include %s]" % n, "[include %s/%s]" % (RFD, n))
    # Kommentar in rf_display.cfg: Pfad der rf_variables.cfg
    t = re.sub(r"(#[ \t]*filename:[ \t]*\S*/config/)(rf_variables\.cfg)", r"\g<1>" + RFD + r"/\2", t)
    return t
for n in move:
    a, b = os.path.join(cfg, n), os.path.join(rdir, n)
    if os.path.exists(b):
        log["texts"][b] = rd(b)
    else:
        log["created"].append(b)
    t = rd(a)
    log["texts"][a] = t
    wr(b, fix_text(t))
    os.remove(a)
for n in stale:
    a = os.path.join(cfg, n)
    log["texts"][a] = rd(a)
    os.remove(a)
for n in vmove:
    a, b = os.path.join(cfg, n), os.path.join(rdir, n)
    if os.path.exists(b):
        continue
    os.replace(a, b)
    log["moved"].append([a, b])
new = active
for n in move:
    new = re.sub(r"(?m)^\[include %s\]([ \t]*\r?)$" % re.escape(n), "[include %s/%s]\\1" % (RFD, n), new)
new = fix_vars(new, [])
if new != active:
    log["texts"][pcp] = pc
    wr(pcp, new + ("" if cut < 0 else pc[cut:]))
wr(sys.argv[4], json.dumps(log))
for n in move + vmove:
    print(n)
sys.exit(0)
PY
}

upgrade_rfdir() {
    local d todo=() list=""
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        [ -f "$d/config/printer.cfg" ] && rfdir_tool check "$d/config" && { todo+=("$d"); list+="  ~/${d##*/}\n"; }
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "Eigene Dateien in den Ordner $RFD"
    hint "macros.cfg, rf_display.cfg, z_tasten.cfg … kommen in einen eigenen Unterordner."
    ui_yesno "Ordner $RFD" "Die Dateien von 3D-Artmaker (macros.cfg, z_tasten.cfg, rf_display.cfg, rf_led.cfg, klon.cfg …) kommen in den Unterordner $RFD des Config-Ordners. Die printer.cfg bleibt, wo sie ist, und bindet sie von dort ein. Der Config-Ordner bleibt so übersichtlich, eigene Dateien sind klar getrennt. Deine Werte bleiben unverändert.\n\n$list\nVorher wird die Config gesichert, danach startet Klipper neu." || return 0
    local name c svc port before log moved
    for d in "${todo[@]}"; do
        name=${d##*/}; c="$d/config"; port=$(moonraker_port "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: Dateien in den Ordner $RFD, $svc neu starten"; continue; fi
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-rfdir-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        log="$KHOME/3dartmaker-backup/rfdir-$name-$STAMP.json"
        before=$(klipper_state "$port")
        moved=$(rfdir_tool apply "$c" "$log" 2>>"$LOG") || { warn "~/$name: Umzug fehlgeschlagen (siehe $LOG). Die Sicherung liegt in ~/3dartmaker-backup."; continue; }
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then ok "~/$name: $(echo $moved) liegen jetzt in $RFD, $svc neu gestartet"
        elif [ "$before" = ready ]; then
            rfdir_tool undo "$log" 2>>"$LOG"
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die Dateien liegen wieder am alten Ort"
        else warn "~/$name: umgezogen. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
    done
}

install_generated() {
    head1 "Config einspielen (wie im Config Creator erzeugt)"
    local c="$KHOME/$TARGET_DIR/config" out="$WORK/gen" r
    [ -d "$c" ] || fail "Config-Ordner $c fehlt"
    backup_config
    ask_keep_autosave "$c/printer.cfg" "$out/printer.cfg"
    chmod -R a+rX "$WORK"
    move_old_config "$c"
    # printer.cfg und LIESMICH.txt direkt in den Config-Ordner, alle anderen in den Unterordner
    urun mkdir -p "$c/$RFD"
    local f; for f in $(cat "$WORK/gen.list"); do
        case "$f" in printer.cfg|*.txt) urun cp -f "$out/$f" "$c/$f" ;; *) urun cp -f "$out/$f" "$c/$RFD/$f" ;; esac
    done
    rfdir_tool apply "$c" "$WORK/rfdir-gen.json" >/dev/null 2>>"$LOG" || warn "Alte Dateien im Config-Ordner konnten nicht aufgeräumt werden (siehe $LOG)"
    zmax_strip_if_missing "$c/printer.cfg"
    klon_strip_if_missing "$c/printer.cfg"
    ok "Eingespielt nach ~/$TARGET_DIR/config: printer.cfg, in $RFD: $(grep -v -e '^printer.cfg$' -e '\.txt$' "$WORK/gen.list" | tr '\n' ' ')"
    if [ "$PROBE" = 1 ]; then say "  [Probe] Eingaben gespeichert in $STATE_DIR/config-$TARGET_DIR.json"
    else sudo mkdir -p "$STATE_DIR"; sudo install -m 644 "$FORM" "$STATE_DIR/config-$TARGET_DIR.json"; fi
    CONFIG_CHANGED=1
}

unpack_into_config() {   # ZIP [Unterordner]
    local zip="$1" sub="${2:-}" c="$KHOME/$TARGET_DIR/config"
    rm -rf "$WORK/cfg"; mkdir -p "$WORK/cfg"
    python3 -m zipfile -e "$zip" "$WORK/cfg/" || fail "ZIP lässt sich nicht entpacken"
    local src="$WORK/cfg"
    if [ -z "$sub" ]; then
        local dirs=("$WORK"/cfg/*/); [ -f "$WORK/cfg/printer.cfg" ] || { [ ${#dirs[@]} -eq 1 ] && [ -d "${dirs[0]}" ] && src="${dirs[0]%/}"; }
        if [ ! -f "$src/printer.cfg" ] && [ ${#dirs[@]} -gt 1 ]; then
            local opts=() d; for d in "${dirs[@]}"; do d=${d%/}; opts+=("${d##*/}" "${d##*/}"); done
            sub=$(ui_menu "Drucker wählen" "Die ZIP enthält mehrere Drucker. Welcher gehört zu diesem Mainsail?" "${opts[0]}" "${opts[@]}"); abort_if "$sub"
            src="$WORK/cfg/$sub"
        fi
    else src="$WORK/cfg/$sub"; fi
    [ -f "$src/printer.cfg" ] || fail "In der ZIP fehlt printer.cfg"
    say "  Dateien: $(cd "$src" && ls | tr '\n' ' ')$([ -d "$src/$RFD" ] && echo "($RFD: $(cd "$src/$RFD" && ls | tr '\n' ' '))")"
    ask_keep_autosave "$c/printer.cfg" "$src/printer.cfg"
    chmod -R a+rX "$WORK"
    move_old_config "$c"
    # ZIP ab 1.7.34: printer.cfg und Ordner 3D-Artmaker-RF; aeltere ZIPs: alles in einem Ordner
    urun cp -f "$src"/*.cfg "$c/"
    if [ -d "$src/$RFD" ]; then urun mkdir -p "$c/$RFD"; urun cp -f "$src/$RFD"/*.cfg "$c/$RFD/"; fi
    [ -f "$src/LIESMICH.txt" ] && urun cp -f "$src/LIESMICH.txt" "$c/"
    rfdir_tool apply "$c" "$WORK/rfdir-zip.json" >/dev/null 2>>"$LOG" || warn "Dateien konnten nicht in den Ordner $RFD (siehe $LOG)"
    fix_mcu_serial "$c/printer.cfg"
    zmax_strip_if_missing "$c/printer.cfg"
    klon_strip_if_missing "$c/printer.cfg"
}

fix_mcu_serial() {   # printer.cfg: [mcu] serial auf das angeschlossene Board setzen
    local f="$1" cur port=""
    [ "$PROBE" = 1 ] && [ ! -f "$f" ] && return 0
    cur=$(awk '/^\[mcu\]/{m=1;next} /^\[/{m=0} m&&/^serial:/{print $2; exit}' "$f" 2>/dev/null)
    if [ "$BOARD" = atmega ] && [ ${#FTDI_PORTS[@]} -eq 1 ]; then port=${FTDI_PORTS[0]}
    elif [ "$BOARD" = skipr ] && [ ${#STM_PORTS[@]} -eq 1 ]; then port=${STM_PORTS[0]}; fi
    [ -n "$port" ] && [ "$cur" != "$port" ] || return 0
    if ui_yesno "Board-Anschluss" "In printer.cfg steht unter [mcu]:\n  serial: ${cur:-(leer)}\n\nAngeschlossen ist:\n  $port\n\nAnschluss in printer.cfg eintragen?"; then
        if [ "$PROBE" = 1 ]; then say "  [Probe] serial: $port in printer.cfg"; return; fi
        python3 - "$f" "$port" <<'PY'
import re,sys
f,port=sys.argv[1],sys.argv[2]; s=open(f).read()
m=re.search(r'(?ms)^\[mcu\]\s*\n(.*?)(?=^\[|\Z)',s)
body=m.group(1)
nb=re.sub(r'(?m)^serial:.*$','serial: '+port,body,1) if re.search(r'(?m)^serial:',body) else 'serial: '+port+'\n'+body
open(f,'w').write(s[:m.start(1)]+nb+s[m.end(1):])
PY
        ok "serial: $port eingetragen"
    fi
}

# Config "nicht ändern": Beim ATmega2560 fehlen Display-Menü und Update-Meldung (rf_display.cfg)
# und beim RF2000 / RF2000 v2 die RGB-LED (rf_led.cfg) oft in einer älteren Config. Die Dateien
# und die Abschnitte [display], [save_variables], [led led] kommen aus dem Generator,
# alles andere in der printer.cfg bleibt.
ensure_rf_display() {
    [ "$BOARD" = atmega ] || return 0
    local c="$KHOME/$TARGET_DIR/config"
    [ -f "$c/printer.cfg" ] || return 0
    local want_led=0 have_disp=0 have_led=1 r; r=$(rfdir "$c")
    [ "$MODEL" != rf1000 ] && want_led=1
    if [ -f "$r/rf_display.cfg" ] && has_inc "$c/printer.cfg" rf_display.cfg \
       && grep -qs 'RF_DISPLAY_SIGNAL' "$r/rf_display.cfg"; then have_disp=1; fi
    if [ "$want_led" = 1 ]; then
        have_led=0
        if [ -f "$r/rf_led.cfg" ] && has_inc "$c/printer.cfg" rf_led.cfg \
           && grep -qs '^\[led led\]' "$c/printer.cfg"; then have_led=1; fi
    fi
    [ "$have_disp" = 1 ] && [ "$have_led" = 1 ] && return 0
    head1 "Display-Menü, Update-Meldung und LED ergänzen (rf_display.cfg, rf_led.cfg)"
    prepare_generator
    FORM="$WORK/form.json"
    gen defaults "$BOARD" "$EXTR" "$MODEL" > "$FORM" 2>>"$LOG" || { warn "Display-Vorgaben konnten nicht erzeugt werden (siehe $LOG)"; return 0; }
    fset board "$BOARD"; fset fw klipper; fset pcount "$PCOUNT"; fset pnum "$PNUM"
    [ -n "$PNAME" ] && fset v:pname "$PNAME"
    fset r:fil "$FIL"; fset r:fil1 "${FIL1:-$FIL}"; fset c:rfdisp ja
    if [ "$want_led" = 1 ]; then fset c:led ja; else fset c:led nein; fi
    rm -rf "$WORK/gen"; mkdir -p "$WORK/gen"
    gen generate "$FORM" "$WORK/gen" > "$WORK/gen.list" 2>>"$LOG" || { warn "Display-Config konnte nicht erzeugt werden (siehe $LOG)"; return 0; }
    chmod -R a+rX "$WORK"
    [ -f "$WORK/gen/rf_display.cfg" ] && [ -f "$WORK/gen/printer.cfg" ] || { warn "Generator hat keine rf_display.cfg geliefert"; return 0; }
    [ "$want_led" = 1 ] && [ ! -f "$WORK/gen/rf_led.cfg" ] && { warn "Generator hat keine rf_led.cfg geliefert"; return 0; }
    backup_config
    local tmp="$WORK/printer.patched"
    if python3 - "$c/printer.cfg" "$WORK/gen/printer.cfg" "$tmp" "$want_led" "$(rfinc "$c" x)" <<'PY'
import re, sys
old, new, out, want_led, pre = sys.argv[1:6]
pre = pre[:-1]          # "3D-Artmaker-RF/" oder "" (alte Config ohne Unterordner)
O = open(old, encoding="utf-8").read().split("\n")
N = open(new, encoding="utf-8").read().split("\n")
def head(l): return l.strip().lower()
def is_start(l): return re.match(r"\[[^\]]+\]\s*$", l) is not None
def is_end(l): return is_start(l) or l.startswith("#*# <")
def section(lines, name):          # (von, bis) der Zeilen oder None
    for i, l in enumerate(lines):
        if head(l) == name:
            j = i + 1
            while j < len(lines) and not is_end(lines[j]): j += 1
            return i, j
    return None
names = ["[display]", "[save_variables]"] + (["[led led]"] if want_led == "1" else [])
includes = ["rf_display.cfg"] + (["rf_led.cfg"] if want_led == "1" else [])
# [save_variables] aus dem Generator zeigt in den Unterordner; ohne Unterordner an den alten Ort
if not pre:
    N = [l.replace("/config/3D-Artmaker-RF/", "/config/") if l.startswith("filename:") else l for l in N]
for name in names:
    s = section(N, name)
    if not s: continue
    body = N[s[0]:s[1]]
    while body and not body[-1].strip(): body.pop()
    body.append("")
    o = section(O, name)
    if o: O[o[0]:o[1]] = body
    else:
        k = next((i for i, l in enumerate(O) if l.startswith("#*# <")), len(O))
        O[k:k] = body
for name in includes:
    line = "[include %s%s]" % (pre, name)
    if not any(re.match(r"\[include (3D-Artmaker-RF/)?%s\]\s*$" % re.escape(name), l.strip(), re.I) for l in O):
        inc = [i for i, l in enumerate(O) if l.lower().startswith("[include ")]
        O.insert(inc[-1] + 1 if inc else 0, line)
open(out, "w", encoding="utf-8").write("\n".join(O))
PY
    then
        if [ "$r" = "$c" ]; then sed -i 's#/config/3D-Artmaker-RF/rf_variables.cfg#/config/rf_variables.cfg#' "$WORK/gen/rf_display.cfg"; fi
        urun cp -f "$WORK/gen/rf_display.cfg" "$r/rf_display.cfg"
        [ "$want_led" = 1 ] && urun cp -f "$WORK/gen/rf_led.cfg" "$r/rf_led.cfg"
        urun cp -f "$tmp" "$c/printer.cfg"
        ok "rf_display.cfg$([ "$want_led" = 1 ] && echo ' und rf_led.cfg') ergänzt, printer.cfg angepasst (Sicherung in ~/3dartmaker-backup)"
        CONFIG_CHANGED=1
    else warn "printer.cfg konnte nicht angepasst werden, nichts geändert"; fi
}

# Nach "Config behalten": fehlen Dateien, die eine Config aus dem Creator haette? Nur Hinweis, nichts aendern.
report_missing_cfg() {
    [ "$BOARD" = atmega ] || return 0
    local c="$KHOME/$TARGET_DIR/config" n miss=() want=(macros.cfg z_tasten.cfg rf_display.cfg)
    [ -f "$c/printer.cfg" ] || return 0
    [ "$MODEL" != rf1000 ] && want+=(rf_led.cfg)
    [ "$EXTR" = dual ] && want+=(offset_test.cfg)
    for n in "${want[@]}"; do
        has_inc "$c/printer.cfg" "$n" && [ -f "$(rfdir "$c")/$n" ] || miss+=("$n")
    done
    [ ${#miss[@]} -eq 0 ] && return 0
    warn "~/$TARGET_DIR: Es fehlen ${miss[*]}. Die printer.cfg ist nicht aus dem Config Creator."
    say "  Alle Dateien: Installer noch einmal starten und „Config erzeugen“ wählen (Kalibrierwerte lassen sich übernehmen)."
}

apply_config() {
    case "$CONFIG_CHOICE" in
        keep|"") ensure_rf_display; report_missing_cfg; return 0 ;;
        gen) install_generated; return 0 ;;
        creator)
            head1 "Config aus dem Config Creator einspielen"
            local zips=() z opts=()
            while IFS= read -r z; do [ -n "$z" ] && zips+=("$z"); done < <(find_creator_zips)
            if [ ${#zips[@]} -eq 0 ]; then
                ui_msg "Keine ZIP gefunden" "Keine ZIP aus dem Config Creator gefunden.\n\n1. Öffne $CREATOR_URL\n2. Stelle deinen Drucker ein und klicke auf „Alle als ZIP“.\n3. Lade die ZIP in Mainsail unter Maschine hoch.\n4. Starte den Installer noch einmal."
                return 0
            fi
            for z in "${zips[@]}"; do opts+=("$z" "${z#$KHOME/}  ($(date -r "$z" '+%d.%m.%Y %H:%M'))"); done
            z=$(ui_menu "ZIP wählen" "Welche ZIP soll eingespielt werden?" "${zips[0]}" "${opts[@]}"); abort_if "$z"
            backup_config
            unpack_into_config "$z" ;;
    esac
    CONFIG_CHANGED=1
}
CONFIG_CHANGED=0

# ---------------------------------------------------------------- Mainsail-Design
# Ordner .theme im Config-Ordner des Druckers (Release-Datei mainsail-theme.tar.gz).
# Die navi.json mit den Menüpunkten der Pakete bleibt unberührt.
THEME=0
THEME_FILES="custom.css logo.svg sidebar-logo.svg sidebar-background.svg favicon.png"

theme_dirs() {   # Datenordner (printer_data, printer_*_data), in denen unser Design liegt
    local d
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        grep -qs '3D-Artmaker Design' "$d/config/.theme/custom.css" && echo "$d"
    done
    return 0
}

all_data_dirs() {   # Datenordner aller Klipper-Instanzen (mehrere Drucker mit rf-multi oder KIAUH)
    local d
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        [ -d "$d/config" ] && echo "$d"
    done
    return 0
}

theme_foreign() {   # Datenordner -> 0 = dort liegt ein eigenes Design (custom.css ohne unsere Kennung)
    [ -f "$1/config/.theme/custom.css" ] && ! grep -qs '3D-Artmaker Design' "$1/config/.theme/custom.css"
}

theme_apply_all() {   # 3D-Artmaker Design in jede Instanz, eigene Designs bleiben
    local d f same
    for d in $(all_data_dirs); do
        if theme_foreign "$d"; then warn "~/${d##*/}: eigenes Design gefunden, bleibt unverändert"; continue; fi
        same=1
        for f in $THEME_FILES; do cmp -s "$WORK/theme/.theme/$f" "$d/config/.theme/$f" || same=0; done
        if [ "$same" = 1 ]; then ok "~/${d##*/}: Design ist aktuell"
        else theme_copy "$d"; ok "~/${d##*/}: Design eingespielt (Mainsail mit Strg+F5 neu laden)"; fi
    done
    ks_theme_apply
}

# Ab 1.7.52: KlipperScreen-Design "3d-artmaker" in denselben Farben, Logo als Startbild (klipper.svg).
# Symbole kommen aus material-dark (KlipperScreen sucht Bilder nur im Ordner des Designs).
# Gesetzt wird es nur, wenn noch kein eigenes Design gewaehlt ist (leer oder Standard z-bolt).
KS_THEME=3d-artmaker
# KlipperScreen.conf: theme in [main] lesen/setzen. KlipperScreen speichert Menue-Einstellungen
# unten im Block "#~# ..." – der gilt vor dem Teil oben und wird mit angepasst.
KS_CONF_PY='
import re, sys
mode, path = sys.argv[1:3]
try: t = open(path).read()
except OSError: t = ""
mark = "#~# --- Do not edit below"
head, sep, tail = t.partition(mark)
def get_theme(text):
    sec = ""
    val = None
    for line in text.splitlines():
        m = re.match(r"\s*\[([^]]+)\]", line)
        if m: sec = m.group(1).strip(); continue
        m = re.match(r"\s*theme\s*[:=]\s*(.*?)\s*$", line)
        if m and sec == "main": val = m.group(1)
    return val
auto = "\n".join(l[4:] if l.startswith("#~# ") else "" for l in tail.splitlines())
cur = get_theme(auto) or get_theme(head) or ""
if mode == "get":
    print(cur); sys.exit(0)
theme = sys.argv[3]
if get_theme(auto) is not None:
    tail = re.sub(r"(?m)^(#~# theme\s*[:=]\s*).*$", lambda m: m.group(1) + theme, tail, count=1)
if re.search(r"(?m)^\[main\]\s*$", head):
    body = head.split("[main]", 1)[1].split("\n[", 1)[0]
    if re.search(r"(?m)^theme\s*[:=]", body):
        head = re.sub(r"(?m)^(theme\s*[:=]\s*).*$", lambda m: m.group(1) + theme, head, count=1)
    else:
        head = re.sub(r"(?m)^\[main\]\s*$", "[main]\ntheme: " + theme, head, count=1)
else:
    head = "[main]\ntheme: " + theme + "\n\n" + head.lstrip("\n")
sys.stdout.write(head + sep + tail)
'
ks_theme_apply() {
    local ks="$KHOME/KlipperScreen" src="$WORK/theme/klipperscreen/$KS_THEME" conf="$KHOME/printer_data/config/KlipperScreen.conf"
    [ -d "$ks/styles/material-dark/images" ] && [ -d "$src" ] || return 0
    local dest="$ks/styles/$KS_THEME" before after cur
    before=$(cat "$dest"/style.css "$dest"/style.conf "$dest"/images/klipper.svg 2>/dev/null | md5sum)
    urun mkdir -p "$dest/images"
    urun cp -f "$ks/styles/material-dark/images/"* "$dest/images/"
    urun cp -f "$src/style.css" "$src/style.conf" "$dest/"
    urun cp -f "$src/klipper.svg" "$dest/images/klipper.svg"
    # nicht als Aenderung im KlipperScreen-Git zaehlen (Update-Manager)
    if [ -d "$ks/.git/info" ] && ! grep -qsx "styles/$KS_THEME/" "$ks/.git/info/exclude"; then
        echo "styles/$KS_THEME/" > "$WORK/ksx"; chmod a+r "$WORK/ksx"; chmod a+x "$WORK"
        cat "$ks/.git/info/exclude" "$WORK/ksx" 2>/dev/null > "$WORK/ksx2"; chmod a+r "$WORK/ksx2"
        urun cp -f "$WORK/ksx2" "$ks/.git/info/exclude"
    fi
    after=$(cat "$dest"/style.css "$dest"/style.conf "$dest"/images/klipper.svg 2>/dev/null | md5sum)
    cur=$(python3 -c "$KS_CONF_PY" get "$conf")
    local set=0
    case "$cur" in ""|z-bolt) set=1 ;; "$KS_THEME") ;; *) ok "KlipperScreen: eigenes Design „$cur“ bleibt (3D-Artmaker Design im Menü wählbar)" ;; esac
    if [ "$set" = 1 ]; then
        python3 -c "$KS_CONF_PY" set "$conf" "$KS_THEME" > "$WORK/ks.conf" || return 0
        chmod a+r "$WORK/ks.conf"; chmod a+x "$WORK"
        urun cp -f "$WORK/ks.conf" "$conf"
        ok "KlipperScreen: 3D-Artmaker Design gewählt"
    fi
    if [ "$set" = 1 ] || { [ "$before" != "$after" ] && [ "$cur" = "$KS_THEME" ]; }; then
        systemctl is-active -q KlipperScreen 2>/dev/null && srun systemctl restart KlipperScreen && ok "KlipperScreen neu gestartet (Design eingespielt)"
    elif [ "$before" = "$after" ]; then ok "KlipperScreen: Design ist aktuell"
    else ok "KlipperScreen: Design eingespielt"; fi
}

theme_fetch() {   # laedt mainsail-theme.tar.gz und entpackt nach $WORK/theme
    [ -d "$WORK/theme/.theme" ] && return 0
    release_download mainsail-theme.tar.gz
    mkdir -p "$WORK/theme" && tar xzf "$WORK/mainsail-theme.tar.gz" -C "$WORK/theme" || return 1
    chmod -R a+rX "$WORK/theme"
}

theme_copy() {   # Datenordner
    local d="$1" f
    urun mkdir -p "$d/config/.theme"
    for f in $THEME_FILES; do urun cp -f "$WORK/theme/.theme/$f" "$d/config/.theme/$f"; done
}

choose_theme() {
    [ "$HAS_MAINSAIL" = 1 ] || return 0
    ui_yesno "Mainsail-Design" "3D-Artmaker Design für Mainsail einspielen?\n\nMarineblau mit dem 3D-Artmaker Logo, Ordner config/.theme. Bei mehreren Druckern bekommt es jeder. Die Menüpunkte (System Terminal, Firmware-Update) und eigene Designs bleiben.\nEntfernen: custom.css im Ordner .theme bei jedem Drucker löschen.\n3DArtmaker-upgrade hält das Design aktuell." && THEME=1
    return 0
}

# Ab 1.7.51: Neu einrichten (--neu) setzt auch Mainsail zurueck: Einstellungen in der Moonraker-Datenbank
# (Name, Dashboard, Druckerliste, Voreinstellungen, Verlauf …), Webcams und den Ordner .theme (Menuepunkte, Design).
# Vorher kommt alles nach ~/3dartmaker-backup, danach werden die Menuepunkte der Pakete und die Druckerliste
# von rf-multi neu angelegt, Name und Design setzt der Installer wie bei einer neuen Installation.
MAINSAIL_RESET=0; FIL_REMOVE=0
choose_mainsail_reset() {
    # Neue Config ohne 2in1: eine vorhandene Filament-Anzeige (SKIPR) wird entfernt
    [ "$CONFIG_CHOICE" != keep ] && [ "$EXTR" != 2in1 ] && pkg_installed skipr-filament && FIL_REMOVE=1
    [ "$NEU" = 1 ] && [ "$HAS_MAINSAIL" = 1 ] || return 0
    ui_yesno "Mainsail zurücksetzen" "Mainsail auch komplett zurücksetzen?\n\nGelöscht werden alle Mainsail-Einstellungen dieses Druckers: Name, Dashboard, Druckerliste oben links, Temperatur-Voreinstellungen, Befehlsverlauf, Webcams sowie Menüpunkte und Design (Ordner config/.theme).\n\nVorher wird alles nach ~/3dartmaker-backup gesichert. Danach legt der Installer Name, Menüpunkte der Pakete, Druckerliste (rf-multi) und auf Wunsch das Design neu an." && MAINSAIL_RESET=1
    return 0
}

remove_filament() {
    [ "$FIL_REMOVE" = 1 ] || return 0
    head1 "Filament-Anzeige entfernen"
    hint "Kein 2in1-Hotend in der Config, Filament-Anzeige und Menüpunkt „Filament 2in1“ werden nicht gebraucht."
    sapt apt-get remove -y skipr-filament && ok "Filament-Anzeige entfernt (Mainsail mit Strg+F5 neu laden)" || warn "skipr-filament konnte nicht entfernt werden"
}

# Upgrade: Filament-Anzeige installiert, aber die Config hat kein 2in1-Hotend mehr (kein zweiter Extruder-Motor)
upgrade_filament() {
    pkg_installed skipr-filament || return 0
    local cfg="$KHOME/printer_data/config/printer.cfg"
    [ -f "$cfg" ] || return 0
    grep -qsE '^\[(extruder1|extruder_stepper extruder1)\]' "$cfg" && return 0
    has_inc "$cfg" 2in1_hotend.cfg && return 0
    # ohne Rueckfrage: der Menuepunkt passt nur zum 2in1-Hotend
    if printer_busy; then warn "Filament-Anzeige: Der Drucker arbeitet gerade ($BUSY_WHY), Entfernen beim nächsten Upgrade."; return 0; fi
    need_sudo
    FIL_REMOVE=1; remove_filament
}

reset_mainsail() {
    [ "$MAINSAIL_RESET" = 1 ] || return 0
    head1 "Mainsail zurücksetzen"
    local d="$KHOME/$TARGET_DIR" port name ns keys k p
    port=$(moonraker_port "$d")
    if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$TARGET_DIR: Mainsail-Einstellungen, Webcams und .theme sichern und löschen"; return 0; fi
    curl -fs --max-time 3 "http://127.0.0.1:$port/server/info" >/dev/null 2>&1 \
        || { warn "Moonraker antwortet nicht (Port $port), Mainsail nicht zurückgesetzt"; return 0; }
    name="mainsail-$STAMP"; [ "$TARGET_DIR" != printer_data ] && name="mainsail-${PNAME}-$STAMP"
    urun mkdir -p "$KHOME/3dartmaker-backup/$name"
    for ns in mainsail webcams; do
        curl -fs --max-time 5 "http://127.0.0.1:$port/server/database/item?namespace=$ns" > "$WORK/$ns.json" 2>/dev/null || echo '{}' > "$WORK/$ns.json"
        chmod a+r "$WORK/$ns.json"; chmod a+x "$WORK"; urun cp -f "$WORK/$ns.json" "$KHOME/3dartmaker-backup/$name/$ns.json"
    done
    [ -d "$d/config/.theme" ] && urun cp -a "$d/config/.theme" "$KHOME/3dartmaker-backup/$name/theme"
    urun tar czf "$KHOME/3dartmaker-backup/$name.tar.gz" -C "$KHOME/3dartmaker-backup" "$name" && urun rm -rf "$KHOME/3dartmaker-backup/$name"
    ok "Mainsail gesichert: ~/3dartmaker-backup/$name.tar.gz"
    for ns in mainsail webcams; do
        keys=$(python3 -c 'import json,sys
try: v=json.load(open(sys.argv[1]))["result"]["value"]
except Exception: v={}
print("\n".join(v) if isinstance(v,dict) else "")' "$WORK/$ns.json")
        for k in $keys; do
            curl -fs --max-time 5 -X DELETE "http://127.0.0.1:$port/server/database/item?namespace=$ns&key=$k" >/dev/null 2>&1 \
                || warn "Mainsail: $ns/$k konnte nicht gelöscht werden"
        done
    done
    ok "Mainsail-Einstellungen und Webcams gelöscht"
    if [ -d "$d/config/.theme" ]; then urun rm -rf "$d/config/.theme" && ok "Menüpunkte und Design gelöscht (config/.theme)"; fi
    # Menuepunkte der installierten Pakete neu anlegen
    for p in rf-update rf-terminal skipr-update skipr-filament; do
        pkg_installed "$p" && [ -f "/usr/lib/$p/setup_host.py" ] || continue
        srun /usr/bin/python3 "/usr/lib/$p/setup_host.py" install "$KUSER" >/dev/null && ok "Menüpunkt neu: $p"
    done
    if command -v rf-multi >/dev/null 2>&1 && ls -d "$KHOME"/printer_*_data >/dev/null 2>&1; then
        srun rf-multi sync >/dev/null && ok "Druckerliste (rf-multi) neu angelegt"
    fi
    hint "Mainsail im Browser mit Strg+F5 neu laden."
}

install_theme() {
    [ "$THEME" = 1 ] || return 0
    head1 "Mainsail-Design"
    hint "Farben und Logo der Weboberfläche."
    theme_fetch || { warn "Design konnte nicht geladen werden, übersprungen"; return 0; }
    theme_apply_all
}

upgrade_theme() {   # liegt das Design bei einem Drucker, kommt es auf alle
    [ -n "$(theme_dirs)" ] || return 0
    head1 "Mainsail-Design"
    hint "Farben und Logo der Weboberfläche."
    theme_fetch || { warn "Design konnte nicht geladen werden, übersprungen"; return 0; }
    theme_apply_all
}

restart_klipper() {
    [ "$CONFIG_CHANGED" = 1 ] || return 0
    if printer_busy; then warn "Der Drucker arbeitet gerade ($BUSY_WHY). Klipper bitte danach neu starten."; return; fi
    run sudo systemctl restart "$SERVICE" && ok "Klipper neu gestartet ($SERVICE)"
}

# ---------------------------------------------------------------- Z-Max-Endstop (RF2000 / RF2000 v2)
# [rf_z_max] braucht rf_z_max.py aus dem RF-Klipper. Ohne das Modul startet Klipper nicht.
zmax_module() { [ -f "$KHOME/klipper/klippy/extras/rf_z_max.py" ]; }

zmax_strip_if_missing() {   # printer.cfg: [rf_z_max] entfernen, solange Klipper das Modul nicht hat
    [ "$PROBE" = 1 ] && return 0
    zmax_module && return 0
    grep -qs '^\[rf_z_max\]' "$1" || return 0
    awk '/^\[rf_z_max\]/{s=1;next} s&&(/^[[:space:]]*$/||/^\[/){s=0} !s' "$1" > "$WORK/nozmax.cfg"
    chmod a+r "$WORK/nozmax.cfg"; chmod a+x "$WORK"
    urun cp -f "$WORK/nozmax.cfg" "$1"
    warn "Z-Max-Endstop noch nicht eingetragen, dafür ist Klipper zu alt. Erst Firmware-Update in Mainsail ausführen, dann 3DArtmaker-upgrade."
}

klon_module() { grep -qs 'VirtualOutputPin' "$KHOME/klipper/klippy/extras/output_pin.py"; }

klon_strip_if_missing() {   # printer.cfg: [include klon.cfg] entfernen, solange Klipper pin: virtual nicht kennt
    [ "$PROBE" = 1 ] && return 0
    klon_module && return 0
    has_inc "$1" klon.cfg || return 0
    grep -vE "^\[include ($RFD/)?klon\.cfg\]" "$1" > "$WORK/noklon.cfg"
    chmod a+r "$WORK/noklon.cfg"; chmod a+x "$WORK"
    urun cp -f "$WORK/noklon.cfg" "$1"
    warn "Klon-Druck noch nicht eingebunden, dafür ist Klipper zu alt. Erst Firmware-Update in Mainsail ausführen, dann 3DArtmaker-upgrade."
}

# Aendert nur RF2000 und RF2000 v2 auf dem ATmega2560 (an den Pins erkannt) ohne [rf_z_max].
# Rueckgabe 0 = Config braucht den Z-Max-Endstop. Mit Zielordner werden dort die
# geaenderten Dateien geschrieben.
zmax_patch() {   # Config-Ordner [Zielordner]
    python3 - "$1" "${2:-}" <<'PY'
import os, re, sys
cfg, out = sys.argv[1], sys.argv[2]
rdir = os.path.join(cfg, "3D-Artmaker-RF")
rdir = rdir if os.path.isdir(rdir) else cfg
def read(name, base=None):
    try:
        with open(os.path.join(base or cfg, name), encoding="utf-8", newline="") as f:
            return f.read()
    except (OSError, UnicodeDecodeError):
        return ""
printer = read("printer.cfg")
active = printer.split("\n#*# <")[0].replace("\r", "")
def value(section, key):
    m = re.search(r"(?ms)^\[%s\][ \t]*$(.*?)(?=^\[|\Z)" % re.escape(section), active)
    v = m and re.search(r"(?m)^%s[ \t]*[:=][ \t]*([^#;\n]*)" % key, m.group(1))
    return v.group(1).strip().lstrip("^~!").strip() if v else ""
if not (value("stepper_x", "endstop_pin") == "PC2"
        and value("stepper_z", "endstop_pin") == "PC6"
        and value("drv8711 stepper_z", "cs_pin") == "PB6"):
    sys.exit(1)
texts = [active]
for name in re.findall(r"(?m)^\[include ([^\]*?]+)\]", active):
    texts.append(read(name.strip()).replace("\r", ""))
for text in texts:
    if re.search(r"(?m)^\[rf_z_max\]", text):
        sys.exit(1)
    # PH1 schon anders belegt: nichts anfassen
    if any(re.search(r"\bPH1\b", l.split("#")[0]) for l in text.split("\n")):
        sys.exit(1)
if not re.search(r"(?m)^\[stepper_x\]", active):
    sys.exit(1)
if not out:
    sys.exit(0)
def write(name, text):
    with open(os.path.join(out, name), "w", encoding="utf-8", newline="") as f:
        f.write(text)
nl = "\r\n" if "\r\n" in printer else "\n"
block = nl.join([
    "# Z-Max-Endstop am unteren Ende der Z-Achse (Repetier Z_MAX_PIN PH1). Ist er ausgeloest,",
    "# faehrt das Bett nicht weiter nach unten. Objekt ausgeben faehrt bis zum Schalter,",
    "# hoechstens bis seek_limit. Braucht rf_z_max.py aus dem Klipper-Fork.",
    "# Test: Schalter von Hand druecken, QUERY_ENDSTOPS muss dann z_max:TRIGGERED melden.",
    "[rf_z_max]", "pin: ^!PH1", "seek_limit: 210", "", ""])
write("printer.cfg", re.sub(r"(?m)^\[stepper_x\]", lambda m: block + m.group(0), printer, count=1))
# Objekt ausgeben: bis zum Schalter statt auf eine feste Hoehe
display = read("rf_display.cfg", rdir)
if "RF_Z_MAX_SEEK" not in display:
    nl = "\r\n" if "\r\n" in display else "\n"
    old = "    G1 Z{th.axis_maximum.z - 5} F540"
    new = nl.join(["    {% if 'rf_z_max' in printer %}",
                   "    # RF2000: bis zum Z-Max-Endstop, nie weiter",
                   "    RF_Z_MAX_SEEK", "    {% else %}", old, "    {% endif %}"])
    pat = r"(?ms)(^\[gcode_macro _RF_OUTPUT_OBJECT\](?:(?!^\[).)*?)^%s(?=\r?$)" % re.escape(old)
    text, n = re.subn(pat, lambda m: m.group(1) + new, display)
    if n == 1:
        write("rf_display.cfg", text)
sys.exit(0)
PY
}

klipper_service_for() {   # Datenordner -> Dienst, der dessen printer.cfg nutzt
    local u t
    for u in $(systemctl list-unit-files 'klipper*.service' --no-legend 2>/dev/null | awk '{print $1}'); do
        t=$(systemctl cat "$u" 2>/dev/null)
        [[ "$t" == *"$1/config/printer.cfg"* || "$t" == *"$1/systemd/"* ]] && { echo "$u"; return 0; }
    done
    return 1
}

moonraker_port() {   # Datenordner
    local p
    p=$(awk '/^\[/{s=($0 ~ /^\[server\]/)} s&&/^port[ \t]*[:=]/{sub(/^port[ \t]*[:=][ \t]*/,""); print int($0); exit}' "$1/config/moonraker.conf" 2>/dev/null)
    echo "${p:-7125}"
}

klipper_state() {   # Moonraker-Port -> ready, startup, error, shutdown oder leer
    curl -fs --max-time 3 "http://127.0.0.1:$1/printer/info" 2>/dev/null \
        | python3 -c 'import json,sys; print(json.load(sys.stdin)["result"]["state"])' 2>/dev/null
}

klipper_wait() {   # Moonraker-Port -> 0 = bereit (bis etwa 70 s, im Terminal mit Drehsymbol)
    local s tries=0 rc=1 t0=$SECONDS next=$((SECONDS + 5)) i=0
    [ "$FANCY" = 1 ] && tput civis 2>/dev/null
    while [ $((SECONDS - t0)) -lt 70 ]; do
        if [ "$SECONDS" -ge "$next" ]; then
            s=$(klipper_state "$1"); tries=$((tries + 1)); next=$((SECONDS + 2))
            [ "$s" = ready ] && { rc=0; break; }
            [ "$s" = error ] && [ "$tries" -gt 5 ] && break
        fi
        if [ "$FANCY" = 1 ]; then
            printf '\r\e[K  %s%s%s Klipper startet neu %s%d s%s' "$A" "${SPIN[i++ % 10]}" "$N" "$GR" $((SECONDS - t0)) "$N"
            sleep 0.12
        else sleep 1; fi
    done
    [ "$FANCY" = 1 ] && { printf '\r\e[K'; tput cnorm 2>/dev/null; }
    return "$rc"
}

upgrade_zmax() {
    [ "$FORK" = 1 ] || return 0
    local d todo=()
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        [ -f "$d/config/printer.cfg" ] && zmax_patch "$d/config" && todo+=("$d")
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "Z-Max-Endstop (RF2000 / RF2000 v2)"
    if ! zmax_module; then
        warn "Dafür ist Klipper noch zu alt. Erst in Mainsail Firmware-Update → Update starten, danach 3DArtmaker-upgrade noch einmal ausführen."
        return 0
    fi
    local list=""; for d in "${todo[@]}"; do list+="  ~/${d##*/}\n"; done
    ui_yesno "Z-Max-Endstop" "Z-Max-Endstop (Pin PH1) eintragen? Das Bett fährt dann nicht weiter nach unten, wenn der Schalter ausgelöst ist.\n\n$list\nprinter.cfg bekommt [rf_z_max], \"Objekt ausgeben\" in rf_display.cfg fährt bis zum Schalter. Vorher wird die Config gesichert, danach startet Klipper neu." || return 0
    local name c svc port before new f
    for d in "${todo[@]}"; do
        name=${d##*/}; c="$d/config"; port=$(moonraker_port "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: [rf_z_max] eintragen, $svc neu starten"; continue; fi
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-zmax-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        new="$WORK/zmax-$name"; mkdir -p "$new/neu" "$new/alt"
        zmax_patch "$c" "$new/neu" || { warn "~/$name: Config konnte nicht angepasst werden, nichts geändert"; continue; }
        before=$(klipper_state "$port")
        for f in "$new/neu"/*.cfg; do cp "$(rfpath "$c" "${f##*/}")" "$new/alt/"; done
        chmod a+x "$WORK"; chmod -R a+rX "$new"
        for f in "$new/neu"/*.cfg; do urun cp -f "$f" "$(rfpath "$c" "${f##*/}")"; done
        [ -f "$new/neu/rf_display.cfg" ] || grep -qs RF_Z_MAX_SEEK "$(rfpath "$c" rf_display.cfg)" \
            || warn "~/$name: \"Objekt ausgeben\" nicht angepasst (eigenes Makro). Der Endstop schützt trotzdem."
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then
            ok "~/$name: Z-Max-Endstop eingetragen, $svc neu gestartet"
        elif [ "$before" = ready ]; then
            for f in "$new/alt"/*.cfg; do urun cp -f "$f" "$(rfpath "$c" "${f##*/}")"; done
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte Config ist wieder eingespielt (siehe klippy.log)"
            continue
        else
            warn "~/$name: eingetragen. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."
        fi
        warn "~/$name: Jetzt den Schalter testen: QUERY_ENDSTOPS meldet frei z_max:open und von Hand gedrückt z_max:TRIGGERED. Sonst \"Objekt ausgeben\" nicht benutzen."
    done
}

# ---------------------------------------------------------------- Makro OBJEKT_AUSGEBEN
# "Objekt ausgeben" als Knopf in Mainsail. Wird nur an eine vorhandene rf_display.cfg angehaengt.
output_macro_missing() {   # Config-Ordner
    grep -qs '^\[gcode_macro _RF_OUTPUT_OBJECT\]' "$(rfpath "$1" rf_display.cfg)" \
        && ! grep -qsi '^\[gcode_macro OBJEKT_AUSGEBEN\]' "$1"/*.cfg "$1/$RFD"/*.cfg
}

output_macro_block() {
    cat <<'CFG'

# Knopf in Mainsail: Objekt ausgeben wie im Display-Menue (waehrend eines Drucks gesperrt)
[gcode_macro OBJEKT_AUSGEBEN]
description: Bett nach unten und nach vorne, Motoren aus (vorher alle Achsen homen)
gcode:
    {% if printer.print_stats.state in ["printing", "paused"] %}
    RESPOND TYPE=error MSG="Objekt ausgeben: Nicht waehrend eines Drucks."
    {% else %}
    _RF_OUTPUT_OBJECT
    {% endif %}
CFG
}

upgrade_output_macro() {
    [ "$FORK" = 1 ] || return 0
    local d todo=()
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        output_macro_missing "$d/config" && todo+=("$d")
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "Makro OBJEKT_AUSGEBEN"
    local list=""; for d in "${todo[@]}"; do list+="  ~/${d##*/}\n"; done
    ui_yesno "Objekt ausgeben" "\"Objekt ausgeben\" als Makro-Knopf in Mainsail anlegen?\n\n$list\nDas Makro wird an die rf_display.cfg angehängt, danach startet Klipper neu." || return 0
    local name c r svc port before
    for d in "${todo[@]}"; do
        name=${d##*/}; c="$d/config"; port=$(moonraker_port "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: Makro anhängen, $svc neu starten"; continue; fi
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-makro-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        r=$(rfdir "$c")
        cp "$r/rf_display.cfg" "$WORK/rf_display.alt" || continue
        { cat "$WORK/rf_display.alt"; output_macro_block; } > "$WORK/rf_display.neu"
        chmod a+x "$WORK"; chmod a+r "$WORK/rf_display.alt" "$WORK/rf_display.neu"
        before=$(klipper_state "$port")
        urun cp -f "$WORK/rf_display.neu" "$r/rf_display.cfg"
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then ok "~/$name: Makro OBJEKT_AUSGEBEN angelegt (Mainsail neu laden)"
        elif [ "$before" = ready ]; then
            urun cp -f "$WORK/rf_display.alt" "$r/rf_display.cfg"
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte rf_display.cfg ist wieder eingespielt"
        else warn "~/$name: Makro angehängt. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
    done
}

# ---------------------------------------------------------------- Extrudieren ohne Bewegung
# Ab 1.7.19: max_extrude_only_distance mindestens 80 mm in jedem [extruder*]. Mit 50 mm brach
# z. B. das Entladen mit "Extrude only move too long (55.000mm vs 50.000mm)" ab.
EXTRUDE_MIN=80
extrude_patch() {   # printer.cfg [Zieldatei] -> 0 = muss geaendert werden
    python3 - "$1" "${2:-}" "$EXTRUDE_MIN" <<'PY'
import re, sys
src, out, want = sys.argv[1], sys.argv[2], float(sys.argv[3])
try:
    with open(src, encoding="utf-8", newline="") as f:
        text = f.read()
except (OSError, UnicodeDecodeError):
    sys.exit(1)
head, sep, tail = text.partition("\n#*# <")
pat = r"(?ms)(^\[extruder[0-9]*\][ \t]*\r?$(?:(?!^\[).)*?^max_extrude_only_distance[ \t]*[:=][ \t]*)([0-9.]+)"
hits = [m for m in re.finditer(pat, head) if float(m.group(2)) < want]
if not hits:
    sys.exit(1)
if out:
    for m in reversed(hits):
        head = head[:m.start(2)] + "%g.0" % want + head[m.end(2):]
    with open(out, "w", encoding="utf-8", newline="") as f:
        f.write(head + sep + tail)
sys.exit(0)
PY
}

upgrade_extrude() {
    local d todo=()
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        [ -f "$d/config/printer.cfg" ] && extrude_patch "$d/config/printer.cfg" && todo+=("$d")
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "Extrudieren ohne Bewegung"
    local list=""; for d in "${todo[@]}"; do list+="  ~/${d##*/}\n"; done
    ui_yesno "Extruder" "max_extrude_only_distance auf $EXTRUDE_MIN mm setzen? Mit dem alten Wert bricht z. B. das Entladen mit \"Extrude only move too long\" ab.\n\n$list\nVorher wird die Config gesichert, danach startet Klipper neu." || return 0
    local name c svc port before
    for d in "${todo[@]}"; do
        name=${d##*/}; c="$d/config"; port=$(moonraker_port "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: max_extrude_only_distance $EXTRUDE_MIN, $svc neu starten"; continue; fi
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-extrude-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        cp "$c/printer.cfg" "$WORK/extrude.alt" || continue
        extrude_patch "$c/printer.cfg" "$WORK/extrude.neu" || { warn "~/$name: Config konnte nicht angepasst werden, nichts geändert"; continue; }
        chmod a+x "$WORK"; chmod a+r "$WORK/extrude.alt" "$WORK/extrude.neu"
        before=$(klipper_state "$port")
        urun cp -f "$WORK/extrude.neu" "$c/printer.cfg"
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then ok "~/$name: max_extrude_only_distance $EXTRUDE_MIN, $svc neu gestartet"
        elif [ "$before" = ready ]; then
            urun cp -f "$WORK/extrude.alt" "$c/printer.cfg"
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte printer.cfg ist wieder eingespielt"
        else warn "~/$name: geändert. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
    done
}

# ---------------------------------------------------------------- Z-Geschwindigkeit (ATmega2560)
# Ab 1.7.11: max_z_velocity hoechstens 20 mm/s. Die Z-Achse hat 2560 Schritte/mm,
# schneller schafft der ATmega2560 nicht (MCU-Shutdown "Rescheduled timer in the past",
# z. B. PRINT_END mit M220 S136). Erkannt am DRV8711 von Z (nur RF-Boards).
zvel_patch() {   # printer.cfg [Zieldatei] -> 0 = muss geaendert werden
    python3 - "$1" "${2:-}" <<'PY'
import re, sys
src, out = sys.argv[1], sys.argv[2]
try:
    with open(src, encoding="utf-8", newline="") as f:
        text = f.read()
except (OSError, UnicodeDecodeError):
    sys.exit(1)
head, sep, tail = text.partition("\n#*# <")
if not re.search(r"(?m)^\[drv8711 stepper_z\][ \t]*\r?$", head):
    sys.exit(1)
pat = r"(?ms)(^\[printer\][ \t]*\r?$(?:(?!^\[).)*?^max_z_velocity[ \t]*[:=][ \t]*)([0-9.]+)"
m = re.search(pat, head)
if not m or float(m.group(2)) <= 20:
    sys.exit(1)
if out:
    head = head[:m.start(2)] + "20" + head[m.end(2):]
    with open(out, "w", encoding="utf-8", newline="") as f:
        f.write(head + sep + tail)
sys.exit(0)
PY
}

upgrade_zvel() {
    local d todo=()
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        [ -f "$d/config/printer.cfg" ] && zvel_patch "$d/config/printer.cfg" && todo+=("$d")
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "Z-Geschwindigkeit (ATmega2560)"
    local list=""; for d in "${todo[@]}"; do list+="  ~/${d##*/}\n"; done
    ui_yesno "Z-Geschwindigkeit" "max_z_velocity auf 20 mm/s setzen? Schnellere Z-Fahrten schafft das ATmega-Board nicht (MCU-Shutdown \"Rescheduled timer in the past\", z. B. am Druckende mit erhöhter Geschwindigkeit).\n\n$list\nVorher wird die Config gesichert, danach startet Klipper neu." || return 0
    local name c svc port before
    for d in "${todo[@]}"; do
        name=${d##*/}; c="$d/config"; port=$(moonraker_port "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: max_z_velocity 20, $svc neu starten"; continue; fi
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-zvel-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        cp "$c/printer.cfg" "$WORK/zvel.alt" || continue
        zvel_patch "$c/printer.cfg" "$WORK/zvel.neu" || { warn "~/$name: Config konnte nicht angepasst werden, nichts geändert"; continue; }
        chmod a+x "$WORK"; chmod a+r "$WORK/zvel.alt" "$WORK/zvel.neu"
        before=$(klipper_state "$port")
        urun cp -f "$WORK/zvel.neu" "$c/printer.cfg"
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then ok "~/$name: max_z_velocity 20, $svc neu gestartet"
        elif [ "$before" = ready ]; then
            urun cp -f "$WORK/zvel.alt" "$c/printer.cfg"
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte printer.cfg ist wieder eingespielt"
        else warn "~/$name: geändert. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
    done
}

# ---------------------------------------------------------------- Makro M600 (ab 1.7.12)
# Altes M600 (parkte nach PAUSE auf X50 Y50 ueber dem Teil, zog 5 mm extra zurueck,
# Heizung nach 10 min aus) durch das neue ersetzen. Nur das unveraenderte Makro aus dem
# Config Creator, und nur wenn Mainsails PAUSE die Parkposition annimmt.
m600_patch() {   # Config-Ordner [Zieldatei] -> 0 = muss geaendert werden
    python3 - "$1" "${2:-}" <<'PY'
import os, re, sys
cfg, out = sys.argv[1], sys.argv[2]
rdir = os.path.join(cfg, "3D-Artmaker-RF")
rdir = rdir if os.path.isdir(rdir) else cfg
def read(name, base=None):
    try:
        with open(os.path.join(base or cfg, name), encoding="utf-8", newline="") as f:
            return f.read()
    except (OSError, UnicodeDecodeError):
        return ""
text = read("macros.cfg", rdir)
nl = "\r\n" if "\r\n" in text else "\n"
t = text.replace("\r\n", "\n")
pat = re.compile(r"(?ms)^\[gcode_macro M600\][ \t]*\n(?:(?!^\[).)*?^[ \t]*RESPOND MSG=\"M600: Filamentwechsel\. Wechseln Sie das Filament, und rufen Sie dann RESUME auf\.\"[ \t]*\n")
m = pat.search(t)
if not m or len(pat.findall(t)) != 1:
    sys.exit(1)
old = m.group(0)
if not all(k in old for k in ("default(50)", "PAUSE\n", "G1 E-5 F2700", "G1 X{X} Y{Y} F6000")):
    sys.exit(1)
ms = read("mainsail.cfg")
if "_TOOLHEAD_PARK_PAUSE_CANCEL {rawparams}" not in ms:
    sys.exit(1)
if not out:
    sys.exit(0)
NEW = """[gcode_macro M600]
description: Filamentwechsel: Druck pausieren und parken, nach dem Wechsel RESUME
gcode:
    # Orca: Drucker -> Maschinen-G-Code -> Farbwechsel-G-Code: M600
    {% set max = printer.toolhead.axis_maximum %}
    {% set origin = printer.gcode_move.homing_origin %}
    {% set pos = printer.gcode_move.gcode_position %}
    # Parkposition des Kopfes (ohne Duesenversatz): links, Bett vorne
    {% set X = params.X|default(0)|float - origin.x %}
    {% set Y = params.Y|default(max.y - 5)|float - origin.y %}
    # Anheben um Z mm, hoechstens bis Z max
    {% set Z = [pos.z + params.Z|default(10)|float, max.z - origin.z]|min %}
    # So lange bleiben Heizung und Motoren in der Pause an (Klipper-Standard 600 s)
    {% set T = params.TIMEOUT|default(1800)|int %}

    SET_IDLE_TIMEOUT TIMEOUT={T}
    # PAUSE zieht 1 mm zurueck, RESUME schiebt ihn wieder vor und faehrt zurueck
    PAUSE X={X} Y={Y} Z_MIN={Z}
    RESPOND MSG="M600: Filament wechseln (Duese bleibt heiss), etwas Filament durchschieben, dann RESUME."
"""
t = t[:m.start()] + NEW + t[m.end():]
with open(out, "w", encoding="utf-8", newline="") as f:
    f.write(t.replace("\n", nl))
sys.exit(0)
PY
}

upgrade_m600() {
    local d todo=()
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        [ -f "$(rfpath "$d/config" macros.cfg)" ] && m600_patch "$d/config" && todo+=("$d")
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "Makro M600 (Filamentwechsel)"
    local list=""; for d in "${todo[@]}"; do list+="  ~/${d##*/}\n"; done
    ui_yesno "Filamentwechsel M600" "Neues M600 einspielen? Das alte parkte über dem Druckteil, zog 5 mm zu viel zurück und nach 10 Minuten gingen Heizung und Motoren aus. Das neue parkt links bei Bett vorne, hebt Z um 10 mm und lässt die Düse 30 Minuten heiß.\n\n$list\nIn Orca beim Single Hotend: Farbwechsel-G-Code M600. Vorher wird die Config gesichert, danach startet Klipper neu." || return 0
    local name c r svc port before
    for d in "${todo[@]}"; do
        name=${d##*/}; c="$d/config"; port=$(moonraker_port "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: M600 ersetzen, $svc neu starten"; continue; fi
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-m600-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        r=$(rfdir "$c")
        cp "$r/macros.cfg" "$WORK/m600.alt" || continue
        m600_patch "$c" "$WORK/m600.neu" || { warn "~/$name: Makro konnte nicht ersetzt werden, nichts geändert"; continue; }
        chmod a+x "$WORK"; chmod a+r "$WORK/m600.alt" "$WORK/m600.neu"
        before=$(klipper_state "$port")
        urun cp -f "$WORK/m600.neu" "$r/macros.cfg"
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then ok "~/$name: neues M600, $svc neu gestartet"
        elif [ "$before" = ready ]; then
            urun cp -f "$WORK/m600.alt" "$r/macros.cfg"
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte macros.cfg ist wieder eingespielt"
        else warn "~/$name: geändert. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
    done
}

zjog_patch() {   # z_tasten.cfg [Zieldatei] -> 0 = muss geaendert werden
    python3 - "$1" "${2:-}" <<'PY'
import re, sys
src, out = sys.argv[1], sys.argv[2]
try:
    with open(src, encoding="utf-8", newline="") as f:
        text = f.read()
except (OSError, UnicodeDecodeError):
    sys.exit(1)
m = re.search(r"(?ms)^\[z_jog\][ \t]*\r?$(?:(?!^\[).)*", text)
if not m:
    sys.exit(1)
sec = m.group(0)
d = re.search(r"(?m)^(hold_delay[ \t]*[:=][ \t]*)([0-9.]+)", sec)
st = re.search(r"(?m)^(variable_step[ \t]*[:=][ \t]*)([0-9.]+)", text)
if not d or not st:
    sys.exit(1)
delay, step = float(d.group(2)), float(st.group(2))
# bekannte alte Staende: 2 s + 0,03 mm (bis 1.7.15) und zwei Zwischenstaende vom 30.11.2026
if (delay, step) not in ((2.0, 0.03), (0.01, 0.03), (0.01, 0.0)):
    sys.exit(1)
if out:
    sec = sec[:d.start(2)] + "0.25" + sec[d.end(2):]
    sec = re.sub(r"(?m)^(hold_speed[ \t]*[:=][ \t]*)8(\.0)?[ \t]*$", r"\g<1>9.0", sec)
    text = text[:m.start()] + sec + text[m.end():]
    text = re.sub(r"(?m)^(variable_step[ \t]*[:=][ \t]*)[0-9.]+[ \t]*$", r"\g<1>0.01", text, count=1)
    new = ("# Kurz tippen: 0,01 mm. Laenger als 0,25 s halten: Das Bett faehrt mit 9 mm/s,\n"
           "# bis die Taste losgelassen wird (wie in der RF-Firmware).\n")
    text = re.sub(r"(?ms)(^# Z_DOWN erhoeht Z[^\n]*\n).*?(^# Waehrend eines Drucks)",
                  lambda k: k.group(1) + new + k.group(2), text, count=1)
    with open(out, "w", encoding="utf-8", newline="") as f:
        f.write(text)
sys.exit(0)
PY
}

upgrade_zjog() {
    local d todo=()
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        [ -f "$(rfpath "$d/config" z_tasten.cfg)" ] && zjog_patch "$(rfpath "$d/config" z_tasten.cfg)" && todo+=("$d")
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "Z-Tasten: kurz tippen und halten"
    local list=""; for d in "${todo[@]}"; do list+="  ~/${d##*/}\n"; done
    ui_yesno "Z-Tasten" "Z-Tasten wie in der RF-Firmware einstellen? Kurz tippen fährt dann 0,01 mm, länger als 0,25 s halten fährt das Bett mit 9 mm/s, bis du loslässt. Bisher fuhr ein kurzer Druck 0,03 mm und erst nach 2 Sekunden Halten fuhr das Bett durchgehend.\n\n$list\nVorher wird die Config gesichert, danach startet Klipper neu." || return 0
    local name c r svc port before
    for d in "${todo[@]}"; do
        name=${d##*/}; c="$d/config"; port=$(moonraker_port "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: Z-Tasten tippen und halten, $svc neu starten"; continue; fi
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-zjog-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        r=$(rfdir "$c")
        cp "$r/z_tasten.cfg" "$WORK/zjog.alt" || continue
        zjog_patch "$r/z_tasten.cfg" "$WORK/zjog.neu" || { warn "~/$name: Config konnte nicht angepasst werden, nichts geändert"; continue; }
        chmod a+x "$WORK"; chmod a+r "$WORK/zjog.alt" "$WORK/zjog.neu"
        before=$(klipper_state "$port")
        urun cp -f "$WORK/zjog.neu" "$r/z_tasten.cfg"
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then ok "~/$name: Z-Tasten tippen und halten, $svc neu gestartet"
        elif [ "$before" = ready ]; then
            urun cp -f "$WORK/zjog.alt" "$r/z_tasten.cfg"
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte z_tasten.cfg ist wieder eingespielt"
        else warn "~/$name: geändert. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
    done
}

scroll_patch() {   # rf_display.cfg [Zieldatei] -> 0 = Statuszeile / Dateiname laufen noch nicht
    python3 - "$1" "${2:-}" <<'PY'
import re, sys
src, out = sys.argv[1], sys.argv[2]
try:
    with open(src, encoding="utf-8", newline="") as f:
        text = f.read()
except (OSError, UnicodeDecodeError):
    sys.exit(1)
if "scroll(" in text:
    sys.exit(1)
new, n1 = re.subn(r'(?m)^text: \{ render\("_rf_status"\)\|trim \}[ \t]*$',
                  'text: { scroll(render("_rf_status")|trim) if scroll is defined else render("_rf_status")|trim }', text)
new, n2 = re.subn(r'(?m)^text: \{ \(printer\.print_stats\.filename or "Kein Druck"\)\[:(\d+)\] \}[ \t]*$',
                  lambda m: 'text: { scroll(printer.print_stats.filename or "Kein Druck") if scroll is defined else '
                            '(printer.print_stats.filename or "Kein Druck")[:%s] }' % m.group(1), new)
if not n1 and not n2:
    sys.exit(1)
if out:
    with open(out, "w", encoding="utf-8", newline="") as f:
        f.write(new)
sys.exit(0)
PY
}

upgrade_scroll() {
    [ "$FORK" = 1 ] || return 0
    local d todo=()
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        [ -f "$(rfpath "$d/config" rf_display.cfg)" ] && scroll_patch "$(rfpath "$d/config" rf_display.cfg)" && todo+=("$d")
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "Lauftext am Display"
    local list=""; for d in "${todo[@]}"; do list+="  ~/${d##*/}\n"; done
    ui_yesno "Lauftext" "Lange Texte am Display durchlaufen lassen? Die Statuszeile (z. B. M117-Meldungen) und der Dateiname laufen dann durch, statt abgeschnitten zu werden. Lange Menüpunkte laufen mit dem aktuellen RF-Klipper schon von selbst.\n\n$list\nVorher wird die Config gesichert, danach startet Klipper neu." || return 0
    local name c r svc port before
    for d in "${todo[@]}"; do
        name=${d##*/}; c="$d/config"; port=$(moonraker_port "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: Lauftext am Display, $svc neu starten"; continue; fi
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-scroll-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        r=$(rfdir "$c")
        cp "$r/rf_display.cfg" "$WORK/scroll.alt" || continue
        scroll_patch "$r/rf_display.cfg" "$WORK/scroll.neu" || { warn "~/$name: Config konnte nicht angepasst werden, nichts geändert"; continue; }
        chmod a+x "$WORK"; chmod a+r "$WORK/scroll.alt" "$WORK/scroll.neu"
        before=$(klipper_state "$port")
        urun cp -f "$WORK/scroll.neu" "$r/rf_display.cfg"
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then ok "~/$name: Lauftext am Display, $svc neu gestartet"
        elif [ "$before" = ready ]; then
            urun cp -f "$WORK/scroll.alt" "$r/rf_display.cfg"
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte rf_display.cfg ist wieder eingespielt"
        else warn "~/$name: geändert. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
    done
}

keystep_patch() {   # rf_display.cfg [Zieldatei] -> 0 = Temperaturen/Lüfter noch in 5er-Schritten
    python3 - "$1" "${2:-}" <<'PY'
import re, sys
src, out = sys.argv[1], sys.argv[2]
try:
    with open(src, encoding="utf-8", newline="") as f:
        text = f.read()
except (OSError, UnicodeDecodeError):
    sys.exit(1)
n = 0
def fix(m):
    global n
    blk, k = re.subn(r'(?m)^input_step:[ \t]*5(\.0)?[ \t]*$', 'input_step: 1', m.group(0), count=1)
    n += k
    return blk
text = re.sub(r'(?ms)^\[menu rf (ext bed|ext t0|ext t1|fan speed)\][ \t]*\n.*?(?=^\[|\Z)', fix, text)
if not n:
    sys.exit(1)
if out:
    with open(out, "w", encoding="utf-8", newline="") as f:
        f.write(text)
sys.exit(0)
PY
}

upgrade_keystep() {
    [ "$FORK" = 1 ] || return 0
    # Erst wenn Klipper die Tasten wiederholt (Fork ab 2026-12-03), sonst wären es nur noch 1er-Schritte
    grep -qs key_repeat_delay "$KHOME/klipper/klippy/extras/display/menu_keys.py" || return 0
    local d todo=()
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        [ -f "$(rfpath "$d/config" rf_display.cfg)" ] && keystep_patch "$(rfpath "$d/config" rf_display.cfg)" && todo+=("$d")
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "Temperatur am Display"
    local list=""; for d in "${todo[@]}"; do list+="  ~/${d##*/}\n"; done
    ui_yesno "Temperatur am Display" "Temperaturen und Lüfter am Display in 1er-Schritten ändern? Hältst du die Taste hoch oder runter, kommen erst 5 einzelne Schritte, danach geht es in 5er-Schritten weiter.\n\n$list\nVorher wird die Config gesichert, danach startet Klipper neu." || return 0
    local name c r svc port before
    for d in "${todo[@]}"; do
        name=${d##*/}; c="$d/config"; port=$(moonraker_port "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: Temperatur am Display in 1er-Schritten, $svc neu starten"; continue; fi
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-keystep-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        r=$(rfdir "$c")
        cp "$r/rf_display.cfg" "$WORK/keystep.alt" || continue
        keystep_patch "$r/rf_display.cfg" "$WORK/keystep.neu" || { warn "~/$name: Config konnte nicht angepasst werden, nichts geändert"; continue; }
        chmod a+x "$WORK"; chmod a+r "$WORK/keystep.alt" "$WORK/keystep.neu"
        before=$(klipper_state "$port")
        urun cp -f "$WORK/keystep.neu" "$r/rf_display.cfg"
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then ok "~/$name: Temperatur am Display in 1er-Schritten, $svc neu gestartet"
        elif [ "$before" = ready ]; then
            urun cp -f "$WORK/keystep.alt" "$r/rf_display.cfg"
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte rf_display.cfg ist wieder eingespielt"
        else warn "~/$name: geändert. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
    done
}

hbscan_patch() {   # CONFIGORDNER [ZIELORDNER] -> 0 = Matrix Scan noch ohne rf_heatbed_scan
    python3 - "$1" "${2:-}" <<'PY'
import os, re, sys
src, out = sys.argv[1], sys.argv[2]
rdir = os.path.join(src, "3D-Artmaker-RF")
rdir = rdir if os.path.isdir(rdir) else src
def rd(n):
    with open(os.path.join(src if n == "printer.cfg" else rdir, n), encoding="utf-8", newline="") as f:
        return f.read()
try:
    pc, disp = rd("printer.cfg"), rd("rf_display.cfg")
except (OSError, UnicodeDecodeError):
    sys.exit(1)
if (re.search(r'(?m)^\[rf_heatbed_scan\]', pc) or not re.search(r'(?m)^\[rf1000_load_cell_probe\]', pc)
        or "RF_HEATBED_SCAN" in disp):
    sys.exit(1)
def sec(name):
    m = re.search(r'(?ms)^\[' + re.escape(name) + r'\][ \t]*\n(.*?)(?=^\[|\Z)', pc)
    return m.group(1) if m else ""
def val(name, key):
    m = re.search(r'(?m)^' + key + r'[ \t]*[:=][ \t]*(-?[0-9.]+)', sec(name))
    return float(m.group(1)) if m else None
xmax, ype, ymax = val("stepper_x", "position_max"), val("stepper_y", "position_endstop"), val("stepper_y", "position_max")
if None in (xmax, ype, ymax):
    sys.exit(1)
yhome = -ype
ytravel = ymax + yhome
scan_y = 290. if ytravel >= 290 else ytravel        # Y-Fahrweg der RF-Firmware: RF2000 v2 290, sonst 245
dual = bool(re.search(r'(?m)^\[extruder1\]', pc))
xs, xe = (0. if dual else 15.), xmax - 5
ys, ye = 30 - yhome, min(scan_y - 5 - yhome, ymax)
f = lambda v: ("%.3f" % v).rstrip("0").rstrip(".")
block = ("[rf_heatbed_scan]\n"
         "# Matrix Scan mit dem Messverfahren der RF-Firmware (RF_HEATBED_SCAN, Display: Konfiguration > Z Kalibrierung).\n"
         "# Raster alle 20 mm (X ab %s, Y ab Schalter + 30 mm = Y %s, der Y-Schalter liegt bei Y -%s).\n"
         "# Abbrechen: Zurueck-Taste am Display 1 s halten.\n"
         "scan_start: %s,%s\nscan_end: %s,%s\nscan_step: 20\ncalibration_point: 100,%s\n"
         % (f(xs), f(ys), f(yhome), f(xs), f(ys), f(xe), f(ye), f(100 - yhome)))
m = re.search(r'(?ms)^\[bed_mesh\][ \t]*\n.*?(?=^\[|^#\*#|\Z)', pc)
if m:
    body = m.group(0).rstrip("\n") + "\n\n\n"
    pc = pc[:m.start()] + body + block + "\n\n" + pc[m.end():]
else:
    i = pc.find("#*# <---")
    i = len(pc) if i < 0 else i
    pc = pc[:i].rstrip("\n") + "\n\n\n" + block + "\n" + pc[i:]
macro = """# Matrix Scan mit dem Messverfahren der RF-Firmware (RF_HEATBED_SCAN, Modul rf_heatbed_scan):
# referenzieren, direkt zum ersten Rasterpunkt, alle 20 mm messen, Bettnetz speichern.
# BED=60 = PLA, BED=100 = ABS (mit Duese, 10 min warten, danach Korrektur bei Drucktemperatur).
# Ohne [rf_heatbed_scan] in der printer.cfg wie bisher mit BED_CALIBRATE.
[gcode_macro _RF_MATRIX_SCAN]
gcode:
    {% set bed = params.BED|default(0)|int %}
    {% if printer.configfile.settings.rf_heatbed_scan is defined %}
    RF_HEATBED_SCAN MODE={2 if bed >= 100 else (1 if bed > 0 else 0)}
    {% else %}
    {% if bed > 0 %}
    M117 Heize Bett auf {bed}...
    M190 S{bed}
    {% endif %}
    {% if printer.toolhead.homed_axes != "xyz" %}
    G28
    {% endif %}
    M117 Matrix Scan...
    BED_CALIBRATE
    {% endif %}
"""
disp, n = re.subn(r'(?s)(?:# Matrix Scan: referenzieren[^\n]*\n(?:#[^\n]*\n)*)?\[gcode_macro _RF_MATRIX_SCAN\]\n'
                  r'gcode:\n(?:[ \t]+[^\n]*\n|[ \t]*\n(?=[ \t]))*', lambda m: macro, disp, count=1)
if not n:
    sys.exit(1)
if out:
    for name, text in (("printer.cfg", pc), ("rf_display.cfg", disp)):
        with open(os.path.join(out, name), "w", encoding="utf-8", newline="") as fh:
            fh.write(text)
sys.exit(0)
PY
}

upgrade_hbscan() {
    [ "$FORK" = 1 ] || return 0
    # Erst wenn Klipper das Modul hat (Fork ab 2026-12-03)
    [ -f "$KHOME/klipper/klippy/extras/rf_heatbed_scan.py" ] || return 0
    local d todo=()
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        [ -f "$(rfpath "$d/config" rf_display.cfg)" ] && hbscan_patch "$d/config" && todo+=("$d")
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "Matrix Scan mit dem Verfahren der RF-Firmware"
    local list=""; for d in "${todo[@]}"; do list+="  ~/${d##*/}\n"; done
    ui_yesno "Matrix Scan" "Matrix Scan am Display mit dem Verfahren der RF-Firmware? Er fährt nach dem Referenzieren direkt zum ersten Rasterpunkt, misst alle 20 mm in Schlangenlinie mit dem Verfahren der RF-Firmware und speichert das Bettnetz. PLA/ABS heizen auch die Düse und korrigieren am Ende bei Drucktemperatur.\n\n$list\nprinter.cfg bekommt [rf_heatbed_scan], rf_display.cfg das neue Makro. Vorher wird die Config gesichert, danach startet Klipper neu." || return 0
    local name c r svc port before
    for d in "${todo[@]}"; do
        name=${d##*/}; c="$d/config"; port=$(moonraker_port "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: Matrix Scan mit rf_heatbed_scan, $svc neu starten"; continue; fi
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-hbscan-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        mkdir -p "$WORK/hbscan.alt" "$WORK/hbscan.neu"
        r=$(rfdir "$c")
        cp "$c/printer.cfg" "$r/rf_display.cfg" "$WORK/hbscan.alt/" || continue
        hbscan_patch "$c" "$WORK/hbscan.neu" || { warn "~/$name: Config konnte nicht angepasst werden, nichts geändert"; continue; }
        chmod a+x "$WORK" "$WORK/hbscan.alt" "$WORK/hbscan.neu"; chmod a+r "$WORK"/hbscan.alt/* "$WORK"/hbscan.neu/*
        before=$(klipper_state "$port")
        urun cp -f "$WORK/hbscan.neu/printer.cfg" "$c/printer.cfg"
        urun cp -f "$WORK/hbscan.neu/rf_display.cfg" "$r/rf_display.cfg"
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then ok "~/$name: Matrix Scan mit rf_heatbed_scan, $svc neu gestartet"
        elif [ "$before" = ready ]; then
            urun cp -f "$WORK/hbscan.alt/printer.cfg" "$c/printer.cfg"
            urun cp -f "$WORK/hbscan.alt/rf_display.cfg" "$r/rf_display.cfg"
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte Config ist wieder eingespielt"
        else warn "~/$name: geändert. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
    done
}

# ---------------------------------------------------------------- Summer, 230 V, Mosfets
# Wie in der RF-Firmware: Summer ([rf_beeper] aus dem Klipper-Fork: leiser Tastenton, Melodie am
# Druckende), beim RF2000 / RF2000 v2 die 230-V-Steckdose (PE5) und auf Wunsch die 24-V-Ausgaenge
# X42 (PC4) / X44 (PC5). Stellt Configs von 1.7.40 ([output_pin summer], _RF_BEEP) um.
# Umgebung: OUT_BEEPER=1 (Klipper hat rf_beeper), OUT_FETS=1 (Mosfets eintragen), OUT_MODE=fets
# (nur pruefen: RF2000 ohne Mosfets, Pins frei).
outputs_patch() {   # CONFIGORDNER [ZIELORDNER] -> 0 = es fehlt noch etwas
    python3 - "$1" "${2:-}" <<'PY'
import os, re, sys
src, out = sys.argv[1], sys.argv[2]
beeper_ok = os.environ.get("OUT_BEEPER") == "1"
want_fets = os.environ.get("OUT_FETS") == "1"
mode = os.environ.get("OUT_MODE", "")
rdir = os.path.join(src, "3D-Artmaker-RF")
rdir = rdir if os.path.isdir(rdir) else src
def path(n): return os.path.join(src if n == "printer.cfg" else rdir, n)
def rd(n):
    try:
        with open(path(n), encoding="utf-8", newline="") as f:
            return f.read()
    except (OSError, UnicodeDecodeError):
        return None
pc, mac, disp = rd("printer.cfg"), rd("macros.cfg"), rd("rf_display.cfg")
if pc is None or not re.search(r'(?m)^\[rf1000_load_cell_probe\]', pc):
    sys.exit(1)                                   # nur Renkforce-Board (ATmega)
def sec(text, name):
    return re.search(r'(?ms)^\[' + re.escape(name) + r'\][ \t]*\n(.*?)(?=^\[|^#\*#|\Z)', text)
def has(text, name):
    return bool(text) and bool(re.search(r'(?m)^\[' + re.escape(name) + r'\]', text))
rf1000 = bool(re.search(r'(?m)^line_length[ \t]*[:=][ \t]*16', pc)) or \
         bool(re.search(r'(?m)^endstop_pin[ \t]*[:=][ \t]*\^?!?PE5\b', (sec(pc, "stepper_x") or [""])[0]))
used = set(re.findall(r'(?m)^[a-z_0-9]*pin[ \t]*[:=][ \t]*[\^~!]*(P[A-L][0-7])\b', pc))
if mode == "fets":
    sys.exit(0 if (not rf1000 and not has(pc, "output_pin mosfet_x42") and "PC4" not in used and "PC5" not in used) else 1)
changed = False
def insert_pc(txt):
    global pc
    m = re.search(r'(?m)^\[virtual_sdcard\]', pc)
    i = m.start() if m else (pc.find("#*# <---") if "#*# <---" in pc else len(pc))
    pc = pc[:i].rstrip("\n") + "\n\n" + txt + ("\n" if m else "") + pc[i:]
# --- Summer: [output_pin summer] (1.7.40) -> [rf_beeper]
beeper_pin = "PA1" if rf1000 else "PE3"
if beeper_ok and not has(pc, "rf_beeper"):
    m = re.search(r'(?m)(?:^# Summer auf dem Board[^\n]*\n(?:#[^\n]*\n)*)?^\[output_pin summer\][ \t]*\n((?:[^\n\[#][^\n]*\n)*)(?:[ \t]*\n)?', pc)
    if m:
        pm = re.search(r'(?m)^pin[ \t]*[:=][ \t]*(\S+)', m.group(1))
        beeper_pin = pm.group(1) if pm else beeper_pin
        pc = pc[:m.start()] + pc[m.end():]
        used.discard(beeper_pin)
    if beeper_pin not in used:
        insert_pc("# Summer auf dem Board (Modul rf_beeper aus dem Klipper-Fork): kurzer, leiser Ton bei jedem\n"
                  "# Tastendruck (Display, Z, E, Pause, Weiter) und eine Melodie am Druckende (PRINT_END -> RF_MELODY).\n"
                  "# Beides im Display unter Konfiguration abschaltbar (Tastenton, Melodie). M300 [S<Hz>] [P<ms>].\n"
                  "[rf_beeper]\npin: %s\nkey_tone: True\nmelody: True\n\n" % beeper_pin)
        changed = True
# --- 230 V und Mosfets
add = []
if not rf1000:
    if not has(pc, "output_pin steckdose_230v") and "PE5" not in used:
        add.append(("steckdose_230v", "PE5"))
    if want_fets and not has(pc, "output_pin mosfet_x42") and "PC4" not in used and "PC5" not in used:
        add += [("mosfet_x42", "PC4"), ("mosfet_x44", "PC5")]
if add:
    txt = ""
    for n, p in add:
        if n == "steckdose_230v":
            txt += ("# 230-V-Steckdose (P230) wie M3301 der RF-Firmware: im Display (Schnelleinstellung), in Mainsail\n"
                    "# unter Sonstiges oder mit M3301 S1 / S0. Beim Shutdown geht sie aus.\n")
        elif n == "mosfet_x42":
            txt += ("# 24-V-Ausgaenge X42 / X44 (Mosfet 1 / 2) wie M3300 der RF-Firmware: M3300 P1 S1 / P2 S0,\n"
                    "# im Display (Schnelleinstellung) und in Mainsail unter Sonstiges. Beim Shutdown gehen sie aus.\n")
        txt += "[output_pin %s]\npin: %s\nvalue: 0\nshutdown_value: 0\n\n" % (n, p)
    insert_pc(txt)
    changed = True
have = lambda n: has(pc, "output_pin " + n)
beeper = has(pc, "rf_beeper")
# --- Makros (macros.cfg, sonst printer.cfg)
tgt = "mac" if mac is not None else "pc"
t = mac if tgt == "mac" else pc
allc = pc + (mac or "") + (disp or "")
t0 = t
# alte Signaltoene von 1.7.40 entfernen
m = sec(t, "gcode_macro _RF_BEEP")
if m:
    t = t[:m.start()] + t[m.end():]
if beeper:
    t = re.sub(r'(?m)^([ \t]*)M117 Druck erfolgreich beendet![^\n]*\n[ \t]*_RF_BEEP[^\n]*\n',
               lambda mm: mm.group(0).split("\n")[0] + "\n" + mm.group(1) + "_RF_MELODY\n", t)
t = re.sub(r'(?m)^[ \t]*_RF_BEEP DUR=\d+ COUNT=\d+[ \t]*\n', "", t)
m = sec(t, "gcode_macro M300")
if m and "SET_PIN PIN=summer" in m.group(1):
    t = t[:m.start()] + t[m.end():]
mtxt = ""
if beeper and not re.search(r'(?m)^\[gcode_macro _RF_MELODY\]', t + (pc if tgt == "mac" else "")):
    mtxt += """
[gcode_macro _RF_MELODY]
description: Melodie am Druckende (abschaltbar im Display unter Konfiguration)
gcode:
    {% if 'rf_beeper' in printer %}RF_MELODY NAME=ende{% endif %}
"""
if beeper and not re.search(r'(?mi)^\[gcode_macro M300\]', t + pc + (disp or "")):
    mtxt += """
[gcode_macro M300]
description: Ton auf dem Summer, S = Frequenz in Hz, P = Dauer in ms (blockiert den Druck nicht)
gcode:
    {% if 'rf_beeper' in printer %}
    RF_BEEP FREQ={params.S|default(2000)|int} MS={params.P|default(100)|int}
    {% endif %}
"""
if have("steckdose_230v") and not re.search(r'(?mi)^\[gcode_macro M3301\]', t + pc):
    mtxt += """
[gcode_macro M3301]
description: 230-V-Steckdose an (S1) oder aus (S0) wie in der RF-Firmware
gcode:
    SET_PIN PIN=steckdose_230v VALUE={1 if params.S|default(0)|int else 0}
"""
if have("mosfet_x42") and have("mosfet_x44") and not re.search(r'(?mi)^\[gcode_macro M3300\]', t + pc):
    mtxt += """
[gcode_macro M3300]
description: 24-V-Ausgang P1 (X42) oder P2 (X44) an (S1) oder aus (S0) wie in der RF-Firmware
gcode:
    {% set p = params.P|default(0)|int %}
    {% if p in [1, 2] %}
        SET_PIN PIN={'mosfet_x42' if p == 1 else 'mosfet_x44'} VALUE={1 if params.S|default(0)|int else 0}
    {% else %}
        RESPOND TYPE=error MSG="M3300: P1 (X42) oder P2 (X44)"
    {% endif %}
"""
if mtxt:
    head = "#  Summer und Ausgaenge (wie RF-Firmware)"
    t = t.rstrip("\n") + "\n" + ("" if head in t else "\n############################\n" + head + "\n############################\n") + mtxt
if beeper:
    m = sec(t, "gcode_macro PRINT_END")
    if m and "_RF_MELODY" not in m.group(1):
        l = re.search(r'(?m)^([ \t]*)M117 Druck erfolgreich beendet![^\n]*\n', m.group(1))
        if l:
            k = m.start(1) + l.end()
            t = t[:k] + l.group(1) + "_RF_MELODY\n" + t[k:]
if t != t0:
    changed = True
if tgt == "mac": mac = t
else: pc = t
# --- rf_display.cfg: Menuepunkte
if disp is not None:
    d0 = disp
    def item(name, label, pin):
        return ("[menu rf quick %s]\ntype: input\nenable: {'output_pin %s' in printer}\nname: %s\n"
                "input: {printer['output_pin %s'].value|int if 'output_pin %s' in printer else 0}\n"
                "input_min: 0\ninput_max: 1\ninput_step: 1\nrealtime: True\ngcode: SET_PIN PIN=%s VALUE={menu.input|int}\n\n"
                % (name, pin, label, pin, pin, pin))
    if have("steckdose_230v") and "[menu rf quick out230]" not in disp and "[menu rf quick light]" in disp:
        disp = disp.replace("[menu rf quick light]", "# 230-V-Steckdose wie in der RF-Firmware\n" +
                            item("out230", "230V Steckdose:{'An ' if menu.input else 'Aus'}", "steckdose_230v") +
                            "[menu rf quick light]", 1)
    if have("mosfet_x42") and "[menu rf quick fet1]" not in disp and "[menu rf quick reset]" in disp:
        disp = disp.replace("[menu rf quick reset]", "# 24-V-Ausgaenge X42 / X44 wie in der RF-Firmware\n" +
                            item("fet1", "X42 Mosfet1: {'An' if menu.input else 'Aus'}", "mosfet_x42") +
                            item("fet2", "X44 Mosfet2: {'An' if menu.input else 'Aus'}", "mosfet_x44") +
                            "[menu rf quick reset]", 1)
    tones = ("# Summer ([rf_beeper]): leiser Ton bei jedem Tastendruck und Melodie am Druckende, gespeichert in rf_variables.cfg\n"
             "[menu rf conf keytone]\ntype: input\nenable: {'rf_beeper' in printer}\nname: Tastenton: {'An' if menu.input else 'Aus'}\n"
             "input: {printer.rf_beeper.key_tone|int if 'rf_beeper' in printer else 0}\ninput_min: 0\ninput_max: 1\ninput_step: 1\n"
             "gcode: RF_TONES KEY={menu.input|int} SAVE=1\n\n"
             "[menu rf conf melody]\ntype: input\nenable: {'rf_beeper' in printer}\nname: Melodie Ende: {'An' if menu.input else 'Aus'}\n"
             "input: {printer.rf_beeper.melody|int if 'rf_beeper' in printer else 0}\ninput_min: 0\ninput_max: 1\ninput_step: 1\n"
             "gcode: RF_TONES MELODY={menu.input|int} SAVE=1\n\n")
    if beeper and "[menu rf conf keytone]" not in disp:
        m = re.search(r'(?ms)(?:^# Summer an oder aus[^\n]*\n)?^\[menu rf conf beeper\][ \t]*\n.*?(?=^\[|^# Werkseinstellungen|\Z)', disp)
        if m:
            disp = disp[:m.start()] + tones + disp[m.end():]
        elif "[menu rf conf defaults]" in disp:
            disp = disp.replace("[menu rf conf defaults]", tones + "[menu rf conf defaults]", 1)
    if beeper:
        disp = re.sub(r'(?m)^([ \t]*)SAVE_VARIABLE VARIABLE=rf_beeper VALUE=1[ \t]*\n',
                      lambda mm: mm.group(1) + "{% if 'rf_beeper' in printer %}RF_TONES KEY=1 MELODY=1 SAVE=1{% endif %}\n", disp)
        if "RF_TONES KEY=1" not in disp:
            disp = re.sub(r'(?m)^([ \t]*)M117 Werkseinstellungen',
                          lambda mm: mm.group(1) + "{% if 'rf_beeper' in printer %}RF_TONES KEY=1 MELODY=1 SAVE=1{% endif %}\n" + mm.group(0), disp, count=1)
    if disp != d0:
        changed = True
if not changed:
    sys.exit(1)
if out:
    for name, text in (("printer.cfg", pc), ("macros.cfg", mac), ("rf_display.cfg", disp)):
        if text is None or text == rd(name):
            continue
        with open(os.path.join(out, name), "w", encoding="utf-8", newline="") as fh:
            fh.write(text)
sys.exit(0)
PY
}

upgrade_outputs() {
    [ "$FORK" = 1 ] || return 0
    local d todo=() fets_todo=()
    export OUT_BEEPER=0 OUT_FETS=0 OUT_MODE=""
    [ -f "$KHOME/klipper/klippy/extras/rf_beeper.py" ] && OUT_BEEPER=1
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        [ -f "$d/config/printer.cfg" ] || continue
        outputs_patch "$d/config" && todo+=("$d")
        OUT_MODE=fets outputs_patch "$d/config" && fets_todo+=("$d")
    done
    [ ${#todo[@]} -gt 0 ] || [ ${#fets_todo[@]} -gt 0 ] || return 0
    head1 "Summer, 230-V-Steckdose und Mosfets"
    [ "$OUT_BEEPER" = 1 ] || hint "Für Tastenton und Melodie braucht Klipper ein Update: in Mainsail Firmware-Update → Update starten, danach 3DArtmaker-upgrade noch einmal."
    local list=""; for d in "${todo[@]}"; do list+="  ~/${d##*/}\n"; done
    if [ ${#todo[@]} -gt 0 ]; then
        ui_yesno "Summer und Ausgänge" "Summer und 230-V-Steckdose wie in der RF-Firmware eintragen? Der Summer spielt einen kurzen, leisen Ton bei jedem Tastendruck und eine Melodie am Druckende (beides im Display unter Konfiguration abschaltbar). RF2000 / RF2000 v2 bekommen die 230-V-Steckdose (Display: Schnelleinstellung, Mainsail: Sonstiges, M3301). Die Signaltöne aus 1.7.40 entfallen.\n\n$list\nprinter.cfg, macros.cfg und rf_display.cfg werden ergänzt, schon belegte Pins ausgelassen." || todo=()
    fi
    if [ ${#fets_todo[@]} -gt 0 ] && ui_yesno "24-V-Ausgänge" "Sind an den 24-V-Ausgängen X42 / X44 (Mosfet 1 und 2) Geräte angeschlossen? Dann kommen Schalter dafür in Mainsail und ins Display, dazu M3300 wie in der RF-Firmware." nein; then
        OUT_FETS=1
        for d in "${fets_todo[@]}"; do [[ " ${todo[*]} " == *" $d "* ]] || todo+=("$d"); done
    fi
    [ ${#todo[@]} -gt 0 ] || return 0
    local name c svc port before new f
    for d in "${todo[@]}"; do
        name=${d##*/}; c="$d/config"; port=$(moonraker_port "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: Summer und Ausgänge eintragen, $svc neu starten"; continue; fi
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-ausgaenge-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        new="$WORK/outputs-$name"; rm -rf "$new"; mkdir -p "$new/neu" "$new/alt"
        outputs_patch "$c" "$new/neu" || { warn "~/$name: nichts zu ändern"; continue; }
        for f in "$new/neu"/*.cfg; do cp "$(rfpath "$c" "${f##*/}")" "$new/alt/"; done
        chmod a+x "$WORK"; chmod -R a+rX "$new"
        before=$(klipper_state "$port")
        for f in "$new/neu"/*.cfg; do urun cp -f "$f" "$(rfpath "$c" "${f##*/}")"; done
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then ok "~/$name: Summer und Ausgänge eingetragen, $svc neu gestartet"
        elif [ "$before" = ready ]; then
            for f in "$new/alt"/*.cfg; do urun cp -f "$f" "$(rfpath "$c" "${f##*/}")"; done
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte Config ist wieder eingespielt (siehe klippy.log)"
        else warn "~/$name: eingetragen. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
    done
}

# ---------------------------------------------------------------- Hotends ausrichten (rf-update)
# Der Menüpunkt kommt sonst nur beim Installieren/Aktualisieren von rf-update dazu. Bei jedem
# Upgrade und nach dem Einspielen einer Config neu abgleichen: jeder Drucker mit [extruder1]
# (eine Instanz oder rf-multi) bekommt ihn mit seinem eigenen Web-Port, Single-Drucker verlieren ihn.
HOTEND_SETUP=/usr/lib/rf-update/setup_host.py
upgrade_hotend() {
    pkg_installed rf-update && [ -f "$HOTEND_SETUP" ] && [ -d /usr/share/rf-update-hotend ] || return 0
    local d dual=()
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        grep -qs '^\[extruder1\]' "$d/config/printer.cfg" && dual+=("$d")
    done
    head1 "Hotends ausrichten"
    if [ "$PROBE" = 1 ]; then
        for d in "${dual[@]}"; do say "  [Probe] ~/${d##*/}: Menüpunkt Hotends ausrichten"; done
        return 0
    fi
    need_sudo
    if grep -q '"hotend"' "$HOTEND_SETUP"; then run sudo /usr/bin/python3 "$HOTEND_SETUP" hotend "$KUSER"
    else run sudo /usr/bin/python3 "$HOTEND_SETUP" install "$KUSER"; fi
    for d in "${dual[@]}"; do
        if grep -qs '"/hotend/' "$d/config/.theme/navi.json"; then ok "~/${d##*/}: Menüpunkt Hotends ausrichten"
        else warn "~/${d##*/}: Menüpunkt Hotends ausrichten konnte nicht eingetragen werden (siehe $LOG)"; fi
    done
    [ ${#dual[@]} -gt 0 ] || ok "Kein Drucker mit zwei Hotends, kein Menüpunkt nötig"
}

# printer.cfg -> 0 = links und rechts verschiedenes Filament oder verschiedene Duese
# ([extruder] / [extruder1] filament_diameter, nozzle_diameter). Dann gibt es keinen Klon-Druck.
klon_differs() {
    python3 - "$1" <<'PY'
import configparser, sys
c = configparser.RawConfigParser(strict=False, inline_comment_prefixes=("#", ";"))
try:
    c.read(sys.argv[1])
    a, b = c["extruder"], c["extruder1"]
    d = any(abs(float(a.get(k, 0)) - float(b.get(k, 0))) > 1e-6 for k in ("filament_diameter", "nozzle_diameter"))
except Exception:
    d = False
sys.exit(0 if d else 1)
PY
}

klon_needed() {   # Datenordner -> 0 = Dual mit [gcode_macro T1], aber noch ohne klon.cfg
    local c="$1/config"
    [ -f "$c/printer.cfg" ] || return 1
    grep -qs '^\[extruder1\]' "$c/printer.cfg" || return 1
    klon_differs "$c/printer.cfg" && return 1
    has_inc "$c/printer.cfg" klon.cfg && return 1
    grep -qs '^\[gcode_macro T1\]' "$c"/*.cfg "$c/$RFD"/*.cfg || return 1
    return 0
}

upgrade_klon() {
    [ "$FORK" = 1 ] || return 0
    local d todo=()
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        klon_needed "$d" && todo+=("$d")
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "Klon-Druck (zwei Hotends)"
    if ! klon_module; then
        warn "Dafür ist Klipper noch zu alt. Erst in Mainsail Firmware-Update → Update starten, danach 3DArtmaker-upgrade noch einmal ausführen."
        return 0
    fi
    local list=""; for d in "${todo[@]}"; do list+="  ~/${d##*/}\n"; done
    ui_yesno "Klon-Druck" "Klon-Druck einrichten? Beide Hotends drucken dann gleichzeitig dasselbe Teil, so entstehen zwei gleiche Teile. Eingeschaltet wird er in Mainsail unter „Sonstiges“ mit dem Schalter „Klon Druck“ oder im Start-G-Code mit KLON_DRUCK EIN=1.\n\n$list\nDazu kommt die Datei klon.cfg in den Ordner $RFD und eine Zeile [include $RFD/klon.cfg] in die printer.cfg. Vorher wird die Config gesichert, danach startet Klipper neu." || return 0
    prepare_generator
    gen static klon "$WORK/klon.cfg" >/dev/null 2>>"$LOG" || { warn "klon.cfg konnte nicht erzeugt werden"; return 0; }
    local name c r svc port before
    for d in "${todo[@]}"; do
        name=${d##*/}; c="$d/config"; port=$(moonraker_port "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: klon.cfg einbinden, $svc neu starten"; continue; fi
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-klon-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        r=$(rfdir "$c")
        cp "$c/printer.cfg" "$WORK/klon.alt" || continue
        if has_inc "$WORK/klon.alt" offset_test.cfg; then
            sed -E "s#^(\[include ($RFD/)?offset_test\.cfg\])[[:space:]]*\$#\1\n[include $(rfinc "$c" klon.cfg)]#" "$WORK/klon.alt" > "$WORK/klon.neu"
        else
            sed -E "s#^(\[include ($RFD/)?macros\.cfg\])[[:space:]]*\$#\1\n[include $(rfinc "$c" klon.cfg)]#" "$WORK/klon.alt" > "$WORK/klon.neu"
        fi
        has_inc "$WORK/klon.neu" klon.cfg || { warn "~/$name: keine passende [include]-Zeile gefunden, nichts geändert"; continue; }
        chmod a+x "$WORK"; chmod a+r "$WORK/klon.alt" "$WORK/klon.neu" "$WORK/klon.cfg"
        before=$(klipper_state "$port")
        urun cp -f "$WORK/klon.cfg" "$r/klon.cfg"
        urun cp -f "$WORK/klon.neu" "$c/printer.cfg"
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then ok "~/$name: Klon-Druck eingerichtet, $svc neu gestartet"
        elif [ "$before" = ready ]; then
            urun cp -f "$WORK/klon.alt" "$c/printer.cfg"
            urun rm -f "$r/klon.cfg"
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte printer.cfg ist wieder eingespielt"
        else warn "~/$name: geändert. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
    done
}

# Ab 1.7.29: Z-Tasten nie unter den Z-Schalter, und eine Z-Verstellung im Druck kann nach dem Druck
# als Z-Offset gespeichert werden. z_tasten.cfg bekommt den Teil _Z_OFS (eigene Werte bleiben, nur die
# untere Grenze wird geaendert), die Datei mit PRINT_START/PRINT_END drei Aufrufe (_Z_OFS_BEGIN,
# _Z_OFS_START, _Z_OFS_END), rf_display.cfg den Menuepunkt. (1.7.28 hatte PRINT_START in der z_tasten.cfg
# umbenannt, das geht in Klipper nicht: gleichnamige Abschnitte werden zusammengelegt.)
zofs_macros_file() {   # Datenordner -> Datei mit [gcode_macro PRINT_START] und PRINT_END (genau eine)
    local f files=()
    for f in "$1"/config/*.cfg "$1/config/$RFD"/*.cfg; do
        grep -qs '^\[gcode_macro PRINT_START\]' "$f" && grep -qs '^\[gcode_macro PRINT_END\]' "$f" && files+=("$f")
    done
    [ ${#files[@]} -eq 1 ] && echo "${files[0]}"
}
zofs_needed() {   # Datenordner -> 0 = z_tasten.cfg neue Art, Z-Offset fehlt noch
    local c m; c=$(rfdir "$1/config")
    [ -f "$c/z_tasten.cfg" ] || return 1
    grep -qs '_Z_JOG_START' "$c/z_tasten.cfg" || return 1
    m=$(zofs_macros_file "$1") || return 1
    [ -n "$m" ] || return 1
    grep -qs '_Z_OFS_END\]' "$c/z_tasten.cfg" && grep -qs '_Z_OFS_BEGIN' "$m" && return 1
    return 0
}
zofs_patch_macros() {   # EIN AUS -> 0 = geaendert, 3 = schon drin, 2 = PRINT_START/PRINT_END nicht gefunden
    python3 - "$1" "$2" <<'PY'
import sys
G = "{% if 'gcode_macro _Z_OFS' in printer %}"
def patch(lines):
    out = list(lines)
    def section(name):
        try: i = next(k for k, l in enumerate(out) if l.strip() == '[gcode_macro %s]' % name)
        except StopIteration: return None
        g = next(k for k in range(i + 1, len(out)) if out[k].strip().startswith('gcode:'))
        e = next((k for k in range(g + 1, len(out)) if out[k].startswith('[')), len(out))
        body = [k for k in range(g + 1, e) if out[k].strip() and out[k][:1] in ' \t']
        if not body: return None
        ind = out[body[0]][:len(out[body[0]]) - len(out[body[0]].lstrip())]
        return g, body[-1], ind
    r = section('PRINT_START'); q = section('PRINT_END')
    if not r or not q: return None
    # von hinten einfuegen, damit die Zeilennummern stimmen
    ins = [(r[0] + 1, r[2] + G + '_Z_OFS_BEGIN{% endif %}'), (r[1] + 1, r[2] + G + '_Z_OFS_START{% endif %}'), (q[0] + 1, q[2] + G + '_Z_OFS_END{% endif %}')]
    for k, t in sorted(ins, reverse=True): out.insert(k, t + '\n')
    return out
src = open(sys.argv[1]).readlines()
if any('_Z_OFS_BEGIN' in l for l in src): sys.exit(3)
res = patch(src)
if res is None: sys.exit(2)
open(sys.argv[2], 'w').writelines(res)
PY
}

# Ab 1.7.42: Sense Offset Vorgabe 2500 (vorher 4000), im Klon-Druck eigene Schwelle (4000 bei 1,75 mm,
# 4200 bei 2,85 / 3 mm Filament, _KLON_SENSE in der klon.cfg). klon.cfg ohne _KLON_SENSE wird erneuert
# (variable_gap bleibt), force_threshold nur geändert, wenn noch die alte Vorgabe 4000 drinsteht.
upgrade_klonsense() {
    local d c r todo=() list="" ft k t
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        c="$d/config"; r=$(rfdir "$c"); [ -f "$c/printer.cfg" ] || continue
        k=0; t=0
        if has_inc "$c/printer.cfg" klon.cfg && [ -f "$r/klon.cfg" ] && ! grep -qs '_KLON_SENSE' "$r/klon.cfg"; then k=1; fi
        ft=$(sed -n '/^\[z_sense_offset\]/,/^\[/s/^force_threshold:[[:space:]]*\([0-9]*\).*/\1/p' "$c/printer.cfg" | head -1)
        [ "$ft" = 4000 ] && t=1
        [ $k = 1 ] || [ $t = 1 ] || continue
        todo+=("$d:$k$t")
        list+="  ~/${d##*/}:"
        [ $t = 1 ] && list+=" Sense Offset Schwelle 4000 → 2500"
        [ $k = 1 ] && { [ $t = 1 ] && list+=","; list+=" klon.cfg mit Klon-Schwelle erneuern"; }
        list+="\n"
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "Sense Offset: neue Vorgabe und Klon-Schwelle"
    ui_yesno "Sense Offset" "Die Vorgabe für die Sense-Offset-Schwelle ist jetzt 2500 statt 4000. Im Klon-Druck drücken zwei Düsen auf das Bett, dort gilt eine eigene Schwelle: 4000 bei 1,75 mm und 4200 bei 2,85 / 3 mm Filament.\n\n$list\nEine selbst eingestellte Schwelle (nicht 4000) bleibt, wie sie ist. Vorher wird die Config gesichert, danach startet Klipper neu." || return 0
    prepare_generator
    gen static klon "$WORK/klon.cfg" >/dev/null 2>>"$LOG" || { warn "klon.cfg konnte nicht erzeugt werden"; return 0; }
    local item act name svc port before gap
    for item in "${todo[@]}"; do
        d=${item%:*}; act=${item##*:}
        name=${d##*/}; c="$d/config"; r=$(rfdir "$c"); port=$(moonraker_port "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: Sense Offset anpassen ($act), $svc neu starten"; continue; fi
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-klonsense-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        cp "$c/printer.cfg" "$WORK/kz.printer.alt" || continue
        [ -f "$r/klon.cfg" ] && cp "$r/klon.cfg" "$WORK/kz.klon.alt"
        chmod a+x "$WORK"; chmod a+r "$WORK"/kz.* "$WORK/klon.cfg"
        before=$(klipper_state "$port")
        if [ "${act:1:1}" = 1 ]; then
            sed '/^\[z_sense_offset\]/,/^\[/s/^force_threshold:[[:space:]]*4000[[:space:]]*$/force_threshold: 2500/' "$WORK/kz.printer.alt" > "$WORK/kz.printer.neu"
            chmod a+r "$WORK/kz.printer.neu"
            urun cp -f "$WORK/kz.printer.neu" "$c/printer.cfg"
        fi
        if [ "${act:0:1}" = 1 ]; then
            gap=$(sed -n 's/^variable_gap:[[:space:]]*\([0-9.]*\).*/\1/p' "$WORK/kz.klon.alt" | head -1)
            if [ -n "$gap" ]; then sed "s/^variable_gap:.*/variable_gap: $gap/" "$WORK/klon.cfg" > "$WORK/kz.klon.neu"
            else cp "$WORK/klon.cfg" "$WORK/kz.klon.neu"; fi
            chmod a+r "$WORK/kz.klon.neu"
            urun cp -f "$WORK/kz.klon.neu" "$r/klon.cfg"
        fi
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then ok "~/$name: Sense Offset angepasst, $svc neu gestartet"
        elif [ "$before" = ready ]; then
            urun cp -f "$WORK/kz.printer.alt" "$c/printer.cfg"
            [ -f "$WORK/kz.klon.alt" ] && urun cp -f "$WORK/kz.klon.alt" "$r/klon.cfg"
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte Config ist wieder eingespielt"
        else warn "~/$name: geändert. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
        rm -f "$WORK"/kz.*
    done
}

# DMS-Flusskompensation: Vorgabe -30 statt +30 (positiv hob Fluss und Tempo bei hoher Kraft an),
# im Klon-Druck aus (klon.cfg), Display-Menue und E-Tasten rechnen den Anteil der Kompensation heraus
FC_OLD_SPEED='input: {printer.gcode_move.speed_factor * 100}'
FC_OLD_FLOW='input: {printer.gcode_move.extrude_factor * 100}'
FC_OLD_EKEY='        M221 S{[(printer.gcode_move.extrude_factor * 100 + dir)|round|int, 1]|max}'
FC_PG="('rf1000_pressure_guard' in printer.configfile.settings)"
FC_NOTE='# ohne den Anteil der DMS-Flusskompensation, sonst schaukelt sich der Wert beim Speichern auf'
fc_line_patch() {   # $1 Datei, $2 alte Zeile, $3 neue Zeile(n, \n) -> stdout
    awk -v o="$2" -v n="$3" '{ if ($0 == o) print n; else print }' "$1"
}
fc_pct_is30() {     # $1 printer.cfg: flow_percent und feed_percent beide genau 30
    local f v
    f=$(sed -n '/^\[rf1000_pressure_guard\]/,/^\[/s/^flow_percent:[[:space:]]*\([-0-9.]*\)[[:space:]]*$/\1/p' "$1" | head -1)
    v=$(sed -n '/^\[rf1000_pressure_guard\]/,/^\[/s/^feed_percent:[[:space:]]*\([-0-9.]*\)[[:space:]]*$/\1/p' "$1" | head -1)
    [ "${f%.0}" = 30 ] && [ "${v%.0}" = 30 ]
}
fc_var_is30() {     # $1 rf_variables.cfg: rf_flow_percent und rf_feed_percent beide genau 30
    [ -f "$1" ] || return 1
    grep -Eqs '^rf_flow_percent[[:space:]]*=[[:space:]]*30(\.0)?[[:space:]]*$' "$1" \
        && grep -Eqs '^rf_feed_percent[[:space:]]*=[[:space:]]*30(\.0)?[[:space:]]*$' "$1"
}
upgrade_flowcomp() {
    local d c r todo=() list="" k f v m
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        c="$d/config"; r=$(rfdir "$c"); [ -f "$c/printer.cfg" ] || continue
        k=0; f=0; v=0; m=0
        if has_inc "$c/printer.cfg" klon.cfg && [ -f "$r/klon.cfg" ] && ! grep -qs 'flow_off' "$r/klon.cfg"; then k=1; fi
        fc_pct_is30 "$c/printer.cfg" && f=1
        fc_var_is30 "$r/rf_variables.cfg" && v=1
        if grep -qsxF "$FC_OLD_SPEED" "$r/rf_display.cfg" || grep -qsxF "$FC_OLD_FLOW" "$r/rf_display.cfg" \
            || grep -qsxF "$FC_OLD_EKEY" "$r/macros.cfg"; then m=1; fi
        [ "$k$f$v$m" = 0000 ] && continue
        todo+=("$d:$k$f$v$m")
        list+="  ~/${d##*/}:"
        { [ $f = 1 ] || [ $v = 1 ]; } && list+=" Flusskompensation +30 % → −30 %"
        [ $k = 1 ] && list+=" | im Klon-Druck aus"
        [ $m = 1 ] && list+=" | Display-Menü/E-Tasten"
        list+="\n"
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "DMS-Flusskompensation"
    ui_yesno "Flusskompensation" "Die DMS-Flusskompensation stand auf +30 %: drückte die Düse stärker, gab es mehr Material und mehr Tempo, dadurch stieg die Kraft weiter. Neue Vorgabe −30 %: weniger Material und langsamer. Im Klon-Druck drücken zwei Düsen, dort ist die Kompensation jetzt aus. Geschw./Fluss Mul. am Display und die E-Tasten zählen den Anteil der Kompensation nicht mehr mit (vorher schaukelte sich der Wert auf).\n\n$list\nSelbst eingestellte Werte (nicht +30 / +30) bleiben. Vorher wird die Config gesichert, danach startet Klipper neu." || return 0
    prepare_generator
    gen static klon "$WORK/klon.cfg" >/dev/null 2>>"$LOG" || { warn "klon.cfg konnte nicht erzeugt werden"; return 0; }
    local item act name svc port before gap fl
    for item in "${todo[@]}"; do
        d=${item%:*}; act=${item##*:}
        name=${d##*/}; c="$d/config"; r=$(rfdir "$c"); port=$(moonraker_port "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: Flusskompensation anpassen ($act), $svc neu starten"; continue; fi
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-flowcomp-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        rm -rf "$WORK/fc.alt" "$WORK/fc.neu"; mkdir -p "$WORK/fc.alt" "$WORK/fc.neu"
        for fl in "$c/printer.cfg" "$r/klon.cfg" "$r/rf_variables.cfg" "$r/rf_display.cfg" "$r/macros.cfg"; do
            [ -f "$fl" ] && cp "$fl" "$WORK/fc.alt/$(basename "$fl")"
        done
        chmod a+rx "$WORK" "$WORK/fc.alt" "$WORK/fc.neu"; chmod a+r "$WORK"/fc.alt/* "$WORK/klon.cfg"
        before=$(klipper_state "$port")
        if [ "${act:1:1}" = 1 ]; then
            sed '/^\[rf1000_pressure_guard\]/,/^\[/{s/^flow_percent:[[:space:]]*30\(\.0\)\{0,1\}[[:space:]]*$/flow_percent: -30/;s/^feed_percent:[[:space:]]*30\(\.0\)\{0,1\}[[:space:]]*$/feed_percent: -30/}' \
                "$WORK/fc.alt/printer.cfg" > "$WORK/fc.neu/printer.cfg"
            chmod a+r "$WORK"/fc.neu/*; urun cp -f "$WORK/fc.neu/printer.cfg" "$c/printer.cfg"
        fi
        if [ "${act:2:1}" = 1 ]; then
            sed -E 's/^(rf_flow_percent|rf_feed_percent)[[:space:]]*=[[:space:]]*30(\.0)?[[:space:]]*$/\1 = -30/' \
                "$WORK/fc.alt/rf_variables.cfg" > "$WORK/fc.neu/rf_variables.cfg"
            chmod a+r "$WORK"/fc.neu/*; urun cp -f "$WORK/fc.neu/rf_variables.cfg" "$r/rf_variables.cfg"
        fi
        if [ "${act:0:1}" = 1 ]; then
            gap=$(sed -n 's/^variable_gap:[[:space:]]*\([0-9.]*\).*/\1/p' "$WORK/fc.alt/klon.cfg" | head -1)
            if [ -n "$gap" ]; then sed "s/^variable_gap:.*/variable_gap: $gap/" "$WORK/klon.cfg" > "$WORK/fc.neu/klon.cfg"
            else cp "$WORK/klon.cfg" "$WORK/fc.neu/klon.cfg"; fi
            chmod a+r "$WORK"/fc.neu/*; urun cp -f "$WORK/fc.neu/klon.cfg" "$r/klon.cfg"
        fi
        if [ "${act:3:1}" = 1 ]; then
            if [ -f "$WORK/fc.alt/rf_display.cfg" ]; then
                fc_line_patch "$WORK/fc.alt/rf_display.cfg" "$FC_OLD_SPEED" \
                    "$FC_NOTE\ninput: {printer.gcode_move.speed_factor * 100 / (printer.rf1000_pressure_guard.feed_factor if $FC_PG else 1)}" > "$WORK/fc.neu/d1"
                fc_line_patch "$WORK/fc.neu/d1" "$FC_OLD_FLOW" \
                    "$FC_NOTE\ninput: {printer.gcode_move.extrude_factor * 100 / (printer.rf1000_pressure_guard.flow_factor if $FC_PG else 1)}" > "$WORK/fc.neu/rf_display.cfg"
                chmod a+r "$WORK"/fc.neu/*; urun cp -f "$WORK/fc.neu/rf_display.cfg" "$r/rf_display.cfg"
            fi
            if [ -f "$WORK/fc.alt/macros.cfg" ]; then
                fc_line_patch "$WORK/fc.alt/macros.cfg" "$FC_OLD_EKEY" \
                    "        # eigener Fluss ohne den Anteil der DMS-Flusskompensation\n        {% set dyn = printer.rf1000_pressure_guard.flow_factor if $FC_PG else 1 %}\n        M221 S{[(printer.gcode_move.extrude_factor * 100 / dyn + dir)|round|int, 1]|max}" > "$WORK/fc.neu/macros.cfg"
                chmod a+r "$WORK"/fc.neu/*; urun cp -f "$WORK/fc.neu/macros.cfg" "$r/macros.cfg"
            fi
        fi
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then ok "~/$name: Flusskompensation angepasst, $svc neu gestartet"
        elif [ "$before" = ready ]; then
            urun cp -f "$WORK/fc.alt/printer.cfg" "$c/printer.cfg"
            for fl in klon.cfg rf_variables.cfg rf_display.cfg macros.cfg; do
                [ -f "$WORK/fc.alt/$fl" ] && urun cp -f "$WORK/fc.alt/$fl" "$r/$fl"
            done
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte Config ist wieder eingespielt"
        else warn "~/$name: geändert. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
        rm -rf "$WORK/fc.alt" "$WORK/fc.neu"
    done
}

# Flusskompensation erst ab 4000 bis 6000 (wie RF Repetier: 70 % der Notfall-Pause bis Notfall-Pause).
# 400..800 lag mitten in der normalen Druckkraft (600..900) und drosselte jeden Druck.
ft_get() {          # $1 printer.cfg, $2 Schluessel -> Wert im Abschnitt [rf1000_pressure_guard]
    sed -n "/^\[rf1000_pressure_guard\]/,/^\[/s/^$2:[[:space:]]*\([-0-9.]*\)[[:space:]]*\$/\1/p" "$1" | head -1
}
ft_old() {          # $1 printer.cfg: alte Vorgabe 400/800 oder 4000/5000
    local a b; a=$(ft_get "$1" flow_min); b=$(ft_get "$1" flow_max); a=${a%.0}; b=${b%.0}
    { [ "$a" = 400 ] && [ "$b" = 800 ]; } || { [ "$a" = 4000 ] && [ "$b" = 5000 ]; }
}
ft_var_old() {      # $1 rf_variables.cfg: rf_flow_min/rf_flow_max 400/800 oder 4000/5000
    [ -f "$1" ] || return 1
    { grep -Eqs '^rf_flow_min[[:space:]]*=[[:space:]]*400(\.0)?[[:space:]]*$' "$1" && grep -Eqs '^rf_flow_max[[:space:]]*=[[:space:]]*800(\.0)?[[:space:]]*$' "$1"; } \
        || { grep -Eqs '^rf_flow_min[[:space:]]*=[[:space:]]*4000(\.0)?[[:space:]]*$' "$1" && grep -Eqs '^rf_flow_max[[:space:]]*=[[:space:]]*5000(\.0)?[[:space:]]*$' "$1"; }
}
upgrade_flowthr() {
    local d c r todo=() list="" f v item act name svc port before
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        c="$d/config"; r=$(rfdir "$c"); [ -f "$c/printer.cfg" ] || continue
        f=0; v=0
        ft_old "$c/printer.cfg" && f=1
        ft_var_old "$r/rf_variables.cfg" && v=1
        [ "$f$v" = 00 ] && continue
        todo+=("$d:$f$v"); list+="  ~/${d##*/}: flow_min/flow_max $(ft_get "$c/printer.cfg" flow_min)/$(ft_get "$c/printer.cfg" flow_max) → 4000/6000\n"
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "DMS-Flusskompensation: Schwellen"
    ui_yesno "Flusskompensation" "Beim normalen Drucken drückt die Düse schon mit 600 bis 900. Die Flusskompensation wirkte ab 400 und voll ab 800, also fast immer: Fluss und Tempo liefen dauerhaft bei etwa 75 %, zu wenig Material, schlechte Oberfläche. Neu wie in der RF-Repetier-Firmware: sie wirkt erst ab 4000 bis 6000 (70 % der Notfall-Pause bis zur Notfall-Pause), also nur, wenn die Düse wirklich schabt oder verstopft.\n\n$list\nSelbst eingestellte andere Werte bleiben. Vorher wird die Config gesichert, danach startet Klipper neu." || return 0
    for item in "${todo[@]}"; do
        d=${item%:*}; act=${item##*:}
        name=${d##*/}; c="$d/config"; r=$(rfdir "$c"); port=$(moonraker_port "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: Flusskompensation 4000/6000 ($act), $svc neu starten"; continue; fi
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-flowthr-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        rm -rf "$WORK/ft.alt" "$WORK/ft.neu"; mkdir -p "$WORK/ft.alt" "$WORK/ft.neu"
        cp "$c/printer.cfg" "$WORK/ft.alt/printer.cfg"
        [ -f "$r/rf_variables.cfg" ] && cp "$r/rf_variables.cfg" "$WORK/ft.alt/rf_variables.cfg"
        chmod a+rx "$WORK" "$WORK/ft.alt" "$WORK/ft.neu"; chmod a+r "$WORK"/ft.alt/*
        before=$(klipper_state "$port")
        if [ "${act:0:1}" = 1 ]; then
            sed '/^\[rf1000_pressure_guard\]/,/^\[/{s/^flow_min:.*/flow_min: 4000/;s/^flow_max:.*/flow_max: 6000/;}' \
                "$WORK/ft.alt/printer.cfg" > "$WORK/ft.neu/printer.cfg"
            chmod a+r "$WORK"/ft.neu/*; urun cp -f "$WORK/ft.neu/printer.cfg" "$c/printer.cfg"
        fi
        if [ "${act:1:1}" = 1 ]; then
            sed -E 's/^rf_flow_min[[:space:]]*=.*/rf_flow_min = 4000/;s/^rf_flow_max[[:space:]]*=.*/rf_flow_max = 6000/' \
                "$WORK/ft.alt/rf_variables.cfg" > "$WORK/ft.neu/rf_variables.cfg"
            chmod a+r "$WORK"/ft.neu/*; urun cp -f "$WORK/ft.neu/rf_variables.cfg" "$r/rf_variables.cfg"
        fi
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then ok "~/$name: Flusskompensation 4000/6000, $svc neu gestartet"
        elif [ "$before" = ready ]; then
            urun cp -f "$WORK/ft.alt/printer.cfg" "$c/printer.cfg"
            [ -f "$WORK/ft.alt/rf_variables.cfg" ] && urun cp -f "$WORK/ft.alt/rf_variables.cfg" "$r/rf_variables.cfg"
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte Config ist wieder eingespielt"
        else warn "~/$name: geändert. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
        rm -rf "$WORK/ft.alt" "$WORK/ft.neu"
    done
}

# Flusskompensation nur Minus: Display-Menue dFlow/dFeed bis 0, positive Werte werden negativ.
fn_menu_awk='/^\[menu rf conf dms flow d[fv]\]/{f=1} /^\[/{if($0!~/^\[menu rf conf dms flow d[fv]\]/)f=0} {if(f && $0=="input_max: 99") print "input_max: 0"; else print}'
fn_menu_old() { [ -f "$1" ] && awk '/^\[menu rf conf dms flow d[fv]\]/{f=1;next} /^\[/{f=0} f && $0=="input_max: 99"{x=1} END{exit !x}' "$1"; }
fn_cfg_pos() {      # $1 printer.cfg: flow_percent oder feed_percent positiv
    local a b; a=$(ft_get "$1" flow_percent); b=$(ft_get "$1" feed_percent)
    case "$a" in [1-9]*) return 0 ;; esac; case "$b" in [1-9]*) return 0 ;; esac; return 1
}
fn_var_pos() { [ -f "$1" ] && grep -Eqs '^rf_(flow|feed)_percent[[:space:]]*=[[:space:]]*[1-9]' "$1"; }
upgrade_flowneg() {
    local d c r todo=() list="" a item act name svc port before
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        c="$d/config"; r=$(rfdir "$c"); [ -f "$c/printer.cfg" ] || continue
        a=""; fn_menu_old "$r/rf_display.cfg" && a+=m; fn_cfg_pos "$c/printer.cfg" && a+=p; fn_var_pos "$r/rf_variables.cfg" && a+=v
        [ -n "$a" ] || continue
        todo+=("$d:$a"); list+="  ~/${d##*/}\n"
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "DMS-Flusskompensation: nur Minus"
    ui_yesno "Flusskompensation" "Die Flusskompensation soll bei hoher Kraft nur weniger Material geben und langsamer fahren, nie mehr oder schneller. dFlow/dFeed im Display gehen deshalb nur noch bis 0, positive Werte in printer.cfg und im Display-Speicher werden negativ (30 → −30). Das Klipper-Modul aus dem RF-Fork macht das ab jetzt ohnehin selbst.\n\n$list\nVorher wird die Config gesichert, danach startet Klipper neu." || return 0
    for item in "${todo[@]}"; do
        d=${item%:*}; act=${item##*:}
        name=${d##*/}; c="$d/config"; r=$(rfdir "$c"); port=$(moonraker_port "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: Flusskompensation nur Minus ($act), $svc neu starten"; continue; fi
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-flowneg-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        rm -rf "$WORK/fn.alt" "$WORK/fn.neu"; mkdir -p "$WORK/fn.alt" "$WORK/fn.neu"
        cp "$c/printer.cfg" "$WORK/fn.alt/printer.cfg"
        [ -f "$r/rf_display.cfg" ] && cp "$r/rf_display.cfg" "$WORK/fn.alt/rf_display.cfg"
        [ -f "$r/rf_variables.cfg" ] && cp "$r/rf_variables.cfg" "$WORK/fn.alt/rf_variables.cfg"
        chmod a+rx "$WORK" "$WORK/fn.alt" "$WORK/fn.neu"; chmod a+r "$WORK"/fn.alt/*
        before=$(klipper_state "$port")
        case "$act" in *m*)
            awk "$fn_menu_awk" "$WORK/fn.alt/rf_display.cfg" > "$WORK/fn.neu/rf_display.cfg"
            chmod a+r "$WORK"/fn.neu/*; urun cp -f "$WORK/fn.neu/rf_display.cfg" "$r/rf_display.cfg" ;; esac
        case "$act" in *p*)
            sed '/^\[rf1000_pressure_guard\]/,/^\[/{s/^flow_percent:[[:space:]]*\([1-9]\)/flow_percent: -\1/;s/^feed_percent:[[:space:]]*\([1-9]\)/feed_percent: -\1/;}' \
                "$WORK/fn.alt/printer.cfg" > "$WORK/fn.neu/printer.cfg"
            chmod a+r "$WORK"/fn.neu/*; urun cp -f "$WORK/fn.neu/printer.cfg" "$c/printer.cfg" ;; esac
        case "$act" in *v*)
            sed -E 's/^(rf_(flow|feed)_percent[[:space:]]*=[[:space:]]*)([1-9])/\1-\3/' \
                "$WORK/fn.alt/rf_variables.cfg" > "$WORK/fn.neu/rf_variables.cfg"
            chmod a+r "$WORK"/fn.neu/*; urun cp -f "$WORK/fn.neu/rf_variables.cfg" "$r/rf_variables.cfg" ;; esac
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then ok "~/$name: Flusskompensation nur Minus, $svc neu gestartet"
        elif [ "$before" = ready ]; then
            urun cp -f "$WORK/fn.alt/printer.cfg" "$c/printer.cfg"
            for fl in rf_display.cfg rf_variables.cfg; do [ -f "$WORK/fn.alt/$fl" ] && urun cp -f "$WORK/fn.alt/$fl" "$r/$fl"; done
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte Config ist wieder eingespielt"
        else warn "~/$name: geändert. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
        rm -rf "$WORK/fn.alt" "$WORK/fn.neu"
    done
}

upgrade_zofs() {
    local d todo=() list=""
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        zofs_needed "$d" && { todo+=("$d"); list+="  ~/${d##*/}\n"; }
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "Z-Tasten und Z-Offset aus dem Druck"
    ui_yesno "Z-Tasten" "Z-Tasten und Z-Offset erneuern?\n\n- Die Z-Tasten fahren nicht mehr unter den Z-Schalter.\n- Verstellst du Z während des Drucks (Tasten, Mainsail oder Display), fragt Mainsail nach dem Druck, ob das als Z-Offset für die nächsten Drucke gespeichert wird. Am Display geht das unter Konfiguration → Z Kalibrierung.\n\n$list\nDeine Werte bleiben. In PRINT_START und PRINT_END kommen drei Aufrufe dazu. Vorher wird die Config gesichert, danach startet Klipper neu." || return 0
    prepare_generator
    gen static z_tasten "$WORK/zt.static" >/dev/null 2>>"$LOG" || { warn "z_tasten.cfg konnte nicht erzeugt werden"; return 0; }
    sed -n '/^# ---------------- Z-Offset aus dem Druck speichern/,$p' "$WORK/zt.static" > "$WORK/zt.block"
    grep -q '_Z_OFS_END\]' "$WORK/zt.block" || { warn "Z-Offset-Teil nicht gefunden, nichts geändert"; return 0; }
    local name c r svc port before disp m rc
    for d in "${todo[@]}"; do
        name=${d##*/}; c="$d/config"; r=$(rfdir "$c"); port=$(moonraker_port "$d"); m=$(zofs_macros_file "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: Z-Tasten und Z-Offset erneuern (${m##*/}), $svc neu starten"; continue; fi
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-zofs-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        # z_tasten.cfg: alten Z-Offset-Teil von 1.7.28 weg (falls da), Grenze, neuer Teil
        cp "$r/z_tasten.cfg" "$WORK/zo.alt" || continue
        sed '/^# ---------------- Z-Offset aus dem Druck speichern/,$d' "$WORK/zo.alt" \
            | sed 's/^\([[:space:]]*\){% set low = printer.toolhead.axis_minimum.z %}[[:space:]]*$/\1{% set low = [printer.toolhead.axis_minimum.z, printer.configfile.settings.stepper_z.position_endstop|float]|max %}/' > "$WORK/zo.neu"
        { echo; cat "$WORK/zt.block"; } >> "$WORK/zo.neu"
        # PRINT_START / PRINT_END: drei Aufrufe
        cp "$m" "$WORK/zm.alt" || continue
        rc=0; zofs_patch_macros "$WORK/zm.alt" "$WORK/zm.neu" || rc=$?
        if [ "$rc" = 3 ]; then cp "$WORK/zm.alt" "$WORK/zm.neu"
        elif [ "$rc" != 0 ]; then warn "~/$name: PRINT_START/PRINT_END in ${m##*/} nicht erkannt, nichts geändert"; continue; fi
        disp=0
        if [ -f "$r/rf_display.cfg" ] && ! grep -qs 'rf conf z offsetsave' "$r/rf_display.cfg" && grep -qs '^\[menu rf conf z\]' "$r/rf_display.cfg"; then
            cp "$r/rf_display.cfg" "$WORK/zd.alt"
            { cat "$WORK/zd.alt"; printf '\n# Nach dem Druck: Z-Verstellung aus dem Druck als Z-Offset speichern (z_tasten.cfg ab 1.7.29)\n[menu rf conf z offsetsave]\ntype: command\n'
              printf '%s\n' "enable: {'gcode_macro _Z_OFS' in printer and printer[\"gcode_macro _Z_OFS\"].pending|float != 0}" \
                "name: {\"Z %+.3f speichern\" % (printer[\"gcode_macro _Z_OFS\"].pending|float if 'gcode_macro _Z_OFS' in printer else 0)}" \
                'gcode: Z_OFFSET_SPEICHERN'; } > "$WORK/zd.neu"
            disp=1
        fi
        chmod a+x "$WORK"; chmod a+r "$WORK"/zo.* "$WORK"/zm.* "$WORK"/zd.* 2>/dev/null
        before=$(klipper_state "$port")
        urun cp -f "$WORK/zo.neu" "$r/z_tasten.cfg"
        urun cp -f "$WORK/zm.neu" "$m"
        [ "$disp" = 1 ] && urun cp -f "$WORK/zd.neu" "$r/rf_display.cfg"
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then ok "~/$name: Z-Tasten und Z-Offset erneuert, $svc neu gestartet"
        elif [ "$before" = ready ]; then
            urun cp -f "$WORK/zo.alt" "$r/z_tasten.cfg"
            urun cp -f "$WORK/zm.alt" "$m"
            [ "$disp" = 1 ] && urun cp -f "$WORK/zd.alt" "$r/rf_display.cfg"
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte Config ist wieder eingespielt"
        else warn "~/$name: geändert. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
        rm -f "$WORK"/zo.* "$WORK"/zm.* "$WORK"/zd.*
    done
}

# Heissmessung (HOT_Z_PROBE): die 2. Messung liegt 5 mm neben der ersten statt 2 mm, Richtung zufaellig.
# Nur der bekannte Block wird geaendert, eigene Werte (MIN, MAX, Wartezeit) bleiben.
hotz_file() {   # Datenordner -> Datei mit dem alten HOT_Z_PROBE-Block (genau eine)
    local f files=()
    for f in "$1"/config/*.cfg "$1/config/$RFD"/*.cfg; do
        grep -qsF '_HOT_Z_PROBE_STEP3 X={params.X|float + 2.0} Y={params.Y}' "$f" \
            && grep -qs '^    _HOT_Z_PROBE_STEP2 X={px} Y={py}[[:space:]]*$' "$f" && files+=("$f")
    done
    [ ${#files[@]} -eq 1 ] && echo "${files[0]}"
}
hotz_patch() {   # EIN AUS -> 0 = geaendert, sonst nicht erkannt
    python3 - "$1" "$2" <<'PY'
import sys
s = open(sys.argv[1], encoding='utf-8').read()
A = '    _HOT_Z_PROBE_STEP2 X={px} Y={py}'
B = '_HOT_Z_PROBE_STEP3 X={params.X|float + 2.0} Y={params.Y}'
if s.count(A) != 1 or s.count(B) != 1 or '{% set ct = printer.system_stats.cputime * 1000 %}' not in s: sys.exit(2)
s = s.replace(A, """    # 2. Punkt: 5 mm daneben, Richtung zufaellig zwischen +X und +Y (Viertelkreis)
    {% set q = ((ct * 31.337)|int % 1000) / 1000.0 %}
    {% set x2 = px + 5.0 * (1 - q * q) / (1 + q * q) %}
    {% set y2 = py + 10.0 * q / (1 + q * q) %}
    _HOT_Z_PROBE_STEP2 X={x2} Y={y2}""")
s = s.replace(B, '_HOT_Z_PROBE_STEP3 X={params.X} Y={params.Y}')
s = s.replace('2. PROBE 2 mm weiter in X (zaehlt)', '2. PROBE 5 mm daneben (zaehlt)')
s = s.replace('2. Messung 2 mm weiter in X)', '2. Messung 5 mm daneben)')
s = s.replace('# 2. Messung: 2 mm weiter in X (frische Stelle)', '# 2. Messung: 5 mm daneben (frische Stelle, zufaellige Richtung)')
open(sys.argv[2], 'w', encoding='utf-8').write(s)
PY
}
upgrade_hotz() {
    local d m todo=() list=""
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        m=$(hotz_file "$d") || continue
        [ -n "$m" ] && { todo+=("$d"); list+="  ~/${d##*/}\n"; }
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "Heißmessung vor dem Druck"
    ui_yesno "Heißmessung" "Heißmessung (HOT_Z_PROBE) erneuern?\n\nDie zweite Messung liegt dann 5 mm neben der ersten (bisher 2 mm), in zufälliger Richtung.\n\n$list\nDeine Werte bleiben. Vorher wird die Config gesichert, danach startet Klipper neu." || return 0
    local name svc port before
    for d in "${todo[@]}"; do
        name=${d##*/}; port=$(moonraker_port "$d"); m=$(hotz_file "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: Heißmessung erneuern (${m##*/}), $svc neu starten"; continue; fi
        cp "$m" "$WORK/hz.alt" || continue
        hotz_patch "$WORK/hz.alt" "$WORK/hz.neu" || { warn "~/$name: HOT_Z_PROBE in ${m##*/} nicht erkannt, nichts geändert"; continue; }
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-hotz-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        chmod a+x "$WORK"; chmod a+r "$WORK"/hz.*
        before=$(klipper_state "$port")
        urun cp -f "$WORK/hz.neu" "$m"
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then ok "~/$name: Heißmessung erneuert, $svc neu gestartet"
        elif [ "$before" = ready ]; then
            urun cp -f "$WORK/hz.alt" "$m"
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte Config ist wieder eingespielt"
        else warn "~/$name: geändert. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
        rm -f "$WORK"/hz.*
    done
}

# Ab 1.7.48: HOT_Z_PROBE meldet bei einem Abbruch die Messwerte (1./2. Messung, Bettnetz, Stelle) und
# einen Hinweis auf die Ursache, hebt die Duese an und bricht erst danach ab (_HOT_Z_PROBE_FAIL).
hotzmsg_file() {   # Datenordner -> Datei mit dem alten Abbruch (genau eine)
    local f files=()
    for f in "$1"/config/*.cfg "$1/config/$RFD"/*.cfg; do
        grep -qsF 'Abbruch. Mesh/Bezugspunkt und Duese pruefen." % d)}' "$f" \
            && ! grep -qs '_HOT_Z_PROBE_FAIL' "$f" && files+=("$f")
    done
    [ ${#files[@]} -eq 1 ] && echo "${files[0]}"
}
hotzmsg_patch() {   # EIN AUS -> 0 = geaendert, sonst nicht erkannt
    python3 - "$1" "$2" <<'PY'
import sys
A_CALL = '    _HOT_Z_PROBE_STEP5 MZ={mz} Z1={params.Z1}\n'
B_CALL = '    _HOT_Z_PROBE_STEP5 MZ={mz} Z1={params.Z1} X={params.X} Y={params.Y}\n'
A_ERR = '''    {% if d|abs > 0.5 %}
    G1 Z10 F3000
    {action_raise_error("HOT_Z_PROBE: Offset %.3f mm ist unplausibel (>0.5). Abbruch. Mesh/Bezugspunkt und Duese pruefen." % d)}
    {% endif %}
    SET_GCODE_OFFSET Z={d}
    RESPOND MSG="Heissmessung: 1. Messung {"%.3f" % (params.Z1|float)} mm, 2. Messung {"%.3f" % z2} mm. Z-Offset {"%.3f" % d} mm (gilt fuer diesen Druck)"
    G1 Z10 F3000
'''
B_ERR = '''    {% set z1 = params.Z1|float %}
    {% set mz = params.MZ|float %}
    {% if d|abs > 0.5 %}
    # Erst die Werte ausgeben und die Duese anheben, dann abbrechen (action_raise_error wirkt schon beim
    # Auswerten des Makros, Befehle davor im selben Makro wuerden nicht mehr laufen)
    G1 Z10 F3000
    RESPOND TYPE=error MSG="Heissmessung bei X{"%.1f" % (params.X|default(0)|float)} Y{"%.1f" % (params.Y|default(0)|float)}: 1. Messung {"%.3f" % z1} mm, 2. Messung {"%.3f" % z2} mm, Bettnetz an dieser Stelle {"%.3f" % mz} mm, Unterschied {"%+.3f" % d} mm (erlaubt 0,5 mm)"
    {% if (z1 - z2)|abs > 0.2 %}
    RESPOND TYPE=error MSG="1. und 2. Messung liegen {"%.2f" % ((z1 - z2)|abs)} mm auseinander: Wahrscheinlich klebt Filament an der Duese. Duese heiss reinigen und den Druck neu starten."
    {% elif d > 0 %}
    RESPOND TYPE=error MSG="Die Duese beruehrt das Bett {"%.2f" % d} mm frueher, als das Bettnetz erwartet. Duese oder Hotend gewechselt bzw. verschoben, andere Druckplatte? Mit bed_calibrate Bezugspunkt und Bettnetz neu messen."
    {% else %}
    RESPOND TYPE=error MSG="Die Duese beruehrt das Bett {"%.2f" % (-d)} mm spaeter, als das Bettnetz erwartet. Druckplatte oder Hotend verschoben, Bettnetz alt? Mit bed_calibrate Bezugspunkt und Bettnetz neu messen."
    {% endif %}
    _HOT_Z_PROBE_FAIL D={d}
    {% else %}
    SET_GCODE_OFFSET Z={d}
    RESPOND MSG="Heissmessung: 1. Messung {"%.3f" % z1} mm, 2. Messung {"%.3f" % z2} mm, Bettnetz {"%.3f" % mz} mm. Z-Offset {"%.3f" % d} mm (gilt fuer diesen Druck)"
    G1 Z10 F3000
    {% endif %}

[gcode_macro _HOT_Z_PROBE_FAIL]
gcode:
    {action_raise_error("HOT_Z_PROBE: Offset %.3f mm ist unplausibel (>0.5). Abbruch. Messwerte und Hinweis stehen in der Konsole darueber." % (params.D|float))}
'''
def patch(s):
    if '_HOT_Z_PROBE_FAIL' in s or s.count(A_CALL) != 1 or s.count(A_ERR) != 1:
        return None
    return s.replace(A_CALL, B_CALL).replace(A_ERR, B_ERR)
t = patch(open(sys.argv[1], encoding='utf-8').read())
if t is None: sys.exit(2)
open(sys.argv[2], 'w', encoding='utf-8').write(t)
PY
}
upgrade_hotzmsg() {
    local d m todo=() list=""
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        m=$(hotzmsg_file "$d") || continue
        [ -n "$m" ] && { todo+=("$d"); list+="  ~/${d##*/}\n"; }
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "Heißmessung: Meldung bei Abbruch"
    ui_yesno "Heißmessung" "Meldung der Heißmessung (HOT_Z_PROBE) erweitern?\n\nBricht sie ab (Unterschied über 0,5 mm), zeigt sie dann 1. und 2. Messung, den Wert des Bettnetzes, die Stelle und einen Hinweis auf die Ursache (Düse verschmutzt oder Bettnetz/Bezugspunkt neu messen). Die Düse fährt vor dem Abbruch nach oben.\n\n$list\nAm Messen ändert sich nichts. Vorher wird die Config gesichert, danach startet Klipper neu." || return 0
    local name svc port before
    for d in "${todo[@]}"; do
        name=${d##*/}; port=$(moonraker_port "$d"); m=$(hotzmsg_file "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: Meldung der Heißmessung erweitern (${m##*/}), $svc neu starten"; continue; fi
        cp "$m" "$WORK/hm.alt" || continue
        hotzmsg_patch "$WORK/hm.alt" "$WORK/hm.neu" || { warn "~/$name: HOT_Z_PROBE in ${m##*/} nicht erkannt (selbst geändert?), nichts geändert"; continue; }
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-hotzmsg-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        chmod a+x "$WORK"; chmod a+r "$WORK"/hm.*
        before=$(klipper_state "$port")
        urun cp -f "$WORK/hm.neu" "$m"
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then ok "~/$name: Meldung der Heißmessung erweitert, $svc neu gestartet"
        elif [ "$before" = ready ]; then
            urun cp -f "$WORK/hm.alt" "$m"
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte Config ist wieder eingespielt"
        else warn "~/$name: geändert. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
        rm -f "$WORK"/hm.*
    done
}

# Ab 1.7.50: Name in Mainsail "3D-Artmaker Renkforce <Modell>". Nur wenn noch kein eigener Name gesetzt ist:
# leer, Hostname, "Drucker 1" oder ein Name, den der Installer bzw. das Image gesetzt hat.
model_name() { case "$1" in rf1000) echo RF1000 ;; rf2000) echo RF2000 ;; rf2000v2) echo RF2000v2 ;; esac; }
cfg_model() {   # printer.cfg -> rf1000 / rf2000 / rf2000v2 (erste Zeile "# Renkforce RF2000 v2 ...")
    head -1 "$1" 2>/dev/null | python3 -c '
import re, sys
m = re.match(r"# Renkforce (RF1000|RF2000 v2|RF2000)\b", sys.stdin.read())
print({"RF1000": "rf1000", "RF2000": "rf2000", "RF2000 v2": "rf2000v2"}[m.group(1)] if m else "")'
}
mainsail_name_new() {   # Datenordner Modell -> neuer Name auf stdout, wenn er gesetzt werden soll
    local d="$1" m port cur new
    m=$(model_name "$2"); [ -n "$m" ] || return 1
    new="3D-Artmaker Renkforce $m"
    port=$(moonraker_port "$d")
    curl -fs --max-time 3 "http://127.0.0.1:$port/server/info" >/dev/null 2>&1 || return 1
    cur=$(curl -fs --max-time 3 "http://127.0.0.1:$port/server/database/item?namespace=mainsail&key=general.printername" 2>/dev/null \
        | python3 -c 'import json,sys; print(json.load(sys.stdin)["result"]["value"] or "")' 2>/dev/null)
    [ "$cur" = "$new" ] && return 1
    case "$cur" in
        ""|"3D-Artmaker Renkforce"|"3D-Artmaker Renkforce RF1000"|"3D-Artmaker Renkforce RF2000"|"3D-Artmaker Renkforce RF2000v2"|"Drucker 1"|"$(hostname)") ;;
        *) return 1 ;;
    esac
    echo "$new"
}
set_mainsail_name() {   # Datenordner Modell
    local d="$1" new port
    new=$(mainsail_name_new "$d" "$2") || return 0
    if [ "$PROBE" = 1 ]; then say "  [Probe] ~/${d##*/}: Name in Mainsail „${new}“"; return 0; fi
    port=$(moonraker_port "$d")
    curl -fs --max-time 5 -X POST -H 'Content-Type: application/json' \
        -d "{\"namespace\": \"mainsail\", \"key\": \"general.printername\", \"value\": \"$new\"}" \
        "http://127.0.0.1:$port/server/database/item" >/dev/null 2>&1 \
        && ok "~/${d##*/}: Name in Mainsail „${new}“ (Mainsail mit F5 neu laden)" \
        || warn "~/${d##*/}: Name in Mainsail konnte nicht gesetzt werden"
}
upgrade_name() {
    local d m todo=()
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        [ -f "$d/config/printer.cfg" ] || continue
        m=$(cfg_model "$d/config/printer.cfg"); [ -n "$m" ] || continue
        mainsail_name_new "$d" "$m" >/dev/null && todo+=("$d:$m")
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "Name in Mainsail mit Druckermodell"
    local it; for it in "${todo[@]}"; do set_mainsail_name "${it%:*}" "${it##*:}"; done
}

# Ab 1.7.49: Heissmessung vorne auf der Hoehe der Prime Line (Y3), X zufaellig, 2. Messung 5 mm weiter in X.
# Die Prime Line endet links 10 mm hinter dem Messbereich und foerdert entsprechend weniger.
# Alte Vorgabe 30 bis 50 (X und Y) wird zu X 20 bis 40, eigene Werte bleiben als X-Bereich.
hotzline_file() {   # Datenordner -> Datei mit HOT_Z_PROBE ohne Y-Linie (genau eine)
    local f files=()
    for f in "$1"/config/*.cfg "$1/config/$RFD"/*.cfg; do
        grep -qs '^\[gcode_macro HOT_Z_PROBE\]' "$f" && grep -qsE '^ +HOT_Z_PROBE MIN=[0-9.]+ MAX=[0-9.]+ *$' "$f" \
            && ! grep -qsF 'params.Y is defined' "$f" && files+=("$f")
    done
    [ ${#files[@]} -eq 1 ] && echo "${files[0]}"
}
hotzline_patch() {   # EIN AUS -> 0 = geaendert, sonst nicht erkannt; gibt "LO HI XL" aus
    python3 - "$1" "$2" <<'PY'
import re, sys
A_MAC = """    {% set px = lo + (hi - lo) * ((ct|int % 1000) / 1000.0) %}
    {% set py = lo + (hi - lo) * (((ct * 7.919)|int % 1000) / 1000.0) %}
    SET_GCODE_OFFSET Z=0
    G90
    G1 Z10 F3000
    G1 X{"%.1f" % px} Y{"%.1f" % py} F6000
    G1 Z1 F1200
    # 2. Punkt: 5 mm daneben, Richtung zufaellig zwischen +X und +Y (Viertelkreis)
    {% set q = ((ct * 31.337)|int % 1000) / 1000.0 %}
    {% set x2 = px + 5.0 * (1 - q * q) / (1 + q * q) %}
    {% set y2 = py + 10.0 * q / (1 + q * q) %}
"""
B_MAC = """    {% set px = lo + (hi - lo) * ((ct|int % 1000) / 1000.0) %}
    {% if params.Y is defined %}
    # Vorne auf der Hoehe der Prime Line: Y fest, 2. Punkt 5 mm weiter in X
    {% set py = params.Y|float %}
    {% set x2 = px + 5.0 %}
    {% set y2 = py %}
    {% else %}
    # Zufallspunkt in X und Y, 2. Punkt 5 mm daneben, Richtung zufaellig zwischen +X und +Y (Viertelkreis)
    {% set py = lo + (hi - lo) * (((ct * 7.919)|int % 1000) / 1000.0) %}
    {% set q = ((ct * 31.337)|int % 1000) / 1000.0 %}
    {% set x2 = px + 5.0 * (1 - q * q) / (1 + q * q) %}
    {% set y2 = py + 10.0 * q / (1 + q * q) %}
    {% endif %}
    SET_GCODE_OFFSET Z=0
    G90
    G1 Z10 F3000
    G1 X{"%.1f" % px} Y{"%.1f" % py} F6000
    G1 Z1 F1200
"""
E = r'(\{"%\.1f" % \(([0-9.]+) \* pf\)\}|[0-9.]+)'
PRIME = re.compile(r'(?m)^    G1 X([0-9.]+) Y3 Z0\.35 F5000\n    G1 F800 E' + E + r'\n    G1 X20 E' + E +
                   r' F1000\n    G1 Y4 F1000\n    G1 X([0-9.]+) E' + E + r' F1000\n')
CALL = re.compile(r'(?m)^( +)HOT_Z_PROBE MIN=([0-9.]+) MAX=([0-9.]+) *\n')
COMMENT = re.compile(r'(?m)^ +# Heissmessung: Hotend dehnt sich aus, Z-Offset an zufaelligem Punkt \([^)]*\) neu bestimmen\n')
def g(v): return ('%.1f' % v).rstrip('0').rstrip('.')
def patch(s):
    if 'params.Y is defined' in s or s.count(A_MAC) != 1: return None
    calls = CALL.findall(s); primes = PRIME.findall(s)
    if len(calls) != 1 or len(primes) != 1: return None
    ind, lo, hi = calls[0][0], float(calls[0][1]), float(calls[0][2])
    if (lo, hi) == (30, 50): lo, hi = 20, 40
    w = max(0, hi - lo); lo = max(0, lo); hi = lo + w
    pm = PRIME.search(s); xr = float(pm.group(1))
    if float(pm.group(6)) != xr: return None
    xl = min(hi + 15, xr - 60)
    if hi + 15 > xl: hi = max(0, xl - 15); lo = min(lo, hi)
    lf = (xr - xl) / (xr - 20)
    def num(m_all, m_n):   # Menge (Zahl oder Jinja mit pf) -> (Wert, ist_jinja)
        return (float(m_n), True) if m_n else (float(m_all), False)
    (e1, j1), (e2, j2), (e3, j3) = num(pm.group(2), pm.group(3)), num(pm.group(4), pm.group(5)), num(pm.group(7), pm.group(8))
    def out(v, j): return '{"%%.1f" %% (%s * pf)}' % g(v) if j else g(v)
    n2, n3 = e1 + (e2 - e1) * lf, e1 + (e3 - e1) * lf
    prime = ('    G1 X%s Y3 Z0.35 F5000\n    G1 F800 E%s\n    G1 X%s E%s F1000\n    G1 Y4 F1000\n    G1 X%s E%s F1000\n'
             % (pm.group(1), pm.group(2), g(xl), out(n2, j2), pm.group(1), out(n3, j3)))
    s = s[:pm.start()] + prime + s[pm.end():]
    s = CALL.sub('%sHOT_Z_PROBE MIN=%s MAX=%s Y=3\n' % (ind, g(lo), g(hi)), s, count=1)
    s = COMMENT.sub('    # Heissmessung: Hotend dehnt sich aus, Z-Offset neu bestimmen. Vorne auf der Hoehe der Prime Line (Y3),\n'
                    '    # X zufaellig zwischen %s und %s mm, 2. Messung 5 mm weiter in X. Die Prime Line beginnt erst bei X%s.\n'
                    % (g(lo), g(hi), g(xl)), s, count=1)
    s = s.replace(A_MAC, B_MAC)
    s = re.sub(r'(?m)^(\[gcode_macro HOT_Z_PROBE\]\n)description: .*\n',
               r'\1description: Z-Offset heiss messen, 2 Messungen (MIN=20 MAX=40 Y=3: X zufaellig auf der Linie Y3, 2. Messung 5 mm weiter in X; ohne Y Zufallspunkt in X und Y)\n', s, count=1)
    s = s.replace('# 2. Messung: 5 mm daneben (frische Stelle, zufaellige Richtung), diese zaehlt', '# 2. Messung: 5 mm daneben (frische Stelle), diese zaehlt')
    s = s.replace('# Ablauf: zufaelligen Punkt waehlen, 1. PROBE (reinigt die Duese), 2. PROBE 5 mm daneben (zaehlt),',
                  '# Ablauf: zufaelligen Punkt waehlen (PRINT_START: vorne auf der Hoehe der Prime Line, Y3, X zufaellig),\n# 1. PROBE (reinigt die Duese), 2. PROBE 5 mm daneben (zaehlt),')
    print('%s %s %s' % (g(lo), g(hi), g(xl)))
    return s
t = patch(open(sys.argv[1], encoding='utf-8').read())
if t is None: sys.exit(2)
open(sys.argv[2], 'w', encoding='utf-8').write(t)
PY
}
upgrade_hotzline() {
    local d m todo=() list=""
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        m=$(hotzline_file "$d") || continue
        [ -n "$m" ] && { todo+=("$d"); list+="  ~/${d##*/}\n"; }
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "Heißmessung vorne auf der Prime-Line-Höhe"
    ui_yesno "Heißmessung" "Heißmessung (HOT_Z_PROBE) vorne auf dem Streifen der Prime Line machen?\n\nGemessen wird dann bei Y 3 (wie die Prime Line), X zufällig zwischen 20 und 40 mm, die 2. Messung 5 mm weiter in X. Die Prime Line beginnt erst 10 mm dahinter und ist entsprechend kürzer. Eigene Werte für „von/bis“ bleiben als X-Bereich.\n\n$list\nVorher wird die Config gesichert, danach startet Klipper neu." || return 0
    local name svc port before r
    for d in "${todo[@]}"; do
        name=${d##*/}; port=$(moonraker_port "$d"); m=$(hotzline_file "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then say "  [Probe] ~/$name: Heißmessung vorne auf der Prime-Line-Höhe (${m##*/}), $svc neu starten"; continue; fi
        cp "$m" "$WORK/hl.alt" || continue
        r=$(hotzline_patch "$WORK/hl.alt" "$WORK/hl.neu") || { warn "~/$name: HOT_Z_PROBE oder Prime Line in ${m##*/} nicht erkannt (selbst geändert?), nichts geändert"; continue; }
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-hotzline-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        chmod a+x "$WORK"; chmod a+r "$WORK"/hl.*
        before=$(klipper_state "$port")
        urun cp -f "$WORK/hl.neu" "$m"
        run sudo systemctl restart "$svc"
        set -- $r
        if klipper_wait "$port"; then ok "~/$name: Heißmessung bei Y 3, X $1 bis $2 mm, Prime Line ab X $3, $svc neu gestartet"
        elif [ "$before" = ready ]; then
            urun cp -f "$WORK/hl.alt" "$m"
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte Config ist wieder eingespielt"
        else warn "~/$name: geändert. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
        rm -f "$WORK"/hl.*
    done
}

# Ab 1.7.27: Klon-Druck nur mit gleichem Filament und gleicher Duese links und rechts.
# Alte klon.cfg (ohne _KLON_SPERRE) erneuern, der eingestellte Mindestabstand (variable_gap) bleibt.
# Sind Filament oder Duese verschieden, kommt der Klon-Druck ganz heraus ([include klon.cfg] und klon.cfg).
upgrade_klonsperre() {
    local d c r todo=() list=""
    for d in "$KHOME/printer_data" "$KHOME"/printer_*_data; do
        c="$d/config"; r=$(rfdir "$c")
        [ -f "$r/klon.cfg" ] || has_inc "$c/printer.cfg" klon.cfg || continue
        if has_inc "$c/printer.cfg" klon.cfg && klon_differs "$c/printer.cfg"; then
            todo+=("$d:aus"); list+="  ~/${d##*/}: Klon-Druck entfernen (links und rechts verschiedenes Filament oder verschiedene Düse)\n"
        elif [ -f "$r/klon.cfg" ] && ! grep -qs '_KLON_SPERRE' "$r/klon.cfg"; then
            todo+=("$d:neu"); list+="  ~/${d##*/}: klon.cfg erneuern\n"
        fi
    done
    [ ${#todo[@]} -gt 0 ] || return 0
    head1 "Klon-Druck nur mit gleichem Filament und gleicher Düse"
    ui_yesno "Klon-Druck" "Klon-Druck gibt es ab jetzt nur, wenn links und rechts dasselbe Filament und dieselbe Düse eingebaut sind. Sonst bekäme das rechte Hotend (T1) die Schritte des linken und förderte falsch viel.\n\n$list\nVorher wird die Config gesichert, danach startet Klipper neu." || return 0
    prepare_generator
    gen static klon "$WORK/klon.cfg" >/dev/null 2>>"$LOG" || { warn "klon.cfg konnte nicht erzeugt werden"; return 0; }
    local item act name r svc port before gap
    for item in "${todo[@]}"; do
        d=${item%:*}; act=${item##*:}
        name=${d##*/}; c="$d/config"; r=$(rfdir "$c"); port=$(moonraker_port "$d")
        if printer_busy "$port"; then warn "~/$name: Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen. Bitte später noch einmal."; continue; fi
        svc=$(klipper_service_for "$d") || { warn "~/$name: Klipper-Dienst nicht gefunden, übersprungen"; continue; }
        if [ "$PROBE" = 1 ]; then
            if [ "$act" = aus ]; then say "  [Probe] ~/$name: Klon-Druck entfernen, $svc neu starten"
            else say "  [Probe] ~/$name: klon.cfg erneuern, $svc neu starten"; fi
            continue
        fi
        need_sudo
        urun mkdir -p "$KHOME/3dartmaker-backup"
        urun tar czf "$KHOME/3dartmaker-backup/config-$name-klonsperre-$STAMP.tar.gz" -C "$d" config \
            || { warn "~/$name: Sicherung fehlgeschlagen, nichts geändert"; continue; }
        cp "$c/printer.cfg" "$WORK/ks.printer.alt" || continue
        [ -f "$r/klon.cfg" ] && cp "$r/klon.cfg" "$WORK/ks.klon.alt"
        chmod a+x "$WORK"; chmod a+r "$WORK"/ks.* "$WORK/klon.cfg"
        before=$(klipper_state "$port")
        if [ "$act" = aus ]; then
            grep -vE "^\[include ($RFD/)?klon\.cfg\]" "$WORK/ks.printer.alt" > "$WORK/ks.printer.neu"; chmod a+r "$WORK/ks.printer.neu"
            urun cp -f "$WORK/ks.printer.neu" "$c/printer.cfg"
            urun rm -f "$r/klon.cfg"
        else
            gap=$(sed -n 's/^variable_gap:[[:space:]]*\([0-9.]*\).*/\1/p' "$WORK/ks.klon.alt" | head -1)
            if [ -n "$gap" ]; then sed "s/^variable_gap:.*/variable_gap: $gap/" "$WORK/klon.cfg" > "$WORK/ks.klon.neu"
            else cp "$WORK/klon.cfg" "$WORK/ks.klon.neu"; fi
            chmod a+r "$WORK/ks.klon.neu"
            urun cp -f "$WORK/ks.klon.neu" "$r/klon.cfg"
        fi
        run sudo systemctl restart "$svc"
        if klipper_wait "$port"; then
            if [ "$act" = aus ]; then ok "~/$name: Klon-Druck entfernt, $svc neu gestartet"; else ok "~/$name: klon.cfg erneuert, $svc neu gestartet"; fi
        elif [ "$before" = ready ]; then
            urun cp -f "$WORK/ks.printer.alt" "$c/printer.cfg"
            [ -f "$WORK/ks.klon.alt" ] && urun cp -f "$WORK/ks.klon.alt" "$r/klon.cfg"
            run sudo systemctl restart "$svc"
            warn "~/$name: Klipper wurde nicht bereit, die alte Config ist wieder eingespielt"
        else warn "~/$name: geändert. Klipper war schon vorher nicht bereit, bitte in Mainsail prüfen."; fi
        rm -f "$WORK"/ks.*
    done
}

# ---------------------------------------------------------------- Befehle anlegen
COMMANDS="3DArtmaker-upgrade 3DArtmaker-install 3dartmaker-upgrade"
commands_ok() {   # 0 = Skript und alle Befehle vorhanden
    local c
    [ -x "$LIBDIR/3dartmaker.sh" ] || return 1
    for c in $COMMANDS; do [ "$(readlink -f "/usr/local/bin/$c" 2>/dev/null)" = "$LIBDIR/3dartmaker.sh" ] || return 1; done
}

link_commands() {   # dieses Skript nach $LIBDIR, Befehle in /usr/local/bin darauf
    local self c; self=$(readlink -f "$0")
    need_sudo
    [ "$self" = "$LIBDIR/3dartmaker.sh" ] || run sudo install -D -m 755 "$self" "$LIBDIR/3dartmaker.sh"
    for c in $COMMANDS; do run sudo ln -sf "$LIBDIR/3dartmaker.sh" "/usr/local/bin/$c"; done
}

install_commands() {
    head1 "Befehl 3DArtmaker-upgrade anlegen"
    link_commands
    state_set firmware "$FW"; state_set board "$BOARD"; state_set model "$MODEL"; state_set extruder "$EXTR"; state_set filament "$FIL"; state_set filament1 "${FIL1:-$FIL}"
    ok "Befehle: 3DArtmaker-upgrade und 3DArtmaker-install"
}

# ---------------------------------------------------------------- Upgrade
self_update() {
    [ "$VERSION" = dev ] && return 0
    local tag; tag=$(gh_latest "$REPO") || return 0
    [ -n "$tag" ] || return 0
    dpkg --compare-versions "${tag#v}" gt "$VERSION" || return 0
    say "  Neue Installer-Version ${tag#v} (installiert $VERSION) wird geladen …"
    LATEST_TAG=$tag; release_download 3dartmaker-install.sh
    if [ "$PROBE" = 1 ]; then say "  [Probe] Installer würde ersetzt"; return 0; fi
    # Nur einmal neu starten. Klappt das Ersetzen nicht (z. B. sudo ohne Terminal), geht es mit
    # dieser Version weiter, statt sich immer wieder neu zu starten (Endlosschleife bis 1.7.34).
    if [ -n "${RF_SELF_UPDATED:-}" ]; then warn "Installer wurde schon ersetzt, es geht mit Version $VERSION weiter."; return 0; fi
    need_sudo
    if ! sudo install -D -m 755 "$WORK/3dartmaker-install.sh" "$LIBDIR/3dartmaker.sh" \
       || [ "$(sed -n 's/^VERSION="\(.*\)"$/\1/p' "$LIBDIR/3dartmaker.sh" | head -1)" != "${tag#v}" ]; then
        warn "Installer konnte nicht ersetzt werden, es geht mit Version $VERSION weiter."
        return 0
    fi
    ok "Installer aktualisiert, starte neu …"
    # "upgrade" nur einmal übergeben (ARGS enthält es schon, wenn so aufgerufen)
    local a args=(upgrade); for a in "${ARGS[@]}"; do [ "$a" = upgrade ] || args+=("$a"); done
    export RF_SELF_UPDATED=1
    exec "$LIBDIR/3dartmaker.sh" "${args[@]}"
}

do_upgrade() {
    logo_show "Upgrade: alles auf den neuesten Stand bringen"
    splash_bar "Verbindung zu GitHub wird geprüft"
    detect
    curl -fsI --max-time 10 https://github.com >/dev/null 2>&1 || fail "Keine Verbindung zu github.com. Ist der Drucker mit dem Internet verbunden?"
    if ! commands_ok; then
        head1 "Befehl 3DArtmaker-upgrade"
        link_commands && ok "Befehle wieder angelegt: $COMMANDS"
    elif [ "$VERSION" != dev ] && [ "$PROBE" != 1 ] && [ "$(readlink -f "$0")" != "$LIBDIR/3dartmaker.sh" ]; then
        # Upgrade aus einer heruntergeladenen Datei: den installierten Befehl mitziehen, wenn er aelter ist
        local inst; inst=$(sed -n 's/^VERSION="\(.*\)"$/\1/p' "$LIBDIR/3dartmaker.sh" | head -1)
        if [ -z "$inst" ] || dpkg --compare-versions "$VERSION" gt "$inst"; then
            head1 "Befehl 3DArtmaker-upgrade"
            link_commands && ok "Befehl 3DArtmaker-upgrade von ${inst:-?} auf $VERSION gebracht"
        fi
    fi
    self_update
    LATEST_TAG=$(gh_latest "$REPO"); [ -n "$LATEST_TAG" ] || fail "Neueste Version nicht gefunden"
    local v=${LATEST_TAG#v} p cur todo=()
    head1 "3D-Artmaker-Pakete (neueste Version $v)"
    hint "Prüft, ob es neue Versionen der installierten Pakete gibt."
    for p in $OUR_PACKAGES; do
        pkg_installed "$p" || continue
        cur=$(pkg_version "$p")
        if dpkg --compare-versions "$v" gt "$cur"; then say "  $p: $cur → ${Y}$v${N}"; todo+=("$p")
        else say "  $p: $cur ${G}aktuell${N}"; fi
    done
    if [ ${#todo[@]} -gt 0 ]; then
        if ui_yesno "Updates" "${#todo[@]} Paket(e) auf $v aktualisieren?\n\n  ${todo[*]}"; then install_packages "${todo[@]}"; fi
    else ok "Alle 3D-Artmaker-Pakete sind aktuell"; fi

    upgrade_theme

    if [ -d "$KHOME/klipper/.git" ] && [ "$FORK" = 1 ]; then
        head1 "Klipper (RF-Fork)"
        hint "Klipper steuert den Drucker. Neues Klipper kommt über Firmware-Update in Mainsail."
        spin "Suche nach neuem Klipper" as_user git -C "$KHOME/klipper" fetch -q origin || warn "git fetch für Klipper fehlgeschlagen"
        local behind; behind=$(as_user git -C "$KHOME/klipper" rev-list --count HEAD..origin/master 2>/dev/null || echo 0)
        if [ "${behind:-0}" -gt 0 ]; then
            warn "Klipper: $behind neue Änderung(en). Aktualisiere Klipper und Firmware zusammen in Mainsail: Firmware-Update → Update starten."
        else ok "Klipper ist aktuell"; fi
    fi

    upgrade_rfdir
    upgrade_zmax
    upgrade_output_macro
    upgrade_zvel
    upgrade_extrude
    upgrade_m600
    upgrade_zjog
    upgrade_klon
    upgrade_klonsperre
    upgrade_klonsense
    upgrade_flowcomp
    upgrade_flowthr
    upgrade_flowneg
    upgrade_zofs
    upgrade_hotz
    upgrade_hotzmsg
    upgrade_hotzline
    upgrade_name
    upgrade_scroll
    upgrade_keystep
    upgrade_hbscan
    upgrade_outputs
    upgrade_hotend
    upgrade_filament

    head1 "Betriebssystem"
    hint "Sicherheits- und Systemupdates für Linux auf dem Raspberry Pi."
    [ "$PROBE" = 1 ] || { need_sudo; spin "Suche nach Systemupdates" sudo apt-get update -qq; }
    UPGRADABLE=$(apt-get -s upgrade 2>/dev/null | grep -c '^Inst ' || true)
    if [ "${UPGRADABLE:-0}" -gt 0 ]; then
        warn "$UPGRADABLE Systempakete können aktualisiert werden"
        if ui_yesno "Systemupdates" "$UPGRADABLE Pakete des Betriebssystems aktualisieren (apt upgrade)?" nein; then
            if printer_busy; then warn "Der Drucker arbeitet gerade ($BUSY_WHY), übersprungen."; else need_sudo; sapt apt-get upgrade -y; fi
        fi
    else ok "System ist aktuell"; fi
    box "✔ Fertig! Alles ist geprüft." "" "Mainsail im Browser mit F5 neu laden." "Protokoll: $LOG"
}

# ---------------------------------------------------------------- Ablauf
do_install() {
    [ "$(id -u)" = 0 ] && [ -z "${SUDO_USER:-}" ] && warn "Starte den Installer am besten als normaler Benutzer (pi oder mks), nicht als root."
    logo_show "Klipper für Renkforce RF1000 · RF2000 · RF2000 v2"
    splash_bar "Installer wird gestartet"
    [ "$UI" = whiptail ] && sleep 1
    ui_msg "$TITLE" "Willkommen beim 3D-Artmaker Installer (Version $VERSION).\n\nEr prüft dein System, fragt wie im Renkforce Config Creator nach deinem Drucker und installiert dann, was du auswählst:\n\n• Klipper-Config wie im Config Creator erzeugen (Renkforce-Board mit ATmega2560 oder MKS SKIPR)\n• RF-Klipper, Firmware-Update, System Terminal, Logo\n\nMarlin ist nicht Teil des Installers (Firmware von github.com/Dennis02121978/Marlin-RFxxxx selbst flashen).\n\nVor jeder Änderung wird nachgefragt.$( [ "$NEU" = 1 ] && echo '\n\nNEU EINRICHTEN: Die Config wird mit den Vorgaben neu erzeugt, die alte kommt in den Backup-Ordner. Gespeicherte Kalibrierwerte kannst du übernehmen. Mainsail kann komplett zurückgesetzt werden.')$( [ "$PROBE" = 1 ] && echo '\n\nPROBELAUF: Es wird nichts verändert.')"
    check_system
    choose
    ensure_klipper_base
    choose_packages
    choose_config
    choose_theme
    choose_mainsail_reset
    ui_yesno "Zusammenfassung" "$(summary_text)\nSo installieren?" || { say "  Abgebrochen."; exit 0; }
    need_sudo
    switch_fork
    # shellcheck disable=SC2086
    install_packages $PKGS
    apply_config
    restart_klipper
    remove_filament
    reset_mainsail
    set_mainsail_name "$KHOME/$TARGET_DIR" "$MODEL"
    # Behaltene Config: den Z-Max-Endstop dazu eintragen (RF2000 / RF2000 v2)
    [ "$CONFIG_CHOICE" = keep ] && { upgrade_rfdir; upgrade_zmax; upgrade_output_macro; upgrade_zvel; upgrade_extrude; upgrade_m600; upgrade_zjog; upgrade_klon; upgrade_klonsperre; upgrade_klonsense; upgrade_flowcomp; upgrade_flowthr; upgrade_flowneg; upgrade_zofs; upgrade_hotz; upgrade_hotzmsg; upgrade_hotzline; upgrade_scroll; upgrade_keystep; upgrade_hbscan; upgrade_outputs; }
    upgrade_hotend
    install_theme
    install_commands
    local next="Fertig!\n\n"
    next+="• Lade Mainsail im Browser mit F5 neu.\n"
    [ "$BOARD" = atmega ] && next+="• Mainsail → Firmware-Update → Update starten (schreibt Klipper aufs Board).\n"
    [ "$BOARD" = skipr ] && [[ " $PKGS " == *" skipr-update "* ]] && next+="• Mainsail → Firmware-Update → Update starten.\n"
    [[ " $PKGS " == *" rf-terminal "* ]] && next+="• Neu: Menüpunkt System Terminal.\n"
    if [ "$CONFIG_CHOICE" = gen ]; then
        next+="• Nach dem ersten Start: bed_calibrate (Bezugspunkt und Mesh), PID mit PID_Tuning_…\n"
        next+="• Slicer: siehe ~/$TARGET_DIR/config/LIESMICH.txt und die Ausgabe unten.\n"
    else
        next+="• Slicer-Einstellungen: Config Creator, Seite Anleitung.\n"
    fi
    next+="\nSpäter alles aktualisieren mit:\n   3DArtmaker-upgrade\n\nProtokoll: $LOG"
    ui_msg "Fertig" "$next"
    if [ "$CONFIG_CHOICE" = gen ]; then
        head1 "Slicer (OrcaSlicer)"
        gen slicer "$FORM" | tee -a "$LOG"
    fi
    box "✔ Fertig! 3D-Artmaker ist eingerichtet." "" "Mainsail im Browser mit F5 neu laden." "Später alles aktualisieren mit:  3DArtmaker-upgrade" "Protokoll: $LOG"
}

# Nur die Befehle wieder anlegen (z. B. nach versehentlichem Loeschen), sonst nichts aendern
do_commands() {
    logo_show "Befehle 3DArtmaker-upgrade und 3DArtmaker-install anlegen"
    if commands_ok && [ "$(readlink -f "$0")" = "$LIBDIR/3dartmaker.sh" ]; then ok "Befehle sind vorhanden: $COMMANDS"; return 0; fi
    link_commands || fail "Befehle konnten nicht angelegt werden (siehe $LOG)"
    commands_ok || [ "$PROBE" = 1 ] || fail "Befehle konnten nicht angelegt werden (siehe $LOG)"
    ok "Befehle angelegt: $COMMANDS"
    box "✔ Fertig! Die Befehle sind wieder da." "" "Weiter mit:  3DArtmaker-upgrade"
}

case "$MODE" in
    upgrade) do_upgrade ;;
    commands) do_commands ;;
    *) do_install ;;
esac
exit $?
