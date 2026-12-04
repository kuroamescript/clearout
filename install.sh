#!/usr/bin/env bash
# Legt das Programm, den Rechtsklick-Eintrag im Dateimanager und den Desktop-Starter an.
set -eu
hier=$(cd "$(dirname "$0")" && pwd)
# Ohne Pillow ließen sich die Symbole nicht erzeugen: lieber vorher abbrechen, als halb installiert zu enden.
python3 -c 'import PIL' 2>/dev/null || { echo "Python-Pillow fehlt (für die Symbole). Installieren mit: sudo pacman -S python-pillow. Es wurde nichts installiert." >&2; exit 1; }
bin=$HOME/.local/bin/sicher-loeschen
install -Dm755 "$hier/sicher-loeschen" "$bin"
bin2=$HOME/.local/bin/programm-entfernen
install -Dm755 "$hier/programm-entfernen" "$bin2"
install -Dm755 "$hier/programm-entfernen-fenster" "$HOME/.local/bin/programm-entfernen-fenster"

# Symbole: aus dem 512er Bild alle Größen für das Symbolthema erzeugen
python3 - "$hier/icons" "$HOME/.local/share/icons/hicolor" <<'PY'
import sys, os
from PIL import Image
src, dst = sys.argv[1:3]
for name in ("sicher-loeschen", "programm-entfernen"):
    im = Image.open(f"{src}/{name}.png").convert("RGBA")
    for s in (16, 22, 24, 32, 48, 64, 96, 128, 256, 512):
        d = f"{dst}/{s}x{s}/apps"; os.makedirs(d, exist_ok=True)
        im.resize((s, s), Image.LANCZOS).save(f"{d}/{name}.png")
PY
gtk-update-icon-cache -q -t "$HOME/.local/share/icons/hicolor" 2>/dev/null || true

menu=$HOME/.local/share/kio/servicemenus/sicher-loeschen.desktop
mkdir -p "$(dirname "$menu")"
cat > "$menu" <<MENU
[Desktop Entry]
Type=Service
MimeType=all/all;
Actions=sicherLoeschen
X-KDE-Priority=TopLevel

[Desktop Action sicherLoeschen]
Name=Endgültig löschen (Shred)
Icon=sicher-loeschen
Exec=$bin %F
MENU
chmod +x "$menu"

menu2=$HOME/.local/share/kio/servicemenus/programm-entfernen.desktop
cat > "$menu2" <<MENU2
[Desktop Entry]
Type=Service
MimeType=application/x-desktop;
Actions=programmEntfernen
X-KDE-Priority=TopLevel

[Desktop Action programmEntfernen]
Name=Programm entfernen (samt Resten)
Icon=programm-entfernen
Exec=$bin2 %F
MENU2
chmod +x "$menu2"

starter() { # Datei Name Kommentar Programm Symbol
  cat > "$1" <<APP
[Desktop Entry]
Type=Application
Name=$2
Comment=$3
Icon=$5
Exec=$4
Terminal=false
Categories=Utility;
APP
  chmod +x "$1"; }
mkdir -p "$HOME/.local/share/applications"
desk=$(xdg-user-dir DESKTOP)
# Ein gemeinsamer Starter „Aufräumen“ (Programme entfernen + Dateien sicher löschen). Rechtsklick darauf springt direkt zu den Dateien.
rm -f "$HOME/.local/share/applications/sicher-loeschen.desktop" "$desk/Sicher löschen.desktop" "$desk/Programm entfernen.desktop"
starter "$HOME/.local/share/applications/programm-entfernen.desktop" "Aufräumen" "Programme entfernen und Dateien sicher löschen" "$bin2" programm-entfernen
starter "$desk/Aufräumen.desktop" "Aufräumen" "Programme entfernen und Dateien sicher löschen" "$bin2" programm-entfernen
# Startmenü: der Eintrag „Erweiterungen deinstallieren oder verwalten“ öffnet appstream://-Adressen.
# Der Handler darf nicht NoDisplay sein, sonst überspringt KDE ihn und nimmt z. B. Shelly.
# Rückgängig: xdg-mime default org.kde.discover.urlhandler.desktop x-scheme-handler/appstream
app=$HOME/.local/share/applications/programm-entfernen.desktop
sed -i 's|^Exec=.*|Exec='"$bin2"' %u|' "$app"
printf 'MimeType=x-scheme-handler/appstream;\nInitialPreference=100\n' >> "$app"
# Aktion „Dateien sicher löschen“ ganz zuletzt anhängen (sonst träfen die Zeilen darüber ihren Abschnitt)
for d in "$HOME/.local/share/applications/programm-entfernen.desktop" "$desk/Aufräumen.desktop"; do
  sed -i 's|^Categories=Utility;$|Categories=Utility;\nActions=Dateien;|' "$d"
  printf '\n[Desktop Action Dateien]\nName=Dateien sicher löschen\nIcon=sicher-loeschen\nExec=%s --dateien\n' "$bin2" >> "$d"
done
rm -f "$HOME/.local/share/applications/programm-entfernen-url.desktop"
xdg-mime default programm-entfernen.desktop x-scheme-handler/appstream
# KDE öffnet bei Shelly-Systemen für diese Adressen trotzdem Shelly: dessen Starter wird für den Benutzer
# so umgeleitet, dass appstream://-Adressen zu uns kommen. Rückgängig: ~/.local/share/applications/com.shellyorg.shelly.desktop löschen.
if [ -e /usr/share/applications/com.shellyorg.shelly.desktop ]; then
  install -Dm755 "$hier/shelly-weiche" "$HOME/.local/bin/shelly-weiche"
  sed 's|^Exec=/usr/bin/shelly-ui %u$|Exec='"$HOME"'/.local/bin/shelly-weiche %u|' \
    /usr/share/applications/com.shellyorg.shelly.desktop > "$HOME/.local/share/applications/com.shellyorg.shelly.desktop"
fi
"$bin2" --menue   # Startmenü-Rechtsklick „Endgültig löschen …“ für Bausteine des Desktops
echo "Fertig."
