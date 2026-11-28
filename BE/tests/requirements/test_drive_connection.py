import os
import sys

from google.oauth2.credentials import Credentials
from google.auth.transport.requests import Request
from googleapiclient.discovery import build
from googleapiclient.errors import HttpError

CLIENT_ID = os.getenv("StudentLab_DRIVE_CLIENT_ID")
CLIENT_SECRET = os.getenv("StudentLab_DRIVE_CLIENT_SECRET")
REFRESH_TOKEN = os.getenv("StudentLab_DRIVE_REFRESH_TOKEN")
FOLDER_ID = os.getenv(
    "StudentLab_DRIVE_FOLDER_ID",
    "16YGvrGatUcbQixmZ5WR-Kui_XH2oH28M",
)
ACCOUNT_EMAIL = os.getenv(
    "StudentLab_DRIVE_ACCOUNT_EMAIL",
    "studentlabdmi@gmail.com",
)

missing = [
    name
    for name, value in {
        "StudentLab_DRIVE_CLIENT_ID": CLIENT_ID,
        "StudentLab_DRIVE_CLIENT_SECRET": CLIENT_SECRET,
        "StudentLab_DRIVE_REFRESH_TOKEN": REFRESH_TOKEN,
    }.items()
    if not value
]

if missing:
    print("❌ Variabili mancanti:")
    for name in missing:
        print(f"   - {name}")
    sys.exit(1)

print("=== StudentLab Google Drive Test ===")
print(f"Account configurato: {ACCOUNT_EMAIL}")
print(f"Folder ID: {FOLDER_ID}")
print()

try:
    credentials = Credentials(
        token=None,
        refresh_token=REFRESH_TOKEN,
        token_uri="https://oauth2.googleapis.com/token",
        client_id=CLIENT_ID,
        client_secret=CLIENT_SECRET,
        scopes=["https://www.googleapis.com/auth/drive"],
    )

    print("[1/4] Richiesta nuovo access token...")
    credentials.refresh(Request())
    print("✅ OAuth funzionante")
    print()

    print("[2/4] Connessione alla Google Drive API...")
    drive = build(
        "drive",
        "v3",
        credentials=credentials,
        cache_discovery=False,
    )
    print("✅ Drive API raggiungibile")
    print()

    print("[3/4] Lettura cartella StudentLab...")
    folder = drive.files().get(
        fileId=FOLDER_ID,
        fields="id,name,mimeType,driveId,parents,capabilities(canAddChildren,canEdit,canDownload)",
        supportsAllDrives=True,
    ).execute()

    print("✅ Cartella accessibile")
    print(f"   Nome: {folder.get('name')}")
    print(f"   ID: {folder.get('id')}")
    print(f"   MIME: {folder.get('mimeType')}")
    print(f"   Drive ID: {folder.get('driveId', 'My Drive / non Shared Drive')}")

    capabilities = folder.get("capabilities", {})
    print(f"   Può aggiungere file/cartelle: {capabilities.get('canAddChildren')}")
    print(f"   Può modificare: {capabilities.get('canEdit')}")
    print(f"   Può scaricare: {capabilities.get('canDownload')}")
    print()

    print("[4/4] Lettura contenuto della cartella...")
    result = drive.files().list(
        q=f"'{FOLDER_ID}' in parents and trashed = false",
        pageSize=10,
        fields="files(id,name,mimeType,size,modifiedTime)",
        supportsAllDrives=True,
        includeItemsFromAllDrives=True,
    ).execute()

    files = result.get("files", [])

    print("✅ Chiamata files.list riuscita")

    if not files:
        print("   La cartella risulta vuota oppure non contiene elementi visibili.")
    else:
        print(f"   Primi {len(files)} elementi:")
        for item in files:
            kind = (
                "CARTELLA"
                if item.get("mimeType") == "application/vnd.google-apps.folder"
                else "FILE"
            )
            size = item.get("size", "-")
            print(f"   [{kind}] {item.get('name')} | size={size} | id={item.get('id')}")

    print()
    print("========================================")
    print("✅ TEST COMPLETATO CON SUCCESSO")
    print("OAuth:             OK")
    print("Google Drive API:  OK")
    print("Accesso cartella:  OK")
    print("Lettura contenuto: OK")
    print("========================================")
    print()
    print("Nessun file è stato creato, modificato o eliminato.")

except HttpError as exc:
    print()
    print("❌ Google Drive API ha restituito un errore:")
    print(exc)

    status = getattr(exc.resp, "status", None)

    if status == 401:
        print()
        print("Possibile problema con CLIENT_ID / CLIENT_SECRET / REFRESH_TOKEN.")
    elif status == 403:
        print()
        print("Autenticazione riuscita, ma l'account potrebbe non avere i permessi necessari.")
    elif status == 404:
        print()
        print("La cartella non è visibile all'account OAuth oppure il FOLDER_ID non è corretto.")

    sys.exit(1)

except Exception as exc:
    print()
    print(f"❌ Errore inatteso: {type(exc).__name__}: {exc}")
    sys.exit(1)

