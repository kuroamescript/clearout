# Changelog

All notable changes to this project are documented in this file.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses [Semantic Versioning](https://semver.org/).

## [0.4.0] - 2026-12-23

### Changed

- Clearout has no launcher anymore, neither in the start menu nor on the desktop: everything is done by right-click. `install.sh` removes the desktop icon of older versions.

### Removed

- The selection window with its program list and Files tab, and with it the language field: dialogs follow the system language. PyQt6 is no longer needed.
- Restoring deleted desktop components. To get one back, remove its block from `/etc/pacman.conf` and reinstall `plasma-desktop`.

### Added

- Right-click any program in the start menu → **Remove program …**, not only programs with AppStream metadata. A systemd user path unit rebuilds these entries whenever programs are installed, updated or removed. Entries you edited yourself are left alone.
- Programs you installed by hand (Godot, Unreal Engine, AppImages, ...) get **Remove program …** too. Clearout works out from the menu entry which files belong to the program and shows them before anything is deleted: program files are ticked, settings and data are not. Entries, autostart files and user services that start the program go along. New entries are picked up by a second path unit, `clearout-own.path`.
- Programs that other packages still need can be removed: Clearout lists those packages and removes them along with it after you confirm. It refuses when the desktop or the system would go with it (for example `kwin`, `plasma-workspace`).

### Fixed

- **Remove program …** did nothing for programs that KDE starts over D-Bus, such as Spectacle or KWalletManager.
- When no settings or data were left behind, the script stopped before the closing message, so a failed removal showed no error either.
- Data of a Flatpak that could not be removed was offered for deletion as a leftover.
- The leftover list showed full paths instead of `~`.
- Removing a program whose start menu entry you had changed yourself left a dead entry behind.
- The logo was missing in the start menu after a fresh install. `install.sh` no longer writes an icon cache to `~/.local/share/icons/hicolor` and removes one left by an older version, because KDE did not find the logo with it.

### Upgrading

- If you deleted desktop components with an older version and want them back, restore them **before** you upgrade: this version has no Restore anymore.
- Then run `git pull` and `./install.sh`. It removes the window and the desktop icon.

## [0.3.0] - 2026-12-04

### Added

- Language field at the right end of the tab row: English or Deutsch. The window switches right away and keeps ticked programs and chosen files. The choice is saved in `~/.config/clearout/language` and also applies to the dialogs and the next start. Without a choice Clearout follows the system language.

## [0.2.0] - 2026-12-04

### Changed

- Renamed from Aufräumen to Clearout. The programs are now `clearout`, `clearout-shred`, `clearout-window` and `clearout-shelly`, the Dolphin menus `clearout-shred.desktop` and `clearout-remove.desktop`.
- The interface is in English, and in German when the system language is German. This covers the window, the dialogs, the Dolphin menus and the launchers.
- One logo, `icons/clearout.svg`, for the window, launchers, menus and dialogs. It replaces the two PNG icons.
- New window design: a header with logo, title and a one-line explanation, a search field with a magnifier, a sort menu with a visible arrow, and a tinted background for ticked rows. Icons, checkboxes and the logo grow with the system font size.
- The window opens with the keyboard focus in the search field, or on "Choose files …" in the Files tab.
- Start menu copies are marked with `X-Clearout-Menu=true`, and `/etc/pacman.conf` blocks with `# clearout BEGIN`. Blocks written by 0.1.0 are still listed and can be restored.

### Removed

- Pillow is no longer needed. `install.sh` installs the SVG logo as it is.

### Upgrading

- Run `./install.sh`. It removes the files of 0.1.0 and their start menu copies, then installs Clearout. Your own launchers are left alone.

## [0.1.0] - 2026-12-04

First release.

### Added

- Window "Aufräumen" with two tabs: Programme and Dateien. Search, sorting, keyboard control (arrow keys, space, Esc), and text that scales with the system font size.
- Program removal for pacman packages (`pacman -Rns`, after a dry run with `pacman -Rs -p`) and Flatpaks (`flatpak uninstall --delete-data`).
- Leftover search in the home folder after a removal. Every match can be kept or deleted.
- Deleting single programs that ship inside `plasma-desktop`. Their files are excluded from updates with `NoExtract` and can be restored from the list.
- Secure deletion of files and folders with `shred`, from the window, by drag and drop or from Dolphin's right-click menu.
- Start menu integration: "Erweiterungen deinstallieren oder verwalten …" opens Aufräumen for that program, with a fallback to Discover for everything Aufräumen does not handle.
- Dolphin right-click entries "Endgültig löschen (Shred)" for files and "Programm entfernen (samt Resten)" for program launchers.
- `install.sh` for a per-user installation and self-tests that run with stand-ins.

### Security

- Secure deletion refuses `/`, the top-level system folders, the home folder and its parent folders.
- The confirmation dialog warns about files with hard links.
- The root scripts use a fixed path to `/etc/pacman.conf`, accept only `plasma-desktop` and check every file against `pacman -Qlq`.

[0.4.0]: https://github.com/kuroamescript/clearout/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/kuroamescript/clearout/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/kuroamescript/clearout/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/kuroamescript/clearout/releases/tag/v0.1.0
