#!/usr/bin/env bash
# Selbsttest mit Attrappen für pacman/pkexec/flatpak/kdialog und einem falschen Home-Ordner.
set -u
hier=$(cd "$(dirname "$0")" && pwd)
w=$(mktemp -d); trap 'rm -rf "$w"' EXIT; mkdir "$w/bin" "$w/home"
cat > "$w/bin/pacman" <<'S'
#!/usr/bin/env bash
case "$*" in
 "-Qlq plasma-desktop") printf '%s\n' "$W/usr/bin/plasma-emojier" "$W/usr/share/kglobalaccel/org.kde.plasma.emojier.desktop" "$W/usr/share/locale/de/org.kde.plasma.emojier.mo" "$W/usr/share/andere-datei.txt" "$W/usr/share/verzeichnis/" "$PE_APPS/org.kde.plasma.emojier.desktop";;
 "-Qqo -- "*/usr/bin/plasma-emojier) echo plasma-desktop;;
 "-S --noconfirm "*) echo "$*" >> "$W/aufruf";;
 "-Qo "*) shift; for f; do case "$f" in */org.kde.plasma.emojier.desktop) echo "$f is owned by plasma-desktop 1-1";; */emoji.desktop) echo "$f is owned by plasma-desktop 1-1";; */fakeapp.desktop) echo "$f is owned by fakeapp 1-1";; esac; done;;
 "-Qqo --"*) case "$3" in */applications/emoji.desktop|*/applications/org.kde.plasma.emojier.desktop) echo plasma-desktop;; */applications/fakeapp.desktop) echo fakeapp;; */applications/plasma-desktop.desktop) echo plasma-desktop;; *) exit 1;; esac;;
 -Qqo*) printf 'fakeapp\nother\n';;
 -Qi*) printf 'Name : fakeapp\nDescription : Ein Test\nRequired By : None\nName : other\nDescription : Zweites\nRequired By : fakeapp\n';;
 "-Rs -p"*) [ "${PACMAN_NEIN:-}" ] && { echo ":: Entfernen von fakeapp verletzt Abhängigkeit, benötigt von wichtig"; exit 1; }; printf 'fakeapp\nfakelib\n';;
 "-Qq --"*) [ ! -e "$W/removed" ];;
 "-Rns --noconfirm"*) echo "$*" >> "$W/aufruf"; touch "$W/removed";;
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
 *--checklist*"Welche Programme"*) printf '%s\n' $KD_SEL;;
 *--checklist*) printf '%s\n' "$KD_REST";;
 *warningyesnocancel*) exit "${KD_WAHL:-1}";;
 *warningcontinuecancel*) [ "${KD_ANTWORT:-ja}" = ja ];;
esac
S
chmod +x "$w/bin/"*; export PE_FENSTER=/nicht/da W="$w" PATH="$w/bin:$PATH" HOME="$w/home"
mkdir -p "$HOME/.config/fakeapp" "$HOME/.cache/FakeApp" "$HOME/.config/anderes" "$HOME/.var/app/org.test.App" "$HOME/.local/share/fakeapp-bin"
echo x > "$HOME/.config/fakeapp/c"; echo x > "$HOME/.cache/FakeApp/c"

