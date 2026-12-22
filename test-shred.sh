#!/usr/bin/env bash
# Self-test for clearout-shred with a stand-in for kdialog: file, folder, link, special characters, cancel, protection.
set -u
hier=$(cd "$(dirname "$0")" && pwd)
w=$(mktemp -d); trap 'rm -rf "$w"' EXIT
mkdir "$w/bin"
cat > "$w/bin/kdialog" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "$KD_LOG"
case "$*" in *warningcontinuecancel*) [ "${KD_ANTWORT:-ja}" = ja ];; esac
STUB
chmod +x "$w/bin/kdialog"; export KD_LOG="$w/log" PATH="$w/bin:$PATH"
unset LANGUAGE LC_ALL LC_MESSAGES; export LANG=C XDG_CONFIG_HOME="$w/config"

mkdir -p "$w/d/ordner mit leer/unter" "$w/d/ordner mit leer/x"; cd "$w/d"
echo geheim > "datei 'mit' Leer & <zeichen>.txt"; echo a > "ordner mit leer/unter/a.txt"
ln -s "datei 'mit' Leer & <zeichen>.txt" link; echo bleibt > bleibt.txt; echo auch > abbruch.txt

fehler=0; pruef() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fehler=1; fi; }
KD_ANTWORT=nein "$hier/clearout-shred" abbruch.txt
pruef "Cancel leaves the file alone" '[ -e abbruch.txt ]'
"$hier/clearout-shred" "datei 'mit' Leer & <zeichen>.txt" "ordner mit leer" link
pruef "File with special characters is gone" '[ ! -e "datei '"'"'mit'"'"' Leer & <zeichen>.txt" ]'
pruef "Folder and its contents are gone" '[ ! -e "ordner mit leer" ]'
pruef "Link is gone" '[ ! -L link ]'
pruef "Unrelated file stays" '[ -e bleibt.txt ]'
pruef "Success message" 'grep -q "Done: 3" "$KD_LOG"'
"$hier/clearout-shred" fehlt.txt; pruef "Missing file reports an error" '[ $? -eq 1 ] || grep -q -- --error "$KD_LOG"'
# Read-only files (chmod 444, e.g. a downloaded PDF or .git objects) must go too
mkdir -p "$w/d/repo/.git/objects/ab"; echo x > "$w/d/repo/.git/objects/ab/cdef"; chmod 444 "$w/d/repo/.git/objects/ab/cdef"; echo y > "$w/d/repo/normal.txt"
echo z > "$w/d/nur-lesen.pdf"; chmod 444 "$w/d/nur-lesen.pdf"; : > "$KD_LOG"
"$hier/clearout-shred" "$w/d/nur-lesen.pdf" "$w/d/repo" 2>/dev/null
pruef "Read-only file is gone" '[ ! -e "$w/d/nur-lesen.pdf" ]'
pruef "Folder with read-only files is completely gone" '[ ! -e "$w/d/repo" ]'
pruef "No error dialog, success instead" '! grep -q -- --error "$KD_LOG" && grep -q "Done: 2" "$KD_LOG"'
# If deleting really fails, the dialog names shred's actual reason
mkdir -p "$w/d/gesperrt"; echo q > "$w/d/gesperrt/f"; chmod 555 "$w/d/gesperrt"; : > "$KD_LOG"
"$hier/clearout-shred" "$w/d/gesperrt/f" 2>/dev/null; rc=$?
pruef "Undeletable: exit 1 and an error dialog with the real cause" '[ $rc -eq 1 ] && grep -- --error "$KD_LOG" | grep -q "gesperrt/f"'
chmod 755 "$w/d/gesperrt"
# Protection: "/", system folders, the home folder and its parents are never deleted.
# These cases run only with stand-ins for shred/find/rm/xargs (they just log) and a fake home in the temp folder.
mkdir -p "$w/stubs" "$w/home/Dokumente"
for t in shred find rm xargs; do printf '#!/usr/bin/env bash\necho "%s $*" >> "$AUFRUFE"\n' "$t" > "$w/stubs/$t"; chmod +x "$w/stubs/$t"; done
echo ok > "$w/d/darf-bleiben.txt"; export AUFRUFE="$w/aufrufe"
geschuetzt_test() { # name, arguments...; fake home, tools are stand-ins
  local name=$1; shift; : > "$AUFRUFE"; : > "$KD_LOG"
  HOME="$w/home" PATH="$w/stubs:$PATH" "$hier/clearout-shred" "$@" 2>/dev/null; rc=$?
  pruef "Protection: $name" '[ $rc -eq 1 ] && [ ! -s "$AUFRUFE" ] && grep -q -- --error "$KD_LOG" && ! grep -q warningcontinuecancel "$KD_LOG"'
}
geschuetzt_test "root folder is refused" /
geschuetzt_test "/usr (system folder) is refused" /usr
geschuetzt_test "home folder is refused" "$w/home"
geschuetzt_test "parents of the home folder are refused" "$w"
geschuetzt_test "applies even with an allowed file in the same call (all or nothing)" "$w/d/darf-bleiben.txt" /usr
pruef "Protection: the allowed file was not touched" '[ -e "$w/d/darf-bleiben.txt" ]'
# Allowed things still work: a file in the home folder, and a link to the home folder (only the link goes)
echo x > "$w/home/Dokumente/weg.txt"; ln -s "$w/home" "$w/d/heimlink"; : > "$KD_LOG"
HOME="$w/home" "$hier/clearout-shred" "$w/home/Dokumente/weg.txt" "$w/d/heimlink" 2>/dev/null
pruef "File in the home folder is deleted" '[ ! -e "$w/home/Dokumente/weg.txt" ]'
pruef "Link to the home folder: only the link goes" '[ ! -L "$w/d/heimlink" ] && [ -d "$w/home/Dokumente" ]'
# Names starting with "-" (relative call): find would take them for an option and folders would stay
mkdir -p -- "$w/d/-ordner"; echo x > "$w/d/-ordner/f.txt"; echo y > "$w/d/-datei.txt"; : > "$KD_LOG"
( cd "$w/d" && "$hier/clearout-shred" -ordner -datei.txt 2>/dev/null ); rc=$?
pruef "Name starting with \"-\": folder and file are gone" '[ ! -e "$w/d/-ordner" ] && [ ! -e "$w/d/-datei.txt" ]'
pruef "Name starting with \"-\": success without an error dialog" '[ $rc -eq 0 ] && ! grep -q -- --error "$KD_LOG" && grep -q "Done: 2" "$KD_LOG"'
# Hard links: shred overwrites the data everywhere, but only one name goes. The dialog says so first.
echo geheim > "$w/d/hl1"; ln "$w/d/hl1" "$w/d/hl2"; echo einzeln > "$w/d/ohne-hl"; : > "$KD_LOG"
"$hier/clearout-shred" "$w/d/ohne-hl" 2>/dev/null
pruef "File without more names: no hard link warning" '! grep -q "more names" "$KD_LOG"'
: > "$KD_LOG"; "$hier/clearout-shred" "$w/d/hl1" 2>/dev/null
pruef "Hard link: the dialog warns about the other names" 'grep -q "more names" "$KD_LOG"'
pruef "Hard link: the other name stays as an empty file, the data is gone" '[ ! -e "$w/d/hl1" ] && [ -e "$w/d/hl2" ] && [ ! -s "$w/d/hl2" ]'
# Language: German system language gives German dialogs
echo x > "$w/d/de.txt"; : > "$KD_LOG"
LANG=de_DE.UTF-8 "$hier/clearout-shred" "$w/d/de.txt" 2>/dev/null
pruef "German system language: German dialog and message" 'grep -q "Endgültig löschen" "$KD_LOG" && grep -q "Fertig: 1" "$KD_LOG"'
# The language chosen in the Clearout window beats the system language, both ways
mkdir -p "$XDG_CONFIG_HOME/clearout"; echo en > "$XDG_CONFIG_HOME/clearout/language"; echo x > "$w/d/en.txt"; : > "$KD_LOG"
LANG=de_DE.UTF-8 "$hier/clearout-shred" "$w/d/en.txt" 2>/dev/null
pruef "Saved English beats a German system" 'grep -q "Done: 1" "$KD_LOG" && ! grep -q "Fertig" "$KD_LOG"'
echo de > "$XDG_CONFIG_HOME/clearout/language"; echo x > "$w/d/de2.txt"; : > "$KD_LOG"
"$hier/clearout-shred" "$w/d/de2.txt" 2>/dev/null
pruef "Saved German beats an English system" 'grep -q "Fertig: 1" "$KD_LOG"'
rm -f "$XDG_CONFIG_HOME/clearout/language"
# install.sh in a fake home with stand-ins: replaces a 0.1.0 installation and leaves the user's own entries alone
I="$w/inst"; A="$I/.local/share/applications"; mkdir -p "$w/inst-stubs" "$I/.local/bin" "$A" "$I/Schreibtisch" "$I/.local/share/kio/servicemenus"
for t in xdg-mime kbuildsycoca6 gtk-update-icon-cache systemctl; do printf '#!/usr/bin/env bash\necho "%s $*" >> "$AUFRUFE"\n' "$t" > "$w/inst-stubs/$t"; done
printf '#!/usr/bin/env bash\necho "$HOME/Schreibtisch"\n' > "$w/inst-stubs/xdg-user-dir"; printf '#!/usr/bin/env bash\nexit 1\n' > "$w/inst-stubs/pacman"
chmod +x "$w/inst-stubs/"*
touch "$I/.local/bin/programm-entfernen" "$I/.local/share/kio/servicemenus/sicher-loeschen.desktop" "$A/programm-entfernen.desktop" "$I/Schreibtisch/Aufräumen.desktop"
printf '[Desktop Entry]\nX-Programm-Entfernen-Menue=true\n' > "$A/old-copy.desktop"; printf '[Desktop Entry]\nName=Mine\n' > "$A/mine.desktop"
mkdir -p "$I/.local/share/icons/hicolor"; touch "$I/.local/share/icons/hicolor/icon-theme.cache"
: > "$AUFRUFE"; HOME="$I" PATH="$w/inst-stubs:$PATH" "$hier/install.sh" >/dev/null 2>&1; rc=$?
pruef "install.sh: runs through" '[ $rc -eq 0 ]'
pruef "install.sh: start menu entries are rebuilt when programs come or go" 'grep -q "^PathChanged=/usr/share/applications$" "$XDG_CONFIG_HOME/systemd/user/clearout-menu.path" && grep -q "^ExecStart=$I/.local/bin/clearout --menu$" "$XDG_CONFIG_HOME/systemd/user/clearout-menu.service" && grep -q "^systemctl --user enable --now clearout-menu.path clearout-own.path$" "$AUFRUFE" && grep -q "^PathChanged=$A$" "$XDG_CONFIG_HOME/systemd/user/clearout-own.path" && grep -q "^ExecStart=$I/.local/bin/clearout --menu-own$" "$XDG_CONFIG_HOME/systemd/user/clearout-own.service"'
pruef "install.sh: no icon cache that hides the logo from KDE" '[ ! -e "$I/.local/share/icons/hicolor/icon-theme.cache" ] && ! grep -q "^gtk-update-icon-cache" "$AUFRUFE"'
pruef "install.sh: files of 0.1.0 are gone" '[ ! -e "$I/.local/bin/programm-entfernen" ] && [ ! -e "$I/.local/share/kio/servicemenus/sicher-loeschen.desktop" ] && [ ! -e "$A/programm-entfernen.desktop" ] && [ ! -e "$I/Schreibtisch/Aufräumen.desktop" ] && [ ! -e "$A/old-copy.desktop" ]'
pruef "install.sh: the user's own menu entry stays" '[ -e "$A/mine.desktop" ]'
pruef "install.sh: programs, logo, menus and launchers are in place" '[ -x "$I/.local/bin/clearout" ] && [ -x "$I/.local/bin/clearout-shred" ] && [ -x "$I/.local/bin/clearout-window" ] && [ -s "$I/.local/share/icons/hicolor/scalable/apps/clearout.svg" ] && [ -e "$I/.local/share/kio/servicemenus/clearout-shred.desktop" ] && [ -e "$I/.local/share/kio/servicemenus/clearout-remove.desktop" ] && [ -x "$I/Schreibtisch/Clearout.desktop" ] && grep -q "^MimeType=x-scheme-handler/appstream;" "$A/clearout.desktop"'
pruef "install.sh: one logo everywhere" '! grep -r -h "^Icon=" "$A/clearout.desktop" "$I/Schreibtisch/Clearout.desktop" "$I/.local/share/kio/servicemenus/" | grep -v -x "Icon=clearout"'
pruef "install.sh: start menu links go to Clearout" 'grep -q "xdg-mime default clearout.desktop x-scheme-handler/appstream" "$AUFRUFE"'
exit $fehler
