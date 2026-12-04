# Changelog

All notable changes to this project are documented in this file.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses [Semantic Versioning](https://semver.org/).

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

[0.1.0]: https://github.com/kuroamescript/aufraeumen/releases/tag/v0.1.0
