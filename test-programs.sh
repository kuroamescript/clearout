#!/usr/bin/env bash
# Self-test for clearout with stand-ins for pacman/pkexec/flatpak/kdialog and a fake home folder.
set -u
hier=$(cd "$(dirname "$0")" && pwd)
w=$(mktemp -d); trap 'rm -rf "$w"' EXIT; mkdir "$w/bin" "$w/home"
cat > "$w/bin/pacman" <<'S'
#!/usr/bin/env bash
case "$*" in
 "-Qlq plasma-desktop") printf '%s\n' "$W/usr/bin/plasma-emojier" "$W/usr/share/kglobalaccel/org.kde.plasma.emojier.desktop" "$W/usr/share/locale/de/org.kde.plasma.emojier.mo" "$W/usr/share/andere-datei.txt" "$W/usr/share/verzeichnis/" "$PE_APPS/org.kde.plasma.emojier.desktop";;
 "-Qqo -- "*/usr/bin/plasma-emojier) echo plasma-desktop;;
 "-S --noconfirm "*) echo "$*" >> "$W/aufruf";;
 "-Qo "*) shift; for f; do case "$f" in */org.kde.plasma.emojier.desktop) echo "$f is owned by plasma-desktop 1-1";; */emoji.desktop) echo "$f is owned by plasma-desktop 1-1";; */fakeapp.desktop) echo "$f is owned by fakeapp 1-1";; */systemsettings.desktop) echo "$f is owned by systemsettings 1-1";; esac; done;;
 "-Qqo --"*) case "$3" in */applications/emoji.desktop|*/applications/org.kde.plasma.emojier.desktop) echo plasma-desktop;; */applications/fakeapp.desktop) echo fakeapp;; */applications/plasma-desktop.desktop) echo plasma-desktop;; *) exit 1;; esac;;
 -Qqo*) printf 'fakeapp\nother\n';;
 -Qi*) printf 'Name : fakeapp\nDescription : Ein Test\nRequired By : None\nName : other\nDescription : Zweites\nRequired By : fakeapp\n';;
 "-Rs -p"*) [ "${PACMAN_NEIN:-}" ] && { echo ":: Entfernen von fakeapp verletzt Abhängigkeit, benötigt von wichtig"; exit 1; }; printf 'fakeapp\nfakelib\n';;
 "-Qq --"*) [ ! -e "$W/removed" ];;
 "-Rc -p"*) printf 'fakeapp\n'; [ -n "${PACMAN_MIT:-}" ] && printf '%s\n' $PACMAN_MIT;;
 "-Rns --noconfirm"*|"-Rnc --noconfirm"*) echo "$*" >> "$W/aufruf"; touch "$W/removed";;
esac
S
cat > "$w/bin/pkexec" <<'S'
#!/usr/bin/env bash
if [ "${1:-}" = bash ] && [ "${2:-}" = -c ]; then
  s=${3//\/etc\/pacman.conf/$PE_CONF}; s=${s//prefix=\/usr\//prefix=$W\/}; shift 3; exec bash -c "$s" "$@"
fi
exec "$@"
S
printf '#!/usr/bin/env bash\ntrue\n' > "$w/bin/kbuildsycoca6"
printf '#!/usr/bin/env bash\necho "$*" >> "$W/systemctl"\n' > "$w/bin/systemctl"
printf '#!/usr/bin/env bash\ncase $1 in DOWNLOAD) echo "${DL:-$HOME}";; *) echo "$HOME/Schreibtisch";; esac\n' > "$w/bin/xdg-user-dir"
printf '#!/usr/bin/env bash\necho "$*" >> "$W/discover"\n' > "$w/bin/plasma-discover"
cat > "$w/bin/appstreamcli" <<'S'
#!/usr/bin/env bash
[ "$2" = "org.vendor.thing.desktop" ] && echo "Package: fakeapp"
S
cat > "$w/bin/flatpak" <<'S'
#!/usr/bin/env bash
case "$1" in list) printf 'org.test.App\tTestApp\tEine Test-App\n';; uninstall) echo "$*" >> "$W/aufruf";; esac
S
cat > "$w/bin/kdialog" <<'S'
#!/usr/bin/env bash
echo "$*" >> "$W/log"
case "$*" in
 *--checklist*"Which programs"*) printf '%s\n' $KD_SEL;;
 *--checklist*"installed by hand"*) [ "${KD_ANTWORT:-ja}" = ja ] || exit 1
   # as in the real dialog: without KD_REST the preselected entries come back
   if [ -n "${KD_REST+x}" ]; then printf '%s\n' "$KD_REST"; else while [ $# -ge 3 ]; do [ "$3" = on ] && { echo "$1"; shift 2; }; shift; done; fi;;
 *--checklist*) printf '%s\n' "$KD_REST";;
 *warningyesnocancel*) exit "${KD_WAHL:-1}";;
 *warningcontinuecancel*) [ "${KD_ANTWORT:-ja}" = ja ];;
esac
S
chmod +x "$w/bin/"*; export PE_FENSTER=/nicht/da W="$w" PATH="$w/bin:$PATH" HOME="$w/home" PE_FPAPPS="$w/flatpak-apps"
unset XDG_STATE_HOME
unset LANGUAGE LC_ALL LC_MESSAGES XDG_CONFIG_HOME; export LANG=C
mkdir -p "$HOME/.config/fakeapp" "$HOME/.cache/FakeApp" "$HOME/.config/anderes" "$HOME/.var/app/org.test.App" "$HOME/.local/share/fakeapp-bin"
echo x > "$HOME/.config/fakeapp/c"; echo x > "$HOME/.cache/FakeApp/c"

