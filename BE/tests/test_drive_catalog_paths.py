"""Drive placement checks use fake API responses and never touch user files."""
import asyncio
from types import SimpleNamespace

import pytest
from fastapi import HTTPException

from services import drive_material_catalog as catalog


class FakeResponse:
    def __init__(self, payload):
        self.payload = payload
    def raise_for_status(self):
        return None
    def json(self):
        return self.payload


class FakeDrive:
    def __init__(self):
        self.children = {
            'root123456': [dict(id='folder1234', name='DMI', mimeType=catalog.FOLDER_MIME)],
            'folder1234': [dict(id='file123456', name='appunti.pdf',
                mimeType='application/pdf', size='91', modifiedTime='2026-09-24T12:00:00Z',
                appProperties={'sha256': 'a' * 64})],
        }
        self.created = []
    async def get(self, url, headers, params):
        parent = params['q'].split("'")[1]
        return FakeResponse({'files': self.children.get(parent, [])})
    async def post(self, url, headers, params, json):
        self.created.append(json)
        folder_id = f"created{len(self.created):04d}"
        self.children.setdefault(json['parents'][0], []).append(dict(
            id=folder_id, name=json['name'], mimeType=catalog.FOLDER_MIME))
        return FakeResponse({'id': folder_id})


def test_duplicate_found_in_other_folder_without_creating_anything(monkeypatch):
    monkeypatch.setattr(catalog.settings, 'drive_folder_id', 'root123456')
    material = SimpleNamespace(original_name='nuovo.pdf', size=91,
        mime_type='application/pdf', file_hash='a' * 64)
    drive = FakeDrive()
    result = asyncio.run(catalog.preview(drive, {}, material, ['DMI', 'Nuovo corso']))
    assert result['missing_folders'] == ['Nuovo corso']
    assert result['conflicts'][0]['reason'] == 'same_content'
    assert result['conflicts'][0]['path'] == 'DMI/appunti.pdf'
    assert drive.created == []


def test_missing_path_is_created_without_replacing_existing_folder(monkeypatch):
    monkeypatch.setattr(catalog.settings, 'drive_folder_id', 'root123456')
    drive = FakeDrive()
    final_folder = asyncio.run(catalog.ensure_path(drive, {}, ['DMI', 'Nuovo corso']))
    assert final_folder == 'created0001'
    assert drive.created == [{'name': 'Nuovo corso',
        'mimeType': catalog.FOLDER_MIME, 'parents': ['folder1234']}]
    with pytest.raises(HTTPException):
        catalog.clean_path(['..'])
