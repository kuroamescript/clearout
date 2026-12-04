# Aufräumen

Remove programs and securely delete files on KDE Plasma by clicking, without opening a terminal.

Aufräumen is one window with two tabs. **Programme** removes installed programs together with the settings and data they leave in your home folder. **Dateien** overwrites files and folders with `shred` before deleting them. It hooks into the places where you already look for these actions: the start menu, the desktop and Dolphin's right-click menu.

The interface is in German.

| Programme | Dateien |
|---|---|
| ![Programs tab with two programs selected](docs/programme.png) | ![Files tab with three files selected](docs/dateien.png) |

**Version 0.1.0** · [Changelog](CHANGELOG.md)

## What it does

### Removing programs

- The list shows every pacman package that has a start menu entry and that no other package depends on, plus your Flatpak apps.
- Before anything happens, pacman does a dry run (`pacman -Rs -p`). If the removal would break another package, Aufräumen stops and tells you which one.
- Packages are removed with `pacman -Rns`, which also drops dependencies nobody needs anymore. You confirm with your password in the usual polkit dialog. Flatpaks are removed with `flatpak uninstall --delete-data`.
- Afterwards it looks for leftovers in `~/.config`, `~/.cache`, `~/.local/share`, `~/.local/state` and `~/.var/app` whose name matches the package exactly. They are all ticked; untick whatever you want to keep, such as game saves.
- Some programs are not packages of their own but part of `plasma-desktop`, for example the emoji picker. Those show up as "Teil des Desktops". Aufräumen deletes only that program's files and adds them as `NoExtract` lines to `/etc/pacman.conf`, so the next update does not bring them back. The list then offers to restore them.

### Deleting files securely

- Drag files or folders into the window, or use the buttons. Each file is overwritten three times with random data, once with zeros, and then removed (`shred -f -u -z -n 3`).
- It refuses `/`, the folders directly below it (`/usr`, `/home`, ...), your home folder and every folder that contains it. Files and folders inside your home folder are fine.
- If a file has more than one name (a hard link), the confirmation dialog says so. The data is overwritten everywhere, but only the chosen name is removed.

### Where to find it

| Where | What you click | What opens |
|---|---|---|
| Start menu and desktop | **Aufräumen** | The window on the Programme tab |
| Start menu and desktop | Right-click **Aufräumen** → **Dateien sicher löschen** | The window on the Dateien tab |
| Start menu | Right-click a program → **Erweiterungen deinstallieren oder verwalten …** | Removal of exactly that program, instead of Discover |
| Start menu | Right-click a desktop component → **Endgültig löschen …** | Deletion of that component |
| Dolphin | Right-click any file or folder → **Endgültig löschen (Shred)** | Secure deletion |
| Dolphin | Right-click a program launcher → **Programm entfernen (samt Resten)** | Removal of that program |

## Requirements

- Arch Linux or a distribution based on it (pacman)
- KDE Plasma 6 with Dolphin and `kdialog`
- polkit (`pkexec`), which every Plasma desktop already has
- Python 3 with PyQt6 for the window. Without PyQt6 you get a plain `kdialog` checklist instead.
- Pillow, only for `install.sh`, which uses it to scale the icons
- Flatpak is optional

```bash
sudo pacman -S --needed kdialog python-pyqt6 python-pillow
```

## Installation

```bash
git clone https://github.com/kuroamescript/aufraeumen.git
cd aufraeumen
./install.sh
```

Everything is installed into your own user account, nothing needs root. Running `install.sh` again is safe; do it after you pull a new version.

`install.sh` creates or changes these files:

- `~/.local/bin/sicher-loeschen`, `~/.local/bin/programm-entfernen` and `~/.local/bin/programm-entfernen-fenster`
- the icons in `~/.local/share/icons/hicolor/*/apps/`
- the Dolphin menus `sicher-loeschen.desktop` and `programm-entfernen.desktop` in `~/.local/share/kio/servicemenus/`
- the launcher `~/.local/share/applications/programm-entfernen.desktop` and `Aufräumen.desktop` on your desktop
- the default handler for `appstream://` links (`~/.config/mimeapps.list`), so the start menu entry for uninstalling opens Aufräumen
- if the package manager Shelly is installed: a user copy of its launcher that sends `appstream://` links to Aufräumen and everything else to Shelly, because Plasma otherwise picks Shelly for these links
- user copies of the start menu entries of `plasma-desktop` components with the extra **Endgültig löschen …** action, marked with `X-Programm-Entfernen-Menue=true`

## Uninstalling

Restore any deleted desktop components first (tick them in the list), otherwise their `NoExtract` lines stay in `/etc/pacman.conf`. Then:

```bash
rm -f ~/.local/bin/{sicher-loeschen,programm-entfernen,programm-entfernen-fenster,shelly-weiche}
rm -f ~/.local/share/kio/servicemenus/{sicher-loeschen,programm-entfernen}.desktop
rm -f ~/.local/share/applications/{programm-entfernen,com.shellyorg.shelly}.desktop "$(xdg-user-dir DESKTOP)/Aufräumen.desktop"
grep -l '^X-Programm-Entfernen-Menue=true' ~/.local/share/applications/*.desktop | xargs -r rm -f
rm -f ~/.local/share/icons/hicolor/*/apps/{sicher-loeschen,programm-entfernen}.png
xdg-mime default org.kde.discover.urlhandler.desktop x-scheme-handler/appstream
kbuildsycoca6
```

## Limits

- On SSDs, USB sticks and SD cards the drive decides where data really ends up, and copy-on-write file systems such as Btrfs and ZFS write changes to new blocks. Snapshots and backups keep their own copies. In all these cases `shred` cannot guarantee that nothing is left. The confirmation dialog says this too. If you need that guarantee, use full-disk encryption or keep sensitive files in an encrypted vault (Plasma Vaults).
- The leftover search only finds folders named exactly like the package. Programs that store data under another name are missed, and the list does not offer AppImages or programs you installed by hand.
- Plasma does not let other programs add entries to the right-click menu of the start menu. Aufräumen takes over the existing **Erweiterungen deinstallieren oder verwalten …** entry instead, which only appears for programs with AppStream metadata.
- Deleting a desktop component runs a short script as root through `pkexec`. The script checks its arguments: only `plasma-desktop` is allowed, and every file has to belong to that package according to pacman. The script itself comes from `~/.local/bin/programm-entfernen`, though, and anyone who can change that file can change the checks as well. A root-owned helper with its own polkit rule would close this gap.
- When you delete a desktop component for the first time, a copy of the original is saved as `/etc/pacman.conf.programm-entfernen.bak`.

## Tests

```bash
./test.sh
./test-programm.sh
```

Both replace `kdialog`, `pacman`, `pkexec` and `flatpak` with stand-ins and work in a temporary folder. They never remove anything from your real system.

## License

[GPL-3.0-or-later](LICENSE)
