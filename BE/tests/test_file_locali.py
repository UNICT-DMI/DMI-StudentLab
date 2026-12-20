"""Storage online spento: domande ed esercizi solo dai file del repository."""
from types import SimpleNamespace

import pytest

from services import question_json_storage as storage


def test_blob_storage_off_reads_local_only(monkeypatch, tmp_path):
    monkeypatch.setattr(storage, 'settings', SimpleNamespace(is_vercel=True, blob_read_write_token='x'))
    assert storage.BLOB_STORAGE is False
    assert storage.read_question_json(tmp_path / 'dmi' / 'l-31' / 'question' / 'x.json') is None
    with pytest.raises(ValueError):
        storage.write_question_json(tmp_path / 'dmi' / 'l-31' / 'question' / 'x.json', [])


def test_blob_storage_off_locally_writes_files(monkeypatch, tmp_path):
    monkeypatch.setattr(storage, 'settings', SimpleNamespace(is_vercel=False, blob_read_write_token=None))
    assert storage.write_question_json(tmp_path / 'x.json', []) is False      # in locale scrive il servizio sul file
