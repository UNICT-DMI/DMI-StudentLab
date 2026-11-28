#!/usr/bin/env bash
# StudentLab · installazione Linux per l'utente corrente, con icona
#
# Uso:
#   bash install_linux.sh               cerca l'app compilata (vedi sotto)
#   bash install_linux.sh <bundle>      usa la cartella indicata
#   bash install_linux.sh --rimuovi     toglie app e icone (i dati restano)
#
# Dove cerca l'app compilata:
#   1. ./bundle accanto a questo script (archivio scaricato da studentlab.net/download);
#   2. fe/build/linux/x64/release/bundle (dopo `flutter build linux --release`).
#
# Cosa fa:
#   - copia l'app in ~/.local/share/studentlab/ (nessun sudo);
#   - crea ~/.local/share/applications/net.studentlab.app.desktop, così
#     StudentLab compare nel menu applicazioni con la sua icona;
#   - se esiste la cartella Scrivania/Desktop, ci mette anche l'icona;
#   - controlla le librerie di sistema che l'app usa.
set -euo pipefail

APP_ID="net.studentlab.app"
BIN=""   # nome dell'eseguibile: lo trova da solo (StudentLab, studentlab o fe)
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
DEST="$DATA_HOME/studentlab"
APPS="$DATA_HOME/applications"
DESKTOP_FILE="$APPS/$APP_ID.desktop"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

desktop_dir() {
  local d=""
  command -v xdg-user-dir >/dev/null 2>&1 && d="$(xdg-user-dir DESKTOP 2>/dev/null || true)"
  [[ -n "$d" && "$d" != "$HOME" && -d "$d" ]] && echo "$d"
}

if [[ "${1:-}" == "--rimuovi" ]]; then
  rm -rf -- "$DEST"
  rm -f -- "$DESKTOP_FILE"
  if d="$(desktop_dir)"; then rm -f -- "$d/$APP_ID.desktop"; fi
  command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APPS" || true
  echo "StudentLab rimossa. I dati dell'app restano in $DATA_HOME/$APP_ID (cancellali a mano se vuoi)."
  exit 0
fi

# 1. Trova l'app compilata
find_bin() { local n; for n in StudentLab studentlab fe; do [[ -f "$1/$n" && -f "$1/lib/libapp.so" ]] && { echo "$n"; return 0; }; done; return 1; }
BUNDLE="${1:-}"
if [[ -z "$BUNDLE" ]]; then
  for c in "$HERE/bundle" "$HERE/../../build/linux/x64/release/bundle"; do
    find_bin "$c" >/dev/null && { BUNDLE="$c"; break; }
  done
fi
[[ -n "$BUNDLE" ]] && BIN="$(find_bin "$BUNDLE" || true)"
[[ -n "$BUNDLE" && -n "$BIN" ]] || {
  echo "ERRORE: non trovo l'app compilata (cartella bundle con StudentLab e lib/libapp.so)." >&2
  echo "Prima: cd fe && flutter build linux --release" >&2
  exit 1
}
BUNDLE="$(cd "$BUNDLE" && pwd)"

# 2. Trova l'icona
ICON_SRC=""
for c in "$BUNDLE/studentlab.png" \
         "$HERE/../../assets/icons/app_icon.png" \
         "$BUNDLE/data/flutter_assets/assets/icons/favicon.png"; do
  [[ -f "$c" ]] && { ICON_SRC="$c"; break; }
done

# 3. Copia l'app (sostituisce una versione precedente; i dati stanno altrove e restano)
mkdir -p "$DATA_HOME" "$APPS"
[[ "$(cd "$BUNDLE" && pwd)" != "$DEST" ]] || { echo "ERRORE: l'app è già in $DEST." >&2; exit 1; }
rm -rf -- "$DEST"
cp -r "$BUNDLE" "$DEST"
chmod +x "$DEST/$BIN"
# copia di questo script, per togliere l'app più avanti: bash ~/.local/share/studentlab/install_linux.sh --rimuovi
cp "${BASH_SOURCE[0]}" "$DEST/install_linux.sh" 2>/dev/null || true
ICON_LINE=""
if [[ -n "$ICON_SRC" ]]; then
  cp "$ICON_SRC" "$DEST/studentlab.png"
  ICON_LINE="Icon=$DEST/studentlab.png"
else
  echo "Attenzione: icona non trovata, il menu userà quella generica."
fi

# 4. Voce nel menu applicazioni
cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Type=Application
Version=1.0
Name=StudentLab
Comment=Dispense, quiz e piani di studio
Exec="$DEST/$BIN" %u
$ICON_LINE
MimeType=x-scheme-handler/studentlab;
Terminal=false
Categories=Education;
StartupWMClass=$APP_ID
EOF
chmod 644 "$DESKTOP_FILE"
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APPS" || true
# I link studentlab://apri (pulsante «Versione web» del sito) aprono StudentLab. Il browser chiede conferma la prima volta.
command -v xdg-mime >/dev/null 2>&1 && xdg-mime default "$APP_ID.desktop" x-scheme-handler/studentlab 2>/dev/null || true

# 5. Icona sulla Scrivania, se c'è
if d="$(desktop_dir)"; then
  cp "$DESKTOP_FILE" "$d/$APP_ID.desktop"
  chmod +x "$d/$APP_ID.desktop"
  # GNOME: segna il collegamento come attendibile, così si apre col doppio clic
  command -v gio >/dev/null 2>&1 && gio set "$d/$APP_ID.desktop" metadata::trusted true 2>/dev/null || true
  echo "Icona creata sulla scrivania ($d)."
fi

# 6. Controllo librerie (solo avvisi)
have_lib() { ldconfig -p 2>/dev/null | grep -q "$1"; }
have_lib 'libsqlite3.so' || echo "Attenzione: manca SQLite. Debian/Ubuntu: sudo apt install libsqlite3-0 libsqlite3-dev"
have_lib 'libsecret-1.so' || echo "Attenzione: manca libsecret (accesso salvato). Debian/Ubuntu: sudo apt install libsecret-1-0"
command -v zenity >/dev/null 2>&1 || command -v kdialog >/dev/null 2>&1 || \
  echo "Attenzione: per scegliere i file serve zenity (GNOME) o kdialog (KDE). Debian/Ubuntu: sudo apt install zenity"

echo "StudentLab installata in $DEST. La trovi nel menu applicazioni."
echo "Per toglierla: bash $DEST/install_linux.sh --rimuovi"