fehler=0; pruef() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fehler=1; fi; }
# a) Cancel in the confirmation dialog: nothing happens
KD_SEL="pkg:fakeapp" KD_ANTWORT=nein "$hier/clearout"
pruef "Cancel removes nothing" '[ ! -e "$W/aufruf" ]'
# b) pacman refuses (still needed): error message, nothing removed
KD_SEL="pkg:fakeapp" PACMAN_NEIN=1 "$hier/clearout"; rc=$?
pruef "Dependency: error, nothing removed" '[ $rc -eq 1 ] && [ ! -e "$W/aufruf" ] && grep -q -- --error "$W/log"'
# b2) Needed by the desktop itself: refused, the reason names it
: > "$W/log"; KD_SEL="pkg:fakeapp" PACMAN_NEIN=1 PACMAN_MIT="kwin plasma-workspace" "$hier/clearout"; rc=$?
pruef "Needed by the desktop: refused, nothing removed" '[ $rc -eq 1 ] && [ ! -e "$W/aufruf" ] && grep -q -- "--error.*kwin" "$W/log"'
# b3) Needed by an ordinary program: it is listed and goes along (pacman -Rnc, without -s)
: > "$W/log"; KD_SEL="pkg:fakeapp" PACMAN_NEIN=1 PACMAN_MIT="needsfake" KD_REST="" "$hier/clearout"
pruef "Needed by a program: it is listed and removed along with it" 'grep -q "removed along with it:.*needsfake" "$W/log" && grep -q -- "-Rnc --noconfirm fakeapp" "$W/aufruf"'
rm -f "$W/removed" "$W/aufruf"; KD_SEL="pkg:fakeapp" PACMAN_NEIN=1 PACMAN_MIT="needsfake" KD_ANTWORT=nein "$hier/clearout"
pruef "Needed by a program: Cancel removes nothing" '[ ! -e "$W/aufruf" ]'
# c) Remove package + Flatpak, leftovers: only two of three matches ticked
KD_SEL=$'pkg:fakeapp\nfp:org.test.App' KD_REST=$"$HOME/.config/fakeapp"$'\n'"$HOME/.var/app/org.test.App" "$hier/clearout"
pruef "pacman -Rns called" 'grep -q -- "-Rns --noconfirm fakeapp" "$W/aufruf"'
pruef "Flatpak with --delete-data" 'grep -q -- "uninstall -y --delete-data org.test.App" "$W/aufruf"'
pruef "Ticked leftover is gone (.config/fakeapp)" '[ ! -e "$HOME/.config/fakeapp" ]'
pruef "Ticked Flatpak leftover is gone" '[ ! -e "$HOME/.var/app/org.test.App" ]'
pruef "Unticked leftover stays (.cache/FakeApp)" '[ -e "$HOME/.cache/FakeApp/c" ]'
pruef "Unticked leftover stays (fakeapp-bin)" '[ -e "$HOME/.local/share/fakeapp-bin" ]'
pruef "Unrelated folder stays" '[ -e "$HOME/.config/anderes" ]'
pruef "Leftover list offers exact name matches only" '! grep -q "fakeapp-bin" "$W/log" && grep -q "FakeApp" "$W/log"'
# d) Right-click mode: a copy on the desktop -> package fakeapp is recognised and goes straight to confirmation
rm -f "$W/removed" "$W/aufruf" "$W/log"; mkdir -p "$HOME/Schreibtisch"; touch "$HOME/Schreibtisch/fakeapp.desktop" "$HOME/Schreibtisch/fremd.desktop" "$HOME/Schreibtisch/plasma-desktop.desktop"
KD_REST="" "$hier/clearout" "$HOME/Schreibtisch/fakeapp.desktop"
pruef "Right-click: copy recognised, pacman -Rns fakeapp" 'grep -q -- "-Rns --noconfirm fakeapp" "$W/aufruf" && ! grep -q -- "--checklist .*Which programs" "$W/log"'
rm -f "$W/removed" "$W/aufruf"
"$hier/clearout" "$HOME/Schreibtisch/fremd.desktop"; rc=$?
pruef "Right-click: unknown entry -> error, nothing removed" '[ $rc -eq 1 ] && [ ! -e "$W/aufruf" ]'
"$hier/clearout" "$HOME/Schreibtisch/plasma-desktop.desktop"; rc=$?
pruef "Right-click: the desktop core is refused" '[ $rc -eq 1 ] && [ ! -e "$W/aufruf" ]'
# e) Start menu: appstream:// link
rm -f "$W/removed" "$W/aufruf" "$W/log"; export XDG_CACHE_HOME="$w/cache"
"$hier/clearout" appstream://fakeapp.desktop
pruef "Start menu: ID becomes the desktop file, pacman -Rns fakeapp" 'grep -q -- "-Rns --noconfirm fakeapp" "$W/aufruf" && [ ! -e "$W/discover" ]'
rm -f "$W/removed" "$W/aufruf"
"$hier/clearout" appstream://org.vendor.thing.desktop
pruef "Start menu: ID to package through the AppStream catalogue" 'grep -q -- "-Rns --noconfirm fakeapp" "$W/aufruf"'
rm -f "$W/removed" "$W/aufruf"
"$hier/clearout" appstream://voellig.unbekannt
pruef "Start menu: unknown links still go to Discover" 'grep -q "appstream://voellig.unbekannt" "$W/discover" && [ ! -e "$W/aufruf" ]'
pruef "The last link is written down" 'grep -q unbekannt "$XDG_CACHE_HOME/clearout-last-url"'
# f) Desktop components: delete only, never hide
rm -f "$W/removed" "$W/aufruf" "$W/log"; export PE_APPS="$w/applications"; mkdir -p "$PE_APPS" "$HOME/.local/share/applications"
printf '[Desktop Entry]\nName=Emoji Selector\nName[de]=Emoji-Auswahl\nExec=emojier\n' > "$PE_APPS/emoji.desktop"
printf '[Desktop Entry]\nName=Fake\nExec=f\n' > "$PE_APPS/fakeapp.desktop"
: > "$W/log"; KD_SEL="" "$hier/clearout"
pruef "The list offers a desktop component for deletion" 'grep -q "Part of the desktop" "$W/log" && grep -q "Emoji Selector" "$W/log"'
pruef "Hiding is offered nowhere" '! grep -q -i -E "hide|ausblend" "$W/log" && ! grep -q -i "ausblend" "$hier/clearout" "$hier/clearout-window"'
"$hier/clearout" "$PE_APPS/fakeapp.desktop" >/dev/null 2>&1; rm -f "$W/removed" "$W/aufruf"
# g) Delete a desktop component permanently and restore it
rm -f "$W/aufruf" "$W/log" "$HOME/.local/share/applications/"*.desktop
export PE_PREFIX="$w/" PE_CONF="$w/pacman.conf" PATH="$w/usr/bin:$PATH"
mkdir -p "$w/usr/bin" "$w/usr/share/kglobalaccel" "$w/usr/share/locale/de" "$w/usr/share/verzeichnis"
for f in usr/bin/plasma-emojier usr/share/kglobalaccel/org.kde.plasma.emojier.desktop usr/share/locale/de/org.kde.plasma.emojier.mo usr/share/andere-datei.txt; do echo x > "$w/$f"; done
chmod +x "$w/usr/bin/plasma-emojier"
printf '[Desktop Entry]\nName=Emoji Selector\nExec=plasma-emojier\n' > "$PE_APPS/org.kde.plasma.emojier.desktop"
printf '[options]\nHoldPkg = pacman\n\n[core]\nInclude = x\n' > "$PE_CONF"
KD_WAHL=0 "$hier/clearout" "$PE_APPS/org.kde.plasma.emojier.desktop"
pruef "Delete: program and shortcut file are gone" '[ ! -e "$w/usr/bin/plasma-emojier" ] && [ ! -e "$w/usr/share/kglobalaccel/org.kde.plasma.emojier.desktop" ] && [ ! -e "$w/usr/share/locale/de/org.kde.plasma.emojier.mo" ]'
pruef "Delete: unrelated file and folder stay" '[ -e "$w/usr/share/andere-datei.txt" ] && [ -d "$w/usr/share/verzeichnis" ]'
pruef "Delete: NoExtract is in the [options] section" 'awk "/^\[options\]/{o=1} /^\[core\]/{o=0} o&&/^NoExtract = .*plasma-emojier/{f=1} END{exit !f}" "$PE_CONF" && grep -q "BEGIN org.kde.plasma.emojier plasma-desktop" "$PE_CONF" && grep -q "^HoldPkg = pacman" "$PE_CONF"'
pruef "Delete: backup of pacman.conf created" '[ -e "$PE_CONF.clearout.bak" ]'
pruef "Delete: no menu copy left over" '[ ! -e "$HOME/.local/share/applications/org.kde.plasma.emojier.desktop" ]'
: > "$W/log"; KD_SEL="restore:org.kde.plasma.emojier:plasma-desktop" "$hier/clearout"
pruef "Restore: block removed, package reinstalled" '! grep -q "clearout" "$PE_CONF" && grep -q "^HoldPkg" "$PE_CONF" && grep -q -- "-S --noconfirm plasma-desktop" "$W/aufruf"'
# Blocks written by 0.1.0 (marker "programm-entfernen") are listed and can be restored
printf '[options]\n# programm-entfernen BEGIN org.kde.plasma.emojier plasma-desktop\nNoExtract = usr/bin/plasma-emojier\n# programm-entfernen END org.kde.plasma.emojier\nHoldPkg = pacman\n' > "$PE_CONF"; rm -f "$W/aufruf"
: > "$W/log"; KD_SEL="" "$hier/clearout"
pruef "Block from 0.1.0: offered for restoring" 'grep -q "restore:org.kde.plasma.emojier:plasma-desktop" "$W/log"'
KD_SEL="restore:org.kde.plasma.emojier:plasma-desktop" "$hier/clearout"
pruef "Block from 0.1.0: restoring removes it and reinstalls the package" '! grep -q -E "programm-entfernen|NoExtract" "$PE_CONF" && grep -q "^HoldPkg" "$PE_CONF" && grep -q -- "-S --noconfirm plasma-desktop" "$W/aufruf"'
# h) Start menu action "Delete permanently …" for component entries
rm -f "$HOME/.local/share/applications/"*.desktop; printf '[Desktop Entry]\nName=Emoji Selector\nActions=a;b;\n[Desktop Action a]\nName=A\n' > "$PE_APPS/org.kde.plasma.emojier.desktop"
export PE_ME="/x/clearout"; "$hier/clearout" --menu; M="$HOME/.local/share/applications/org.kde.plasma.emojier.desktop"
pruef "Menu: action added, existing ones stay" 'grep -q "^Actions=a;b;ClearoutDelete;$" "$M" && grep -q "Exec=/x/clearout --component org.kde.plasma.emojier.desktop" "$M" && grep -q "Desktop Action a" "$M" && grep -q "^X-Clearout-Menu" "$M" && grep -q "^Name\[de\]=Endgültig löschen" "$M"'
U="$HOME/.local/share/applications"; S="$HOME/.local/state/clearout/menu-copies"
pruef "Menu: every program gets Remove program" 'grep -q "^Actions=ClearoutRemove;$" "$U/fakeapp.desktop" && grep -q "^Exec=/x/clearout $PE_APPS/fakeapp.desktop$" "$U/fakeapp.desktop" && grep -q "^Name\[de\]=Programm entfernen …$" "$U/fakeapp.desktop" && grep -q "^Exec=f$" "$U/fakeapp.desktop"'
# Rebuilding: stale copies go, the user's own and edited copies stay, Flatpaks and changed entries are picked up
rm -f "$U/"*.desktop "$S"; mkdir -p "$PE_FPAPPS"
printf '[Desktop Entry]\nName=Settings\n' > "$PE_APPS/systemsettings.desktop"
printf '[Desktop Entry]\nName=Test App\nExec=flatpak run org.test.App\n' > "$PE_FPAPPS/org.test.App.desktop"
printf '[Desktop Entry]\nName=Mine\n' > "$U/emoji.desktop"; printf '[Desktop Entry]\nX-Clearout-Menu=true\nName=Gone\n' > "$U/gone.desktop"
"$hier/clearout" --menu
pruef "Menu: copy of a program that is gone is removed" '[ ! -e "$U/gone.desktop" ]'
pruef "Menu: the user's own entry stays untouched" '[ "$(cat "$U/emoji.desktop")" = "[Desktop Entry]
Name=Mine" ]'
pruef "Menu: system programs get no entry" '[ ! -e "$U/systemsettings.desktop" ]'
pruef "Menu: Flatpaks get Remove program" 'grep -q "^Exec=/x/clearout $PE_FPAPPS/org.test.App.desktop$" "$U/org.test.App.desktop"'
echo "Icon=my-icon" >> "$U/fakeapp.desktop"; sed -i "s/^Name=Emoji Selector$/Name=Emoji Picker/" "$PE_APPS/org.kde.plasma.emojier.desktop"; rm "$PE_FPAPPS/org.test.App.desktop"
"$hier/clearout" --menu
pruef "Menu: a copy the user edited stays" 'grep -q "^Icon=my-icon$" "$U/fakeapp.desktop"'
pruef "Menu: a changed entry is rebuilt" 'grep -q "^Name=Emoji Picker$" "$U/org.kde.plasma.emojier.desktop" && grep -q ClearoutDelete "$U/org.kde.plasma.emojier.desktop"'
pruef "Menu: an uninstalled Flatpak loses its copy" '[ ! -e "$U/org.test.App.desktop" ]'
rm -f "$PE_APPS/systemsettings.desktop"
# i) Selection window: gets name, description, hint, tag
rm -f "$W/log" "$HOME/.local/share/applications/"*.desktop
printf '#!/usr/bin/env bash\ncp "$1" "$W/tsv"\necho pkg:fakeapp\n' > "$w/fenster-stub"; chmod +x "$w/fenster-stub"
printf '[Desktop Entry]\nName=Emoji Selector\nName[de]=Emoji-Auswahl\nComment=Pick emojis\nComment[de]=Emojis auswählen\nExec=plasma-emojier\n' > "$PE_APPS/org.kde.plasma.emojier.desktop"
PE_FENSTER="$w/fenster-stub" "$hier/clearout"
pruef "Window: every line has 4 fields" 'awk -F"\t" "NF!=4{f=1} END{exit f}" "$W/tsv" && [ -s "$W/tsv" ]'
pruef "Window: program with description, no hint" 'grep -q -P "^fakeapp\tEin Test\t\tpkg:fakeapp$" "$W/tsv"'
pruef "Window: Flatpak with its name" 'grep -q -P "^TestApp \(Flatpak\)\t.*\t\tfp:org.test.App$" "$W/tsv"'
pruef "Window: component with description and hint" 'grep -q -P "^Emoji Selector\tPick emojis\tPart of the desktop\tkern:org.kde.plasma.emojier.desktop$" "$W/tsv"'
pruef "Window: sorted by name, case-insensitive" 'cut -f1 "$W/tsv" | sort -f -c'
pruef "Window: the selection is processed" 'grep -q -- "-Rns --noconfirm fakeapp" "$W/aufruf"'
rm -f "$W/tsv"; LANG=de_DE.UTF-8 PE_FENSTER="$w/fenster-stub" "$hier/clearout" >/dev/null 2>&1
pruef "Window: German system language gives German names and hints" 'grep -q -P "^Emoji-Auswahl\tEmojis auswählen\tTeil des Desktops\tkern:" "$W/tsv"'
# j) Files tab: files from the window go to clearout-shred, --files opens the Files tab
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" > "$W/sicher-args"\n' > "$w/sicher-stub"; chmod +x "$w/sicher-stub"
printf '#!/usr/bin/env bash\necho "$@" > "$W/seite"\nprintf "datei:/tmp/ein ordner/a b.txt\\ndatei:/tmp/zwei.txt\\n"\n' > "$w/fenster-dateien"; chmod +x "$w/fenster-dateien"
rm -f "$W/sicher-args" "$W/seite" "$W/aufruf"
PE_FENSTER="$w/fenster-dateien" PE_SICHER="$w/sicher-stub" "$hier/clearout" --files
pruef "Files: the window gets the files page" 'grep -q -- "--page files" "$W/seite"'
pruef "Files: paths (spaces included) reach clearout-shred unchanged" '[ "$(cat "$W/sicher-args")" = "/tmp/ein ordner/a b.txt
/tmp/zwei.txt" ]'
pruef "Files: programs are not touched (neither pacman nor flatpak)" '[ ! -e "$W/aufruf" ]'
printf '#!/usr/bin/env bash\necho "$@" > "$W/seite"\nexit 1\n' > "$w/fenster-nur-args"; chmod +x "$w/fenster-nur-args"
rm -f "$W/seite"; PE_FENSTER="$w/fenster-nur-args" "$hier/clearout"
pruef "Programs: the window starts on the programs page" 'grep -q -- "--page programs" "$W/seite"'
# k) If the window crashes the user sees a message; cancelling stays silent
printf '#!/usr/bin/env bash\necho "Traceback: boom im Fenster" >&2\nexit 2\n' > "$w/fenster-absturz"; chmod +x "$w/fenster-absturz"
rm -f "$W/log"; PE_FENSTER="$w/fenster-absturz" "$hier/clearout"; rc=$?
pruef "Window crash: exit 1 and an error dialog with the message" '[ $rc -eq 1 ] && grep -- --error "$W/log" | grep -q "boom im Fenster"'
: > "$W/log"; PE_FENSTER="$w/fenster-nur-args" "$hier/clearout"; rc=$?
pruef "Cancel in the window: exit 0, no error message" '[ $rc -eq 0 ] && ! grep -q -- --error "$W/log"'
QT_QPA_PLATFORM=offscreen python3 "$hier/clearout-window" /nicht/da.tsv 2>/dev/null; rc=$?
pruef "The window reports a Python error with code 2 (not 1 like cancel)" '[ $rc -eq 2 ]'
# l) Shortening paths to ~ on the Files tab: only real home paths, never a mere name prefix
kurz_ergebnis=$(QT_QPA_PLATFORM=offscreen python3 - "$hier/clearout-window" <<'PY' 2>&1
import importlib.machinery, importlib.util, os, sys
l = importlib.machinery.SourceFileLoader("fenster", sys.argv[1]); sp = importlib.util.spec_from_loader("fenster", l)
f = importlib.util.module_from_spec(sp); l.exec_module(f); h = os.path.expanduser("~")
for p in (h, h + "/Dokumente", h + "-backup", h + "-backup/x", "/mnt/daten" + h, "/mnt/daten" + h + "/x", "/anderswo"):
    print(f.kurz(p))
PY
)
pruef "Path shortening: only home paths become ~" '[ "$kurz_ergebnis" = "~
~/Dokumente
$HOME-backup
$HOME-backup/x
/mnt/daten$HOME
/mnt/daten$HOME/x
/anderswo" ]'
# m) The Files tab refuses protected paths (same rule as clearout-shred), allowed ones are listed
mkdir -p "$HOME/Dokumente"; echo x > "$HOME/Dokumente/ok.txt"
schutz_ergebnis=$(QT_QPA_PLATFORM=offscreen python3 - "$hier/clearout-window" "$w" <<'PY' 2>&1
import importlib.machinery, importlib.util, os, sys
l = importlib.machinery.SourceFileLoader("fenster", sys.argv[1]); sp = importlib.util.spec_from_loader("fenster", l)
f = importlib.util.module_from_spec(sp); l.exec_module(f); h = os.path.expanduser("~")
from PyQt6.QtWidgets import QApplication
app = QApplication([]); w = f.Fenster([], 1)
for p in ("/", "/usr", h, sys.argv[2], h + "/Dokumente", h + "/Dokumente/ok.txt"):
    print(int(f.geschuetzt(p)))
w.dateien_hinzu(["/", h, h + "/Dokumente/ok.txt"])
print("listed:", " ".join(w.dat.zeilen), "| hint visible:", w.dat_hinweis.isVisibleTo(w))
PY
)
pruef "Window: geschuetzt() follows the rule" '[ "$(head -6 <<<"$schutz_ergebnis" | tr "\n" " ")" = "1 1 1 1 0 0 " ]'
pruef "Window: only the allowed path is listed, the hint appears" 'tail -1 <<<"$schutz_ergebnis" | grep -q "listed: datei:$HOME/Dokumente/ok.txt | hint visible: True"'
# n) The root part trusts nothing it is given (fixed conf, files must belong to the package)
rootlauf() { # LOESCHEN|WIEDER arguments...: root script through the pkexec stand-in, output including errors
  ( source <(sed -n '1,/^# .desktop file (right-click)/p' "$hier/clearout" | sed '$d'); v=ROOT_$1; shift; pkexec bash -c "${!v}" _ "$@" ) 2>&1
}
neu_conf() { printf '[options]\nHoldPkg = pacman\n\n[core]\nInclude = x\n' > "$PE_CONF"; rm -f "$PE_CONF.clearout.bak" "$W/aufruf"; }
echo x > "$w/usr/share/fremd.txt"; echo x > "$w/usr/bin/plasma-emojier"; E=org.kde.plasma.emojier
neu_conf; out=$(rootlauf LOESCHEN $E plasma-desktop "$w/usr/share/fremd.txt"); rc=$?
pruef "Root: a file that is not part of the package is refused" '[ $rc -ne 0 ] && [ -e "$w/usr/share/fremd.txt" ] && ! grep -q "BEGIN" "$PE_CONF" && grep -q "Not part of plasma-desktop" <<<"$out"'
neu_conf; rootlauf LOESCHEN $E plasma-desktop /nicht-im-prefix/datei >/dev/null; rc=$?
pruef "Root: a path outside /usr/ is refused" '[ $rc -ne 0 ] && ! grep -q "BEGIN" "$PE_CONF"'
neu_conf; rootlauf LOESCHEN $E plasma-desktop "$w/usr/../home/x" >/dev/null; rc=$?
pruef "Root: a path with .. is refused" '[ $rc -ne 0 ] && ! grep -q "BEGIN" "$PE_CONF"'
neu_conf; rootlauf LOESCHEN $E bash "$w/usr/bin/plasma-emojier" >/dev/null; rc=$?
pruef "Root: another package (bash) is refused, the file stays" '[ $rc -ne 0 ] && [ -e "$w/usr/bin/plasma-emojier" ] && ! grep -q "BEGIN" "$PE_CONF"'
neu_conf; rootlauf LOESCHEN $'x\nNoExtract = etc/passwd' plasma-desktop "$w/usr/bin/plasma-emojier" >/dev/null; rc=$?
pruef "Root: an invalid ID (with a line break) is refused, nothing in the conf" '[ $rc -ne 0 ] && ! grep -q "passwd" "$PE_CONF" && [ -e "$w/usr/bin/plasma-emojier" ]'
neu_conf; rootlauf LOESCHEN "$PE_CONF" $E plasma-desktop "$w/usr/bin/plasma-emojier" >/dev/null; rc=$?
pruef "Root: the old calling convention (conf as first argument) is refused" '[ $rc -ne 0 ] && [ -e "$w/usr/bin/plasma-emojier" ] && ! grep -q "BEGIN" "$PE_CONF"'
pruef "Root: the conf path is fixed, no argument and no variable" 'grep -c "^conf=/etc/pacman.conf" "$hier/clearout" | grep -qx 2 && ! grep -q "conf=\$1" "$hier/clearout"'
neu_conf; rootlauf LOESCHEN $E plasma-desktop "$w/usr/bin/plasma-emojier" >/dev/null; rc=$?
pruef "Root: a file from the package is still deleted and recorded" '[ $rc -eq 0 ] && [ ! -e "$w/usr/bin/plasma-emojier" ] && grep -q "BEGIN $E plasma-desktop" "$PE_CONF" && grep -q "^NoExtract = .*plasma-emojier" "$PE_CONF"'
rm -f "$W/aufruf"; rootlauf WIEDER $E bash >/dev/null; rc=$?
pruef "Root: restoring another package is refused, no pacman -S" '[ $rc -ne 0 ] && ! grep -q -- "-S --noconfirm bash" "$W/aufruf" 2>/dev/null'
neu_conf; rootlauf WIEDER $E plasma-desktop >/dev/null; rc=$?
pruef "Root: restoring without a recorded block is refused" '[ $rc -ne 0 ] && ! grep -q -- "-S --noconfirm" "$W/aufruf" 2>/dev/null'
# o) Language choice: the saved choice beats the system language, also for the dialogs after the window
S="$HOME/.config/clearout/language"; mkdir -p "${S%/*}"; echo de > "$S"; rm -f "$W/tsv"
PE_FENSTER="$w/fenster-stub" KD_ANTWORT=nein "$hier/clearout" >/dev/null 2>&1
pruef "Language: saved German beats an English system" 'grep -q -P "^Emoji-Auswahl\tEmojis auswählen\tTeil des Desktops\tkern:" "$W/tsv"'
printf '#!/usr/bin/env bash\necho en > "$HOME/.config/clearout/language"\necho pkg:fakeapp\n' > "$w/fenster-englisch"; chmod +x "$w/fenster-englisch"
: > "$W/log"; PE_FENSTER="$w/fenster-englisch" KD_ANTWORT=nein "$hier/clearout" >/dev/null 2>&1
pruef "Language: switched in the window, the next dialog follows" 'grep -q "This will be removed" "$W/log" && ! grep -q "Das wird entfernt" "$W/log"'
mkdir -p "$HOME/Dokumente/Ordner"; rm -f "$S"
sprach_ergebnis=$(QT_QPA_PLATFORM=offscreen python3 - "$hier/clearout-window" <<'PY' 2>&1
import importlib.machinery, importlib.util, os, sys
l = importlib.machinery.SourceFileLoader("fenster", sys.argv[1]); sp = importlib.util.spec_from_loader("fenster", l)
f = importlib.util.module_from_spec(sp); l.exec_module(f); h = os.path.expanduser("~")
from PyQt6.QtWidgets import QApplication
app = QApplication([]); w = f.Fenster([("org.x", "", "", "restore:org.x:plasma-desktop")], 1)
w.dateien_hinzu([h + "/Dokumente/Ordner"]); w.prog.angehakt.add("restore:org.x:plasma-desktop")
print(w.titel.text(), "|", w.sprache.currentText())
w.sprache.setCurrentIndex(1)
zeile, box = w.dat.zeilen["datei:" + h + "/Dokumente/Ordner"]
etikett = [c.text() for c in zeile.findChildren(f.QLabel) if c.objectName() == "etikett"]
print(w.titel.text(), "|", w.r_prog.text(), "|", w.zaehler.text(), "|", box.isChecked(), etikett, "|", open(f.SPRACHDATEI).read().strip())
w.seite(0); beschr = [c.voll for c in w.prog.zeilen["restore:org.x:plasma-desktop"][0].findChildren(f.Gekuerzt) if c.objectName() == "beschr"]
print(beschr, "|", w.ok.text())
PY
)
pruef "Language: the window starts in the system language" '[ "$(sed -n 1p <<<"$sprach_ergebnis")" = "Delete securely | English" ]'
pruef "Language: switching translates the window and keeps the ticks" '[ "$(sed -n 2p <<<"$sprach_ergebnis")" = "Sicher löschen | Programme | 1 Eintrag ausgewählt | True ['"'"'Ordner'"'"'] | de" ]'
pruef "Language: rows from the script follow the switch" '[ "$(sed -n 3p <<<"$sprach_ergebnis")" = "['"'"'Gelöscht, aus dem Paket plasma-desktop wiederherstellbar'"'"'] | Wiederherstellen" ]'
# p) Programs installed by hand: only an entry in the user's own folder, no package
rm -f "$U/"*.desktop "$PE_APPS/"*.desktop "$PE_FPAPPS/"*.desktop "$W/aufruf" "$HOME/.config/clearout/language" "$HOME/.local/state/clearout/menu-copies"; unset KD_REST
L="$HOME/.local"; mkdir -p "$L/bin" "$L/opt/BigEngine-5.9/bin" "$L/opt/Other" "$L/share/godot" "$HOME/.config/autostart" "$HOME/.config/systemd/user" "$HOME/Downloads/Some Setup" "$HOME/Projekt"
prog_datei() { printf '#!/bin/sh\n' > "$1"; chmod +x "$1"; }
eintrag() { printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s\n' "$2" "$3" > "$U/$1.desktop"; }
liste_hat() { grep -q -F -- " $1 " "$W/log"; }   # path offered in the dialog
prog_datei "$L/bin/godot"; prog_datei "$L/bin/uv"; prog_datei "$L/opt/BigEngine-5.9/bin/Editor"; prog_datei "$HOME/Downloads/Some Setup/run"; echo x > "$HOME/Projekt/tool.py"; echo x > "$L/share/godot/save"
ln -s "$L/opt/BigEngine-5.9/bin/Editor" "$L/bin/bigedit"
eintrag org.godotengine.Godot "Godot Engine" "$L/bin/godot %f"; eintrag big-engine-5.9 "Big Engine" "\"$L/opt/BigEngine-5.9/bin/Editor\" %f -x=1"
eintrag "my tool" "My Tool" "env A=1 $L/bin/uv run --script \"$HOME/Projekt/tool.py\" %f"; eintrag setup "Setup" "\"$HOME/Downloads/Some Setup/run\""
eintrag hidden "Hidden" "x"; echo NoDisplay=true >> "$U/hidden.desktop"; eintrag clearout Clearout "/x/clearout"; eintrag godot-url "Godot links" "$L/bin/godot --url %u"; eintrag godot4 "Godot 4" "$L/bin/godot4"
cp "$U/godot-url.desktop" "$HOME/.config/autostart/"; printf '[Service]\nExecStart=%s --serve\n' "$L/bin/godot" > "$HOME/.config/systemd/user/helper.service"
chmod 755 "$U/setup.desktop"; vorher=$(cat "$U/org.godotengine.Godot.desktop")
"$hier/clearout" --menu; G="$U/org.godotengine.Godot.desktop"
pruef "By hand: the entry gets Remove program" 'grep -q "^Actions=ClearoutRemove;$" "$G" && grep -q "^Exec=/x/clearout \"$G\"$" "$G" && ! grep -q "^X-Clearout-Menu" "$G"'
pruef "By hand: apart from the action the entry is unchanged" '[ "$(sed -e "/^Actions=ClearoutRemove;$/d" -e "/^\[Desktop Action ClearoutRemove\]$/,\$d" "$G")" = "$vorher" ] && [ -x "$U/setup.desktop" ]'
pruef "By hand: hidden entries and Clearout itself get none" '! grep -q ClearoutRemove "$U/hidden.desktop" "$U/clearout.desktop"'
stand=$(stat -c "%n %i %.9Y" "$U" "$U/"*); "$hier/clearout" --menu-own
pruef "By hand: a second run writes nothing (the path unit comes to rest)" '[ "$stand" = "$(stat -c "%n %i %.9Y" "$U" "$U/"*)" ]'
"$hier/clearout" --menu
pruef "By hand: rebuilding the copies keeps the entry" '[ -e "$G" ] && [ "$(grep -c "^\[Desktop Action ClearoutRemove\]" "$G")" = 1 ]'
KD_ANTWORT=nein "$hier/clearout" "$G"
pruef "By hand: Cancel deletes nothing" '[ -e "$G" ] && [ -e "$L/bin/godot" ]'
: > "$W/log"; rm -f "$W/systemctl"; "$hier/clearout" "$G"
pruef "By hand: program and entry are gone" '[ ! -e "$L/bin/godot" ] && [ ! -e "$G" ] && [ ! -e "$W/aufruf" ]'
pruef "By hand: what started it goes too (entry, autostart, service)" '[ ! -e "$U/godot-url.desktop" ] && [ ! -e "$HOME/.config/autostart/godot-url.desktop" ] && [ ! -e "$HOME/.config/systemd/user/helper.service" ] && grep -q "disable --now helper.service" "$W/systemctl"'
pruef "By hand: a program with a similar name stays" '[ -e "$U/godot4.desktop" ]'
pruef "By hand: data is offered but not ticked" 'liste_hat "$L/share/godot" && [ -e "$L/share/godot/save" ]'
"$hier/clearout" appstream://big-engine-5.9
pruef "By hand: program folder and link are gone (through appstream too), the neighbour stays" '[ ! -e "$L/opt/BigEngine-5.9" ] && [ ! -L "$L/bin/bigedit" ] && [ -d "$L/opt/Other" ] && [ ! -e "$U/big-engine-5.9.desktop" ]'
: > "$W/log"; "$hier/clearout" "$U/my tool.desktop"
pruef "By hand: script in a project folder: only the entry goes, script and interpreter stay" '[ ! -e "$U/my tool.desktop" ] && [ -e "$HOME/Projekt/tool.py" ] && [ -e "$L/bin/uv" ] && grep -q "Projekt/tool.py" "$W/log"'
eintrag moved Moved "$L/bin/uv run --script \"$HOME/Projekt/moved away.py\""; "$hier/clearout" "$U/moved.desktop"
pruef "By hand: the script is gone: the interpreter still stays" '[ -e "$L/bin/uv" ] && [ ! -e "$U/moved.desktop" ]'
: > "$W/log"; KD_REST="$HOME/Projekt" "$hier/clearout" "$U/setup.desktop"
pruef "By hand: a path that was not offered is never deleted; no download folder set up: home is not taken for one" '[ -e "$HOME/Projekt/tool.py" ] && [ -e "$HOME/Downloads/Some Setup/run" ] && ! liste_hat "$HOME/Downloads"'
eintrag voices "Voices" "\"$HOME/Downloads/Some Setup/run\""; : > "$W/log"; DL="$HOME/Downloads" "$hier/clearout" "$U/voices.desktop"
pruef "By hand: folder in Downloads is offered unticked, the program in it is gone" 'liste_hat "$HOME/Downloads/Some Setup" && [ -d "$HOME/Downloads/Some Setup" ] && [ ! -e "$HOME/Downloads/Some Setup/run" ]'
prog_datei "$HOME/Projekt/run"; eintrag dots "Dots" "$HOME/Downloads/../Projekt/run"; : > "$W/log"; DL="$HOME/Downloads" "$hier/clearout" "$U/dots.desktop"
pruef "By hand: .. does not lead out of the program folders" '[ -e "$HOME/Projekt/run" ] && ! grep -q -- --checklist "$W/log"'
mkdir -p "$L/opt/locked/sub"; prog_datei "$L/opt/locked/sub/locked"; chmod 555 "$L/opt/locked/sub"; eintrag locked Locked "$L/opt/locked/sub/locked"; : > "$W/log"; "$hier/clearout" "$U/locked.desktop"; chmod 755 "$L/opt/locked/sub"
pruef "By hand: if deleting fails there is an error and the entry stays" '[ -e "$U/locked.desktop" ] && grep -q -- "--error Not everything worked" "$W/log"'
# The user's own version of a packaged entry: gets the action, removes the package, goes with it
printf '[Desktop Entry]\nName=Fake\nExec=f\n' > "$PE_APPS/fakeapp.desktop"; eintrag fakeapp "My Fake" "$L/bin/wrapper"; rm -f "$W/removed"
"$hier/clearout" --menu-own; pruef "Own version of a packaged entry: gets the action" 'grep -q ClearoutRemove "$U/fakeapp.desktop"'
printf '#!/usr/bin/env bash\n[ "$1" = pacman ] && rm -f "$PE_APPS/fakeapp.desktop"\nexec "$@"\n' > "$w/bin/pkexec"
KD_REST="" "$hier/clearout" "$U/fakeapp.desktop"
pruef "Own version of a packaged entry: the package is removed, no dead entry stays" 'grep -q -- "-Rns --noconfirm fakeapp" "$W/aufruf" && [ ! -e "$U/fakeapp.desktop" ]'
exit $fehler
