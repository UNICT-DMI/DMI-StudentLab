#!/usr/bin/env bash
# StudentLab · cambia il set di icone dell'app
#
# Uso (da qualsiasi cartella):
#   bash fe/tool/cambia_icona.sh                 elenca i set disponibili e quello in uso
#   bash fe/tool/cambia_icona.sh rosso           usa assets/icons/setRed
#   bash fe/tool/cambia_icona.sh blu|verde|default
#   bash fe/tool/cambia_icona.sh rosso --senza-build   copia solo i file, senza ricompilare
#
# Flusso:
#   1. controlla il set: PNG veri, quadrati, almeno 512 px;
#   2. se i file in uso non sono uguali a nessun set, ne fa una copia in
#      assets/icons/copie/AAAAMMGG-hhmmss/ (così non perdi un'icona modificata a mano);
#   3. copia i file del set sopra quelli in uso in assets/icons/;
#   4. dart run flutter_launcher_icons → icone di Android, iOS, web, Windows, macOS;
#   5. flutter build linux --release e reinstalla l'app in ~/.local/share/studentlab,
#      con l'icona a nome nuovo (così il desktop non mostra quella vecchia in cache);
#   6. scrive il set in uso in assets/icons/IN_USO.txt.
#   (v40) favicon.png, che l'app usa come logo, viene ridotta a 512 px:
#   l'originale nel set resta intatto.
set -euo pipefail

FE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ICONS="$FE/assets/icons"
[[ -f "$FE/pubspec.yaml" && -d "$ICONS" ]] || { echo "ERRORE: non trovo fe/assets/icons." >&2; exit 1; }

# File che ogni set deve avere e file facoltativi
REQUIRED=(app_icon.png app_icon_foreground.png favicon.png)
OPTIONAL=(studentlab_material_source.png icon.png app_icon1.png)

png_size() {  # stampa "larghezza altezza" leggendo l'intestazione PNG, oppure niente
  python3 - "$1" <<'PY'
import struct, sys
with open(sys.argv[1], 'rb') as f:
    h = f.read(24)
if len(h) == 24 and h[:8] == b'\x89PNG\r\n\x1a\n' and h[12:16] == b'IHDR':
    print(*struct.unpack('>II', h[16:24]))
PY
}

set_dir() {
  case "${1,,}" in
    rosso|red)     echo "$ICONS/setRed" ;;
    blu|blue)      echo "$ICONS/setBlu" ;;
    verde|green)   echo "$ICONS/setGreen" ;;
    default|predefinito) echo "$ICONS/setDefault" ;;
    set*)          echo "$ICONS/$1" ;;
    *)             echo "$ICONS/set$1" ;;
  esac
}

# Riduce un PNG a 512 px (ImageMagick o Python Pillow); senza strumenti lo lascia com'è.
shrink_512() {
  local f="$1" tmp
  tmp="$(mktemp --suffix=.png)"
  if command -v magick >/dev/null 2>&1; then magick "$f" -resize '512x512>' "$tmp"
  elif command -v convert >/dev/null 2>&1; then convert "$f" -resize '512x512>' "$tmp"
  elif python3 -c 'import PIL' 2>/dev/null; then
    python3 - "$f" "$tmp" <<'PY'
import sys
from PIL import Image
im = Image.open(sys.argv[1])
im.thumbnail((512, 512), Image.LANCZOS)
im.save(sys.argv[2], optimize=True)
PY
  else
    rm -f "$tmp"; echo "  (favicon non ridotta: installa imagemagick per farlo)"; return 0
  fi
  [[ -s "$tmp" ]] && mv "$tmp" "$f" || rm -f "$tmp"
}

same_as() {  # i file in uso vengono dal set $1? (favicon è ridotta: si confronta app_icon)
  local d="$1" f
  for f in app_icon.png app_icon_foreground.png; do cmp -s "$ICONS/$f" "$d/$f" || return 1; done
}

