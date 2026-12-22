<img src="icons/clearout.svg" width="72" alt="Clearout logo">

# Clearout

Remove programs and securely delete files on KDE Plasma by clicking, without opening a terminal.

Clearout is one window with two tabs. **Programs** removes installed programs together with the settings and data they leave in your home folder. **Files** overwrites files and folders with `shred` before deleting them. It hooks into the places where you already look for these actions: the start menu, the desktop and Dolphin's right-click menu.

The interface is in English and German. It starts in your system language; the field at the right end of the tab row switches between English and Deutsch right away. Clearout remembers that choice for the window and its dialogs. The entries in Dolphin and the start menu follow the language of your desktop.

| Programs | Files |
|---|---|
| ![Programs tab with two programs selected](docs/programs.png) | ![Files tab with three files selected](docs/files.png) |

**Version 0.3.0** · [Changelog](CHANGELOG.md)

## What it does

### Removing programs

- The list shows every pacman package that has a start menu entry and that no other package depends on, plus your Flatpak apps.
- Before anything happens, pacman does a dry run (`pacman -Rs -p`).
- If other packages still need the program (you get there through the right-click entry), Clearout lists them and removes them along with it (`pacman -Rnc`) once you confirm. It refuses when that would take parts of the desktop or the system with it, such as `kwin` or `plasma-workspace`, and names them.
- Packages are removed with `pacman -Rns`, which also drops dependencies nobody needs anymore. You confirm with your password in the usual polkit dialog. Flatpaks are removed with `flatpak uninstall --delete-data`.
- Afterwards it looks for leftovers in `~/.config`, `~/.cache`, `~/.local/share`, `~/.local/state` and `~/.var/app` whose name matches the package exactly. They are all ticked; untick whatever you want to keep, such as game saves.
- Programs you installed by hand are removed through the right-click entry. Clearout reads the menu entry and lists the files that belong to it: what the entry starts, the program's folder in `~/.local/opt`, `~/.local/lib`, `~/.local/share`, `~/Applications`, `~/opt`, `~/Games` or your download folder, links in `~/.local/bin`, and autostart files or user services that start it. These are ticked. Folders it is not sure about, settings and data are listed without a tick. What you confirm is deleted for good.
- Some programs are not packages of their own but part of `plasma-desktop`, for example the emoji picker. Those show up as "Part of the desktop". Clearout deletes only that program's files and adds them as `NoExtract` lines to `/etc/pacman.conf`, so the next update does not bring them back. The list then offers to restore them.

### Deleting files securely

- Drag files or folders into the window, or use the buttons. Each file is overwritten three times with random data, once with zeros, and then removed (`shred -f -u -z -n 3`).
- It refuses `/`, the folders directly below it (`/usr`, `/home`, ...), your home folder and every folder that contains it. Files and folders inside your home folder are fine.
- If a file has more than one name (a hard link), the confirmation dialog says so. The data is overwritten everywhere, but only the chosen name is removed.

### Where to find it

| Where | What you click | What opens |
|---|---|---|
| Start menu and desktop | **Clearout** | The window on the Programs tab |
| Start menu and desktop | Right-click **Clearout** → **Delete files securely** | The window on the Files tab |
| Start menu | Right-click any program → **Remove program …** | Removal of exactly that program |
| Start menu | Right-click a program → **Uninstall or Manage Add-Ons** | The same, instead of Discover |
| Start menu | Right-click a desktop component → **Delete permanently …** | Deletion of that component |
| Dolphin | Right-click any file or folder → **Delete permanently (shred)** | Secure deletion |
| Dolphin | Right-click a program launcher → **Remove program (with leftovers)** | Removal of that program |

On a German system the entries read **Dateien sicher löschen**, **Programm entfernen …**, **Erweiterungen deinstallieren oder verwalten …**, **Endgültig löschen …**, **Endgültig löschen (Shred)** and **Programm entfernen (samt Resten)**.

## Requirements

- Arch Linux or a distribution based on it (pacman)
- KDE Plasma 6 with Dolphin and `kdialog`
- polkit (`pkexec`), which every Plasma desktop already has
- Python 3 with PyQt6 for the window. Without PyQt6 you get a plain `kdialog` checklist instead.
- Flatpak is optional

```bash
sudo pacman -S --needed kdialog python-pyqt6
```

## Installation

```bash
git clone https://github.com/kuroamescript/clearout.git
cd clearout
./install.sh
```

Everything is installed into your own user account, nothing needs root. Running `install.sh` again is safe; do it after you pull a new version. It also replaces an installation of version 0.1.0, which was still called Aufräumen and used German file names.

`install.sh` creates or changes these files:

