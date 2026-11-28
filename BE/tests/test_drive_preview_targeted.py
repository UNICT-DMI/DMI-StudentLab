"""A preview should inspect a selected branch without traversing the entire Drive."""
import asyncio
from types import SimpleNamespace

from services import drive_material_catalog as catalog


def test_drive_preview_checks_only_selected_branch_and_global_matches(monkeypatch):
    monkeypatch.setattr(catalog, 'settings', SimpleNamespace(drive_folder_id='rootfolder123'))
    inspected = []

    async def children(client, headers, folder):
        inspected.append(folder)
        if folder == 'rootfolder123':
            yield {'id': 'existing123', 'name': 'Corso', 'mimeType': catalog.FOLDER_MIME}
        elif folder == 'existing123':
            yield {'id': 'slidesfile123', 'name': 'slide.pdf', 'mimeType': 'application/pdf',
                   'size': '10', 'appProperties': {}, 'modifiedTime': '2026-09-01'}

    async def related(client, headers, material, path):
        assert path == ['Corso', 'Nuova cartella']
        return [{'id': 'otherfile123', 'name': 'slide.pdf', 'path': 'Altra cartella/slide.pdf',
                 'same_folder': False, 'reason': 'same_name'}]

    async def forbid_scan(*args, **kwargs):
        raise AssertionError('The preview must not scan the full tree')

    monkeypatch.setattr(catalog, '_children', children)
    monkeypatch.setattr(catalog, '_related_files', related)
    monkeypatch.setattr(catalog, 'scan_tree', forbid_scan)
    file = SimpleNamespace(original_name='slide.pdf', file_hash='a' * 64, size=10,
                           mime_type='application/pdf')
    result = asyncio.run(catalog.preview(None, {}, file, ['Corso', 'Nuova cartella']))
    assert result['existing_path'] == ['Corso']
    assert result['missing_folders'] == ['Nuova cartella']
    assert len(result['conflicts']) == 1
    assert inspected == ['rootfolder123', 'existing123']