if [[ $# -eq 0 ]]; then
  echo "Set disponibili in assets/icons:"
  for d in "$ICONS"/set*/; do
    [[ -d "$d" ]] || continue
    name="$(basename "$d")"
    mark=""; same_as "$d" && mark="  ← in uso"
    echo "  $name$mark"
  done
  [[ -f "$ICONS/IN_USO.txt" ]] && echo "Ultimo cambio: $(cat "$ICONS/IN_USO.txt")"
  exit 0
fi

SET="$(set_dir "$1")"
BUILD=1; [[ "${2:-}" == "--senza-build" ]] && BUILD=0
[[ -d "$SET" ]] || { echo "ERRORE: non esiste $(basename "$SET") in assets/icons." >&2; exit 1; }

# 1. controllo del set
for f in "${REQUIRED[@]}"; do
  [[ -f "$SET/$f" ]] || { echo "ERRORE: in $(basename "$SET") manca $f." >&2; exit 1; }
  read -r w h <<<"$(png_size "$SET/$f")" || true
  [[ -n "${w:-}" ]] || { echo "ERRORE: $(basename "$SET")/$f non è un PNG valido." >&2; exit 1; }
  [[ "$w" == "$h" ]] || { echo "ERRORE: $(basename "$SET")/$f non è quadrata (${w}×${h})." >&2; exit 1; }
  (( w >= 512 )) || { echo "ERRORE: $(basename "$SET")/$f è troppo piccola (${w} px, minimo 512)." >&2; exit 1; }
done
echo "Set $(basename "$SET"): controllato"

# 2. copia di sicurezza se l'icona in uso non è uguale a nessun set
known=0
for d in "$ICONS"/set*/; do same_as "$d" && { known=1; break; }; done
if (( known == 0 )) && [[ -f "$ICONS/app_icon.png" ]]; then
  COPY="$ICONS/copie/$(date +%Y%m%d-%H%M%S)"
  mkdir -p "$COPY"
  for f in "${REQUIRED[@]}" "${OPTIONAL[@]}"; do [[ -f "$ICONS/$f" ]] && cp -p "$ICONS/$f" "$COPY/"; done
  echo "Le icone in uso non erano in nessun set: copia in assets/icons/copie/$(basename "$COPY")"
fi

# 3. copia del set
for f in "${REQUIRED[@]}" "${OPTIONAL[@]}"; do
  [[ -f "$SET/$f" ]] && cp "$SET/$f" "$ICONS/$f"
done
shrink_512 "$ICONS/favicon.png"
echo "$(basename "$SET") · $(date '+%d/%m/%Y %H:%M')" > "$ICONS/IN_USO.txt"
echo "File copiati in assets/icons"

if (( BUILD == 0 )); then
  echo "Fatto (senza ricompilare). Per vederla: rilancia senza --senza-build."
  exit 0
fi

cd "$FE"
# 4. icone delle altre piattaforme
MANIFEST="$FE/android/app/src/main/AndroidManifest.xml"
SAVED="$(mktemp)"; [[ -f "$MANIFEST" ]] && cp "$MANIFEST" "$SAVED"
dart run flutter_launcher_icons
# flutter_launcher_icons cambia anche le icone dei temi (activity-alias): le rimetto
[[ -s "$SAVED" ]] && cat "$SAVED" > "$MANIFEST"; rm -f "$SAVED"

# 5. app Linux e collegamenti
flutter build linux --release
APP="$HOME/.local/share/studentlab"
BUNDLE="$FE/build/linux/x64/release/bundle"
EXE="$(find "$BUNDLE" -maxdepth 1 -type f -executable | head -1)"
[[ -n "$EXE" ]] || { echo "ERRORE: non trovo l'eseguibile in $BUNDLE." >&2; exit 1; }
rm -rf -- "$APP"
cp -r "$BUNDLE" "$APP"
ICON="studentlab-$(date +%Y%m%d%H%M%S).png"
cp "$ICONS/app_icon.png" "$APP/$ICON"
mkdir -p "$HOME/.local/share/applications"
DESKTOP_FILE="$HOME/.local/share/applications/net.studentlab.app.desktop"
cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Type=Application
Name=StudentLab
Comment=Dispense, quiz e piani di studio
Exec="$APP/$(basename "$EXE")"
Icon=$APP/$ICON
Terminal=false
Categories=Education;
StartupWMClass=net.studentlab.app
EOF
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
DESK="$(xdg-user-dir DESKTOP 2>/dev/null || true)"
if [[ -n "$DESK" && -d "$DESK" && "$DESK" != "$HOME" ]]; then
  cp "$DESKTOP_FILE" "$DESK/"
  chmod +x "$DESK/net.studentlab.app.desktop"
  gio set "$DESK/net.studentlab.app.desktop" metadata::trusted true 2>/dev/null || true
fi
echo "Fatto: StudentLab usa il set $(basename "$SET"). Se il dock mostra ancora quella vecchia, toglila dai preferiti e rimettila."
