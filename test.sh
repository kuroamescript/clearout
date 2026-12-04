#!/usr/bin/env bash
# Selbsttest mit Attrappe statt echtem kdialog: prüft Datei, Ordner, Link, Sonderzeichen, Abbruch.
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

mkdir -p "$w/d/ordner mit leer/unter" "$w/d/ordner mit leer/x"; cd "$w/d"
echo geheim > "datei 'mit' Leer & <zeichen>.txt"; echo a > "ordner mit leer/unter/a.txt"
ln -s "datei 'mit' Leer & <zeichen>.txt" link; echo bleibt > bleibt.txt; echo auch > abbruch.txt

fehler=0; pruef() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fehler=1; fi; }
KD_ANTWORT=nein "$hier/sicher-loeschen" abbruch.txt
pruef "Abbruch lässt Datei stehen" '[ -e abbruch.txt ]'
"$hier/sicher-loeschen" "datei 'mit' Leer & <zeichen>.txt" "ordner mit leer" link
pruef "Datei mit Sonderzeichen weg" '[ ! -e "datei '"'"'mit'"'"' Leer & <zeichen>.txt" ]'
pruef "Ordner samt Inhalt weg" '[ ! -e "ordner mit leer" ]'
pruef "Link weg" '[ ! -L link ]'
pruef "Unbeteiligte Datei bleibt" '[ -e bleibt.txt ]'
pruef "Erfolgsmeldung" 'grep -q "Fertig: 3" "$KD_LOG"'
"$hier/sicher-loeschen" fehlt.txt; pruef "Fehlende Datei meldet Fehler" '[ $? -eq 1 ] || grep -q -- --error "$KD_LOG"'
# Schreibgeschützte Dateien (chmod 444, z. B. Download-PDF oder .git-Objekte) müssen auch weg
mkdir -p "$w/d/repo/.git/objects/ab"; echo x > "$w/d/repo/.git/objects/ab/cdef"; chmod 444 "$w/d/repo/.git/objects/ab/cdef"; echo y > "$w/d/repo/normal.txt"
echo z > "$w/d/nur-lesen.pdf"; chmod 444 "$w/d/nur-lesen.pdf"; : > "$KD_LOG"
"$hier/sicher-loeschen" "$w/d/nur-lesen.pdf" "$w/d/repo" 2>/dev/null
pruef "Schreibgeschützte Datei weg" '[ ! -e "$w/d/nur-lesen.pdf" ]'
pruef "Ordner mit schreibgeschützten Dateien ganz weg" '[ ! -e "$w/d/repo" ]'
pruef "Dabei keine Fehlermeldung, sondern Erfolg" '! grep -q -- --error "$KD_LOG" && grep -q "Fertig: 2" "$KD_LOG"'
# Schlägt das Löschen wirklich fehl, nennt der Dialog die echte Ursache von shred
mkdir -p "$w/d/gesperrt"; echo q > "$w/d/gesperrt/f"; chmod 555 "$w/d/gesperrt"; : > "$KD_LOG"
"$hier/sicher-loeschen" "$w/d/gesperrt/f" 2>/dev/null; rc=$?
pruef "Unlöschbares: Exit 1 und Fehlerdialog mit echter Ursache" '[ $rc -eq 1 ] && grep -- --error "$KD_LOG" | grep -q "gesperrt/f"'
chmod 755 "$w/d/gesperrt"
# Schutz: "/", Systemordner, das Home-Verzeichnis und dessen Eltern werden nie gelöscht.
# Gefahrenfälle laufen nur mit Attrappen für shred/find/rm/xargs (sie protokollieren nur) und einem falschen Home im Temp-Ordner.
mkdir -p "$w/stubs" "$w/home/Dokumente"
for t in shred find rm xargs; do printf '#!/usr/bin/env bash\necho "%s $*" >> "$AUFRUFE"\n' "$t" > "$w/stubs/$t"; chmod +x "$w/stubs/$t"; done
echo ok > "$w/d/darf-bleiben.txt"; export AUFRUFE="$w/aufrufe"
geschuetzt_test() { # Name, Argumente...; Home ist falsch, Werkzeuge sind Attrappen
  local name=$1; shift; : > "$AUFRUFE"; : > "$KD_LOG"
  HOME="$w/home" PATH="$w/stubs:$PATH" "$hier/sicher-loeschen" "$@" 2>/dev/null; rc=$?
  pruef "Schutz: $name" '[ $rc -eq 1 ] && [ ! -s "$AUFRUFE" ] && grep -q -- --error "$KD_LOG" && ! grep -q warningcontinuecancel "$KD_LOG"'
}
geschuetzt_test "Wurzelverzeichnis wird abgelehnt" /
geschuetzt_test "/usr (Systemordner) wird abgelehnt" /usr
geschuetzt_test "Home-Verzeichnis wird abgelehnt" "$w/home"
geschuetzt_test "Eltern des Home-Verzeichnisses werden abgelehnt" "$w"
geschuetzt_test "Schutz greift auch mit einer erlaubten Datei dabei (alles oder nichts)" "$w/d/darf-bleiben.txt" /usr
pruef "Schutz: erlaubte Datei blieb dabei unberührt" '[ -e "$w/d/darf-bleiben.txt" ]'
# Erlaubtes geht weiter: Datei im Home, und ein Link auf das Home (es fällt nur der Link weg)
echo x > "$w/home/Dokumente/weg.txt"; ln -s "$w/home" "$w/d/heimlink"; : > "$KD_LOG"
HOME="$w/home" "$hier/sicher-loeschen" "$w/home/Dokumente/weg.txt" "$w/d/heimlink" 2>/dev/null
pruef "Datei im Home-Verzeichnis wird gelöscht" '[ ! -e "$w/home/Dokumente/weg.txt" ]'
pruef "Link auf das Home: nur der Link fällt weg" '[ ! -L "$w/d/heimlink" ] && [ -d "$w/home/Dokumente" ]'
# Namen mit „-“ am Anfang (relativer Aufruf): find hielte sie sonst für eine Option, Ordner blieben stehen
mkdir -p -- "$w/d/-ordner"; echo x > "$w/d/-ordner/f.txt"; echo y > "$w/d/-datei.txt"; : > "$KD_LOG"
( cd "$w/d" && "$hier/sicher-loeschen" -ordner -datei.txt 2>/dev/null ); rc=$?
pruef "Name mit führendem „-“: Ordner und Datei sind weg" '[ ! -e "$w/d/-ordner" ] && [ ! -e "$w/d/-datei.txt" ]'
pruef "Name mit führendem „-“: Erfolg ohne Fehlerdialog" '[ $rc -eq 0 ] && ! grep -q -- --error "$KD_LOG" && grep -q "Fertig: 2" "$KD_LOG"'
# Harte Links: shred überschreibt die Daten überall, aber nur ein Name fällt weg. Der Dialog sagt das vorher.
echo geheim > "$w/d/hl1"; ln "$w/d/hl1" "$w/d/hl2"; echo einzeln > "$w/d/ohne-hl"; : > "$KD_LOG"
"$hier/sicher-loeschen" "$w/d/ohne-hl" 2>/dev/null
pruef "Datei ohne weitere Namen: keine Hardlink-Warnung" '! grep -q "weitere Namen" "$KD_LOG"'
: > "$KD_LOG"; "$hier/sicher-loeschen" "$w/d/hl1" 2>/dev/null
pruef "Hardlink: Dialog warnt vor den weiteren Namen" 'grep -q "weitere Namen" "$KD_LOG"'
pruef "Hardlink: der andere Name bleibt als leere Datei zurück, die Daten sind weg" '[ ! -e "$w/d/hl1" ] && [ -e "$w/d/hl2" ] && [ ! -s "$w/d/hl2" ]'
# install.sh: fehlt PIL, bricht es vor dem ersten Kopieren ab (nichts liegt halb installiert herum)
mkdir -p "$w/pil-stub" "$w/inst"; printf '#!/usr/bin/env bash\nexit 1\n' > "$w/pil-stub/python3"; chmod +x "$w/pil-stub/python3"
meldung=$(HOME="$w/inst" PATH="$w/pil-stub:$PATH" "$hier/install.sh" 2>&1); rc=$?
pruef "install.sh ohne PIL: bricht ab, nennt Pillow, installiert nichts" '[ $rc -ne 0 ] && [ ! -e "$w/inst/.local" ] && grep -qi pillow <<<"$meldung"'
exit $fehler