fehler=0; pruef() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fehler=1; fi; }
# a) Abbruch im Bestätigungsdialog: nichts passiert
KD_SEL="pkg:fakeapp" KD_ANTWORT=nein "$hier/programm-entfernen"
pruef "Abbruch entfernt nichts" '[ ! -e "$W/aufruf" ]'
# b) pacman verweigert (wird gebraucht): Fehlermeldung, nichts entfernt
KD_SEL="pkg:fakeapp" PACMAN_NEIN=1 "$hier/programm-entfernen"; rc=$?
pruef "Abhängigkeit: Fehler, nichts entfernt" '[ $rc -eq 1 ] && [ ! -e "$W/aufruf" ] && grep -q -- --error "$W/log"'
# c) Paket + Flatpak entfernen, Reste: nur zwei der drei Treffer angehakt
KD_SEL=$'pkg:fakeapp\nfp:org.test.App' KD_REST=$"$HOME/.config/fakeapp"$'\n'"$HOME/.var/app/org.test.App" "$hier/programm-entfernen"
pruef "pacman -Rns aufgerufen" 'grep -q -- "-Rns --noconfirm fakeapp" "$W/aufruf"'
pruef "Flatpak mit --delete-data" 'grep -q -- "uninstall -y --delete-data org.test.App" "$W/aufruf"'
pruef "Angehakter Rest weg (.config/fakeapp)" '[ ! -e "$HOME/.config/fakeapp" ]'
pruef "Angehakter Flatpak-Rest weg" '[ ! -e "$HOME/.var/app/org.test.App" ]'
pruef "Nicht angehakter Rest bleibt (.cache/FakeApp)" '[ -e "$HOME/.cache/FakeApp/c" ]'
pruef "Nicht angehakter Rest bleibt (fakeapp-bin)" '[ -e "$HOME/.local/share/fakeapp-bin" ]'
pruef "Fremdes bleibt" '[ -e "$HOME/.config/anderes" ]'
pruef "Rest-Liste bietet nur genaue Namenstreffer an" '! grep -q "fakeapp-bin" "$W/log" && grep -q "FakeApp" "$W/log"'
# d) Rechtsklick-Modus: Kopie auf dem Schreibtisch -> Paket fakeapp wird erkannt und direkt zur Bestätigung gebracht
rm -f "$W/removed" "$W/aufruf" "$W/log"; mkdir -p "$HOME/Schreibtisch"; touch "$HOME/Schreibtisch/fakeapp.desktop" "$HOME/Schreibtisch/fremd.desktop" "$HOME/Schreibtisch/plasma-desktop.desktop"
KD_REST="" "$hier/programm-entfernen" "$HOME/Schreibtisch/fakeapp.desktop"
pruef "Rechtsklick: Kopie erkannt, pacman -Rns fakeapp" 'grep -q -- "-Rns --noconfirm fakeapp" "$W/aufruf" && ! grep -q -- "--checklist .*Welche Programme" "$W/log"'
rm -f "$W/removed" "$W/aufruf"
"$hier/programm-entfernen" "$HOME/Schreibtisch/fremd.desktop"; rc=$?
pruef "Rechtsklick: unbekannter Eintrag -> Fehler, nichts entfernt" '[ $rc -eq 1 ] && [ ! -e "$W/aufruf" ]'
"$hier/programm-entfernen" "$HOME/Schreibtisch/plasma-desktop.desktop"; rc=$?
pruef "Rechtsklick: Desktop-Kern wird verweigert" '[ $rc -eq 1 ] && [ ! -e "$W/aufruf" ]'
# e) Startmenü: appstream://-Adresse
rm -f "$W/removed" "$W/aufruf" "$W/log"; export XDG_CACHE_HOME="$w/cache"
"$hier/programm-entfernen" appstream://fakeapp.desktop
pruef "Startmenü: ID wird zur Desktop-Datei, pacman -Rns fakeapp" 'grep -q -- "-Rns --noconfirm fakeapp" "$W/aufruf" && [ ! -e "$W/discover" ]'
rm -f "$W/removed" "$W/aufruf"
"$hier/programm-entfernen" appstream://org.vendor.thing.desktop
pruef "Startmenü: ID über AppStream-Katalog zum Paket" 'grep -q -- "-Rns --noconfirm fakeapp" "$W/aufruf"'
rm -f "$W/removed" "$W/aufruf"
"$hier/programm-entfernen" appstream://voellig.unbekannt
pruef "Startmenü: Unbekanntes geht wie früher an Discover" 'grep -q "appstream://voellig.unbekannt" "$W/discover" && [ ! -e "$W/aufruf" ]'
pruef "Letzte Adresse wird notiert" 'grep -q unbekannt "$XDG_CACHE_HOME/programm-entfernen-letzte-url"'
# f) Desktop-Bausteine: nur Löschen, nie Ausblenden
rm -f "$W/removed" "$W/aufruf" "$W/log"; export PE_APPS="$w/applications"; mkdir -p "$PE_APPS" "$HOME/.local/share/applications"
printf '[Desktop Entry]\nName=Emoji Selector\nName[de]=Emoji-Auswahl\nExec=emojier\n' > "$PE_APPS/emoji.desktop"
printf '[Desktop Entry]\nName=Fake\nExec=f\n' > "$PE_APPS/fakeapp.desktop"
: > "$W/log"; KD_SEL="" "$hier/programm-entfernen"
pruef "Liste bietet Desktop-Baustein zum Löschen an" 'grep -q "Teil des Desktops" "$W/log" && grep -q "Emoji-Auswahl" "$W/log"'
pruef "Nirgends gibt es Ausblenden" '! grep -q -i "ausblend" "$W/log" && ! grep -q -i "ausblend" "$hier/programm-entfernen" "$hier/programm-entfernen-fenster"'
"$hier/programm-entfernen" "$PE_APPS/fakeapp.desktop" >/dev/null 2>&1; rm -f "$W/removed" "$W/aufruf"
# g) Kern endgültig löschen und wiederherstellen
rm -f "$W/aufruf" "$W/log" "$HOME/.local/share/applications/"*.desktop
export PE_PREFIX="$w/" PE_CONF="$w/pacman.conf" PATH="$w/usr/bin:$PATH"
mkdir -p "$w/usr/bin" "$w/usr/share/kglobalaccel" "$w/usr/share/locale/de" "$w/usr/share/verzeichnis"
for f in usr/bin/plasma-emojier usr/share/kglobalaccel/org.kde.plasma.emojier.desktop usr/share/locale/de/org.kde.plasma.emojier.mo usr/share/andere-datei.txt; do echo x > "$w/$f"; done
chmod +x "$w/usr/bin/plasma-emojier"
printf '[Desktop Entry]\nName=Emoji Selector\nExec=plasma-emojier\n' > "$PE_APPS/org.kde.plasma.emojier.desktop"
printf '[options]\nHoldPkg = pacman\n\n[core]\nInclude = x\n' > "$PE_CONF"
KD_WAHL=0 "$hier/programm-entfernen" "$PE_APPS/org.kde.plasma.emojier.desktop"
pruef "Löschen: Programm und Tastenkürzel-Datei weg" '[ ! -e "$w/usr/bin/plasma-emojier" ] && [ ! -e "$w/usr/share/kglobalaccel/org.kde.plasma.emojier.desktop" ] && [ ! -e "$w/usr/share/locale/de/org.kde.plasma.emojier.mo" ]'
pruef "Löschen: fremde Datei und Ordner bleiben" '[ -e "$w/usr/share/andere-datei.txt" ] && [ -d "$w/usr/share/verzeichnis" ]'
pruef "Löschen: NoExtract steht im [options]-Abschnitt" 'awk "/^\[options\]/{o=1} /^\[core\]/{o=0} o&&/^NoExtract = .*plasma-emojier/{f=1} END{exit !f}" "$PE_CONF" && grep -q "BEGIN org.kde.plasma.emojier plasma-desktop" "$PE_CONF" && grep -q "^HoldPkg = pacman" "$PE_CONF"'
pruef "Löschen: Sicherung der pacman.conf angelegt" '[ -e "$PE_CONF.programm-entfernen.bak" ]'
pruef "Löschen: keine Ausblende-Kopie übrig" '[ ! -e "$HOME/.local/share/applications/org.kde.plasma.emojier.desktop" ]'
: > "$W/log"; KD_SEL="restore:org.kde.plasma.emojier:plasma-desktop" "$hier/programm-entfernen"
pruef "Wiederherstellen: Block entfernt, Paket neu installiert" '! grep -q "programm-entfernen" "$PE_CONF" && grep -q "^HoldPkg" "$PE_CONF" && grep -q -- "-S --noconfirm plasma-desktop" "$W/aufruf"'
# h) Startmenü-Zeile "Endgültig löschen …" für Kern-Einträge
rm -f "$HOME/.local/share/applications/"*.desktop; printf '[Desktop Entry]\nName=Emoji Selector\nActions=a;b;\n[Desktop Action a]\nName=A\n' > "$PE_APPS/org.kde.plasma.emojier.desktop"
export PE_ME="/x/programm-entfernen"; "$hier/programm-entfernen" --menue; M="$HOME/.local/share/applications/org.kde.plasma.emojier.desktop"
pruef "Menü: Aktion ergänzt, bestehende bleiben" 'grep -q "^Actions=a;b;ProgrammEntfernen;$" "$M" && grep -q "Exec=/x/programm-entfernen --kern org.kde.plasma.emojier.desktop" "$M" && grep -q "Desktop Action a" "$M" && grep -q "^X-Programm-Entfernen-Menue" "$M"'
pruef "Menü: fremde Einträge bleiben ohne Kopie" '[ ! -e "$HOME/.local/share/applications/fakeapp.desktop" ]'
# i) Neues Auswahlfenster: bekommt Name, Beschreibung, Hinweis, Tag
rm -f "$W/log" "$HOME/.local/share/applications/"*.desktop
printf '#!/usr/bin/env bash\ncp "$1" "$W/tsv"\necho pkg:fakeapp\n' > "$w/fenster-stub"; chmod +x "$w/fenster-stub"
printf '[Desktop Entry]\nName=Emoji Selector\nName[de]=Emoji-Auswahl\nComment=Emojis auswählen\nExec=plasma-emojier\n' > "$PE_APPS/org.kde.plasma.emojier.desktop"
PE_FENSTER="$w/fenster-stub" "$hier/programm-entfernen"
pruef "Fenster: jede Zeile hat 4 Felder" 'awk -F"\t" "NF!=4{f=1} END{exit f}" "$W/tsv" && [ -s "$W/tsv" ]'
pruef "Fenster: Programm mit Beschreibung ohne Hinweis" 'grep -q -P "^fakeapp\tEin Test\t\tpkg:fakeapp$" "$W/tsv"'
pruef "Fenster: Flatpak mit Namen" 'grep -q -P "^TestApp \(Flatpak\)\t.*\t\tfp:org.test.App$" "$W/tsv"'
pruef "Fenster: Kern mit Beschreibung und Hinweis" 'grep -q -P "^Emoji-Auswahl\tEmojis auswählen\tTeil des Desktops\tkern:org.kde.plasma.emojier.desktop$" "$W/tsv"'
pruef "Fenster: nach Namen sortiert, Groß/Klein egal" 'cut -f1 "$W/tsv" | sort -f -c'
pruef "Fenster: Auswahl wird verarbeitet" 'grep -q -- "-Rns --noconfirm fakeapp" "$W/aufruf"'
# j) Reiter „Dateien“: Dateien aus dem Fenster gehen an sicher-loeschen, --dateien öffnet die Dateien-Seite
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" > "$W/sicher-args"\n' > "$w/sicher-stub"; chmod +x "$w/sicher-stub"
printf '#!/usr/bin/env bash\necho "$@" > "$W/seite"\nprintf "datei:/tmp/ein ordner/a b.txt\\ndatei:/tmp/zwei.txt\\n"\n' > "$w/fenster-dateien"; chmod +x "$w/fenster-dateien"
rm -f "$W/sicher-args" "$W/seite" "$W/aufruf"
PE_FENSTER="$w/fenster-dateien" PE_SICHER="$w/sicher-stub" "$hier/programm-entfernen" --dateien
pruef "Dateien: Fenster bekommt die Seite „dateien“" 'grep -q -- "--seite dateien" "$W/seite"'
pruef "Dateien: Pfade (auch mit Leerzeichen) kommen unverändert bei sicher-loeschen an" '[ "$(cat "$W/sicher-args")" = "/tmp/ein ordner/a b.txt
/tmp/zwei.txt" ]'
pruef "Dateien: Programme werden dabei nicht angefasst (weder pacman noch flatpak)" '[ ! -e "$W/aufruf" ]'
printf '#!/usr/bin/env bash\necho "$@" > "$W/seite"\nexit 1\n' > "$w/fenster-nur-args"; chmod +x "$w/fenster-nur-args"
rm -f "$W/seite"; PE_FENSTER="$w/fenster-nur-args" "$hier/programm-entfernen"
pruef "Programme: Fenster startet auf der Seite „programme“" 'grep -q -- "--seite programme" "$W/seite"'
# k) Stürzt das Fenster ab, sieht der Nutzer eine Meldung; Abbrechen bleibt still
printf '#!/usr/bin/env bash\necho "Traceback: boom im Fenster" >&2\nexit 2\n' > "$w/fenster-absturz"; chmod +x "$w/fenster-absturz"
rm -f "$W/log"; PE_FENSTER="$w/fenster-absturz" "$hier/programm-entfernen"; rc=$?
pruef "Fenster-Absturz: Exit 1 und Fehlerdialog mit der Meldung" '[ $rc -eq 1 ] && grep -- --error "$W/log" | grep -q "boom im Fenster"'
: > "$W/log"; PE_FENSTER="$w/fenster-nur-args" "$hier/programm-entfernen"; rc=$?
pruef "Abbrechen im Fenster: Exit 0, keine Fehlermeldung" '[ $rc -eq 0 ] && ! grep -q -- --error "$W/log"'
QT_QPA_PLATFORM=offscreen python3 "$hier/programm-entfernen-fenster" /nicht/da.tsv 2>/dev/null; rc=$?
pruef "Fenster meldet einen Python-Fehler mit Code 2 (nicht 1 wie Abbrechen)" '[ $rc -eq 2 ]'
# l) „~“-Kürzung der Pfade im Dateien-Reiter: nur echte Home-Pfade, nie ein bloßer Namensanfang
kurz_ergebnis=$(QT_QPA_PLATFORM=offscreen python3 - "$hier/programm-entfernen-fenster" <<'PY' 2>&1
import importlib.machinery, importlib.util, os, sys
l = importlib.machinery.SourceFileLoader("fenster", sys.argv[1]); sp = importlib.util.spec_from_loader("fenster", l)
f = importlib.util.module_from_spec(sp); l.exec_module(f); h = os.path.expanduser("~")
for p in (h, h + "/Dokumente", h + "-backup", h + "-backup/x", "/mnt/daten" + h, "/mnt/daten" + h + "/x", "/anderswo"):
    print(f.kurz(p))
PY
)
pruef "Pfadkürzung: nur Home-Pfade werden zu ~" '[ "$kurz_ergebnis" = "~
~/Dokumente
$HOME-backup
$HOME-backup/x
/mnt/daten$HOME
/mnt/daten$HOME/x
/anderswo" ]'
# m) Dateien-Reiter lehnt geschützte Pfade ab (gleiche Regel wie sicher-loeschen), erlaubte kommen in die Liste
mkdir -p "$HOME/Dokumente"; echo x > "$HOME/Dokumente/ok.txt"
schutz_ergebnis=$(QT_QPA_PLATFORM=offscreen python3 - "$hier/programm-entfernen-fenster" "$w" <<'PY' 2>&1
import importlib.machinery, importlib.util, os, sys
l = importlib.machinery.SourceFileLoader("fenster", sys.argv[1]); sp = importlib.util.spec_from_loader("fenster", l)
f = importlib.util.module_from_spec(sp); l.exec_module(f); h = os.path.expanduser("~")
from PyQt6.QtWidgets import QApplication
app = QApplication([]); w = f.Fenster([], 1)
for p in ("/", "/usr", h, sys.argv[2], h + "/Dokumente", h + "/Dokumente/ok.txt"):
    print(int(f.geschuetzt(p)))
w.dateien_hinzu(["/", h, h + "/Dokumente/ok.txt"])
print("in Liste:", " ".join(w.dat.zeilen), "| Hinweis sichtbar:", w.dat_hinweis.isVisibleTo(w))
PY
)
pruef "Fenster: geschuetzt() stimmt mit der Regel überein" '[ "$(head -6 <<<"$schutz_ergebnis" | tr "\n" " ")" = "1 1 1 1 0 0 " ]'
pruef "Fenster: nur der erlaubte Pfad landet in der Liste, Hinweis erscheint" 'tail -1 <<<"$schutz_ergebnis" | grep -q "in Liste: datei:$HOME/Dokumente/ok.txt | Hinweis sichtbar: True"'
# n) Root-Teil vertraut nichts, was ihm übergeben wird (feste conf, Dateien müssen zum Paket gehören)
rootlauf() { # LOESCHEN|WIEDER Argumente...: Root-Skript über die pkexec-Attrappe, Ausgabe samt Fehlern
  ( source <(sed -n '1,/^# .desktop-Datei (Rechtsklick)/p' "$hier/programm-entfernen" | sed '$d'); v=ROOT_$1; shift; pkexec bash -c "${!v}" _ "$@" ) 2>&1
}
neu_conf() { printf '[options]\nHoldPkg = pacman\n\n[core]\nInclude = x\n' > "$PE_CONF"; rm -f "$PE_CONF.programm-entfernen.bak" "$W/aufruf"; }
echo x > "$w/usr/share/fremd.txt"; echo x > "$w/usr/bin/plasma-emojier"; E=org.kde.plasma.emojier
neu_conf; out=$(rootlauf LOESCHEN $E plasma-desktop "$w/usr/share/fremd.txt"); rc=$?
pruef "Root: Datei, die nicht zum Paket gehört, wird abgelehnt" '[ $rc -ne 0 ] && [ -e "$w/usr/share/fremd.txt" ] && ! grep -q "BEGIN" "$PE_CONF" && grep -q "Gehört nicht zu plasma-desktop" <<<"$out"'
neu_conf; rootlauf LOESCHEN $E plasma-desktop /nicht-im-prefix/datei >/dev/null; rc=$?
pruef "Root: Pfad außerhalb von /usr/ wird abgelehnt" '[ $rc -ne 0 ] && ! grep -q "BEGIN" "$PE_CONF"'
neu_conf; rootlauf LOESCHEN $E plasma-desktop "$w/usr/../home/x" >/dev/null; rc=$?
pruef "Root: Pfad mit .. wird abgelehnt" '[ $rc -ne 0 ] && ! grep -q "BEGIN" "$PE_CONF"'
neu_conf; rootlauf LOESCHEN $E bash "$w/usr/bin/plasma-emojier" >/dev/null; rc=$?
pruef "Root: fremdes Paket (bash) wird abgelehnt, Datei bleibt" '[ $rc -ne 0 ] && [ -e "$w/usr/bin/plasma-emojier" ] && ! grep -q "BEGIN" "$PE_CONF"'
neu_conf; rootlauf LOESCHEN $'x\nNoExtract = etc/passwd' plasma-desktop "$w/usr/bin/plasma-emojier" >/dev/null; rc=$?
pruef "Root: ungültige ID (mit Zeilenumbruch) wird abgelehnt, nichts in der conf" '[ $rc -ne 0 ] && ! grep -q "passwd" "$PE_CONF" && [ -e "$w/usr/bin/plasma-emojier" ]'
neu_conf; rootlauf LOESCHEN "$PE_CONF" $E plasma-desktop "$w/usr/bin/plasma-emojier" >/dev/null; rc=$?
pruef "Root: alte Aufrufart (conf als erstes Argument) wird abgelehnt" '[ $rc -ne 0 ] && [ -e "$w/usr/bin/plasma-emojier" ] && ! grep -q "BEGIN" "$PE_CONF"'
pruef "Root: die conf ist fest eingetragen, kein Argument und keine Variable" 'grep -c "^conf=/etc/pacman.conf" "$hier/programm-entfernen" | grep -qx 2 && ! grep -q "conf=\$1" "$hier/programm-entfernen"'
neu_conf; rootlauf LOESCHEN $E plasma-desktop "$w/usr/bin/plasma-emojier" >/dev/null; rc=$?
pruef "Root: Datei aus dem Paket wird weiterhin gelöscht und eingetragen" '[ $rc -eq 0 ] && [ ! -e "$w/usr/bin/plasma-emojier" ] && grep -q "BEGIN $E plasma-desktop" "$PE_CONF" && grep -q "^NoExtract = .*plasma-emojier" "$PE_CONF"'
rm -f "$W/aufruf"; rootlauf WIEDER $E bash >/dev/null; rc=$?
pruef "Root: Wiederherstellen mit fremdem Paket wird abgelehnt, kein pacman -S" '[ $rc -ne 0 ] && ! grep -q -- "-S --noconfirm bash" "$W/aufruf" 2>/dev/null'
neu_conf; rootlauf WIEDER $E plasma-desktop >/dev/null; rc=$?
pruef "Root: Wiederherstellen ohne eingetragenen Block wird abgelehnt" '[ $rc -ne 0 ] && ! grep -q -- "-S --noconfirm" "$W/aufruf" 2>/dev/null'
exit $fehler
