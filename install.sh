#!/usr/bin/env bash
# Installs Clearout for the current user: programs, icons, launchers, Dolphin menus and the start menu hook.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
bin=$HOME/.local/bin; apps=$HOME/.local/share/applications; menus=$HOME/.local/share/kio/servicemenus
desk=$(xdg-user-dir DESKTOP)
mkdir -p "$bin" "$apps" "$menus" "$desk"

# Version 0.1.0 used German file names: remove them so no entry points to a program that is gone
rm -f "$bin"/{sicher-loeschen,programm-entfernen,programm-entfernen-fenster,shelly-weiche} \
  "$menus"/{sicher-loeschen,programm-entfernen}.desktop \
  "$apps"/{sicher-loeschen,programm-entfernen,programm-entfernen-url}.desktop \
  "$desk/Aufräumen.desktop" "$desk/Sicher löschen.desktop" "$desk/Programm entfernen.desktop" \
  "$HOME"/.local/share/icons/hicolor/*/apps/{sicher-loeschen,programm-entfernen}.png
grep -l -s '^X-Programm-Entfernen-Menue=true' "$apps"/*.desktop | xargs -r -d '\n' rm -f

install -Dm755 "$here/clearout" "$bin/clearout"
install -Dm755 "$here/clearout-shred" "$bin/clearout-shred"
install -Dm755 "$here/clearout-window" "$bin/clearout-window"

install -Dm644 "$here/icons/clearout.svg" "$HOME/.local/share/icons/hicolor/scalable/apps/clearout.svg"
# No icon cache here: KDE then no longer finds the SVG. Remove one that an older version wrote.
rm -f "$HOME/.local/share/icons/hicolor/icon-theme.cache"

cat > "$menus/clearout-shred.desktop" <<MENU
[Desktop Entry]
Type=Service
MimeType=all/all;
Actions=clearoutShred
X-KDE-Priority=TopLevel

[Desktop Action clearoutShred]
Name=Delete permanently (shred)
Name[de]=Endgültig löschen (Shred)
Icon=clearout
Exec=$bin/clearout-shred %F
MENU
cat > "$menus/clearout-remove.desktop" <<MENU
[Desktop Entry]
Type=Service
MimeType=application/x-desktop;
Actions=clearoutRemove
X-KDE-Priority=TopLevel

[Desktop Action clearoutRemove]
Name=Remove program (with leftovers)
Name[de]=Programm entfernen (samt Resten)
Icon=clearout
Exec=$bin/clearout %F
MENU
chmod +x "$menus/clearout-shred.desktop" "$menus/clearout-remove.desktop"

starter() { # file Exec extra-lines
  cat > "$1" <<APP
[Desktop Entry]
Type=Application
Name=Clearout
Comment=Remove programs and securely delete files
Comment[de]=Programme entfernen und Dateien sicher löschen
Icon=clearout
Exec=$2
Terminal=false
Categories=Utility;
Actions=Files;
$3
[Desktop Action Files]
Name=Delete files securely
Name[de]=Dateien sicher löschen
Icon=clearout
Exec=$bin/clearout --files
APP
  chmod +x "$1"; }
# The menu launcher also handles appstream:// links ("Uninstall or Manage Add-Ons" in the start menu).
# It must not be NoDisplay, or KDE skips it and picks another handler such as Shelly.
# To undo: xdg-mime default org.kde.discover.urlhandler.desktop x-scheme-handler/appstream
starter "$apps/clearout.desktop" "$bin/clearout %u" $'MimeType=x-scheme-handler/appstream;\nInitialPreference=100\n'
starter "$desk/Clearout.desktop" "$bin/clearout" ""
xdg-mime default clearout.desktop x-scheme-handler/appstream
# With Shelly installed KDE still opens Shelly for these links: a user copy of its launcher sends them to Clearout.
# To undo: delete ~/.local/share/applications/com.shellyorg.shelly.desktop
if [ -e /usr/share/applications/com.shellyorg.shelly.desktop ]; then
  install -Dm755 "$here/clearout-shelly" "$bin/clearout-shelly"
  sed 's|^Exec=/usr/bin/shelly-ui %u$|Exec='"$bin"'/clearout-shelly %u|' \
    /usr/share/applications/com.shellyorg.shelly.desktop > "$apps/com.shellyorg.shelly.desktop"
fi
"$bin/clearout" --menu   # start menu right-click: "Remove program …" on every program

# Rebuild those entries whenever programs are installed, updated or removed.
# To undo: systemctl --user disable --now clearout-menu.path clearout-own.path, then delete the four files.
units=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user; mkdir -p "$units"
cat > "$units/clearout-menu.service" <<UNIT
[Unit]
Description=Clearout: update the start menu entries for removing programs

[Service]
Type=oneshot
# let pacman or flatpak finish first
ExecStartPre=/usr/bin/sleep 3
ExecStart=$bin/clearout --menu
UNIT
cat > "$units/clearout-menu.path" <<UNIT
[Unit]
Description=Clearout: notice installed and removed programs

[Path]
PathChanged=/usr/share/applications
PathChanged=/var/lib/flatpak/exports/share/applications
PathChanged=$HOME/.local/share/flatpak/exports/share/applications

[Install]
WantedBy=default.target
UNIT
# Programs installed by hand put their entry into the user's own folder. This needs its own unit: "--menu" rewrites the
# copies in that folder and would start itself again and again, "--menu-own" only writes entries that lack the action.
cat > "$units/clearout-own.service" <<UNIT
[Unit]
Description=Clearout: add the action for removing programs to entries of programs installed by hand

[Service]
Type=oneshot
ExecStartPre=/usr/bin/sleep 3
ExecStart=$bin/clearout --menu-own
UNIT
cat > "$units/clearout-own.path" <<UNIT
[Unit]
Description=Clearout: notice programs installed by hand

[Path]
PathChanged=$apps

[Install]
WantedBy=default.target
UNIT
systemctl --user daemon-reload 2>/dev/null && systemctl --user enable --now clearout-menu.path clearout-own.path 2>/dev/null ||
  echo "Note: the start menu entries are not updated automatically (systemd user session not reachable). Run install.sh again after installing programs."
echo "Done."