- `~/.local/bin/clearout`, `~/.local/bin/clearout-shred` and `~/.local/bin/clearout-window`
- the logo `~/.local/share/icons/hicolor/scalable/apps/clearout.svg`, the only icon Clearout uses
- the Dolphin menus `clearout-shred.desktop` and `clearout-remove.desktop` in `~/.local/share/kio/servicemenus/`
- the launcher `~/.local/share/applications/clearout.desktop` and `Clearout.desktop` on your desktop
- the default handler for `appstream://` links (`~/.config/mimeapps.list`), so the start menu entry for uninstalling opens Clearout
- if the package manager Shelly is installed: `~/.local/bin/clearout-shelly` and a user copy of Shelly's launcher that sends `appstream://` links to Clearout and everything else to Shelly, because Plasma otherwise picks Shelly for these links
- user copies of the start menu entries in `~/.local/share/applications/` with the extra action **Remove program …** (or **Delete permanently …** for `plasma-desktop` components), marked with `X-Clearout-Menu=true`. Entries of desktop basics such as System Settings are left alone. Checksums of the copies are kept in `~/.local/state/clearout/menu-copies`, so a copy you edit later, for example in the menu editor, is not replaced.
- entries of programs you installed by hand get the same action added to the file itself, the rest of the file stays as it is
- `clearout-menu.path` and `clearout-menu.service` in `~/.config/systemd/user/`, enabled: they rebuild those copies whenever programs are installed, updated or removed, so no entry points to a program that is gone
- `clearout-own.path` and `clearout-own.service` in the same folder, enabled: they add the action when you install a program by hand

## Uninstalling

Restore any deleted desktop components first (tick them in the list), otherwise their `NoExtract` lines stay in `/etc/pacman.conf`. Then:

```bash
systemctl --user disable --now clearout-menu.path clearout-own.path
rm -f ~/.config/systemd/user/clearout-{menu,own}.{path,service}
rm -f ~/.local/bin/{clearout,clearout-shred,clearout-window,clearout-shelly}
rm -f ~/.local/share/kio/servicemenus/{clearout-shred,clearout-remove}.desktop
rm -f ~/.local/share/applications/{clearout,com.shellyorg.shelly}.desktop "$(xdg-user-dir DESKTOP)/Clearout.desktop"
grep -l '^X-Clearout-Menu=true' ~/.local/share/applications/*.desktop | xargs -r rm -f
sed -i -e '/^\[Desktop Action ClearoutRemove\]/,/^Exec=/d' -e '/^Actions=/s/ClearoutRemove;//' -e '/^Actions=$/d' ~/.local/share/applications/*.desktop
rm -f ~/.local/share/icons/hicolor/scalable/apps/clearout.svg
rm -rf ~/.config/clearout ~/.local/state/clearout
xdg-mime default org.kde.discover.urlhandler.desktop x-scheme-handler/appstream
kbuildsycoca6
```

## Limits

- On SSDs, USB sticks and SD cards the drive decides where data really ends up, and copy-on-write file systems such as Btrfs and ZFS write changes to new blocks. Snapshots and backups keep their own copies. In all these cases `shred` cannot guarantee that nothing is left. The confirmation dialog says this too. If you need that guarantee, use full-disk encryption or keep sensitive files in an encrypted vault (Plasma Vaults).
- The leftover search only finds folders named exactly like the package. Programs that store data under another name are missed. The list in the window does not offer programs you installed by hand, only the right-click entry does.
- For programs installed by hand Clearout can only go by the menu entry. A script started from a project folder stays, and so does everything outside your home folder, such as `/opt`; the dialog says so. Folders directly in your home folder, such as `~/.dropbox-dist`, are not searched. Entries that are symbolic links get no action.
- Plasma does not let other programs add entries to the right-click menu of the start menu. Clearout therefore keeps user copies of the entries with an extra action. Programs with AppStream metadata show KDE's **Uninstall or Manage Add-Ons** as well, which opens Clearout too.
- When other programs go along, the dependencies only they needed stay installed (no `-s`), so a meta package that goes along does not take every program it pulled in with it. `pacman -Qdtq` lists them.
- Deleting a desktop component runs a short script as root through `pkexec`. The script checks its arguments: only `plasma-desktop` is allowed, and every file has to belong to that package according to pacman. The script itself comes from `~/.local/bin/clearout`, though, and anyone who can change that file can change the checks as well. A root-owned helper with its own polkit rule would close this gap.
- When you delete a desktop component for the first time, a copy of the original is saved as `/etc/pacman.conf.clearout.bak`.

## Tests

```bash
./test-shred.sh
./test-programs.sh
```

Both replace `kdialog`, `pacman`, `pkexec` and `flatpak` with stand-ins and work in a temporary folder. They never remove anything from your real system.

## License

[GPL-3.0-or-later](LICENSE)
