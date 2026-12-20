"""Percorsi della struttura ad albero: funzioni pure, senza database."""
import importlib
import sys
import types

import pytest


@pytest.fixture()
def tree_module(monkeypatch):
    # services.catalog_tree importa modelli e servizi che non servono per le funzioni pure
    for name in ('models.material_catalog_draft', 'models.public_material', 'models.subject',
                 'services.admin_material_storage'):
        fake = types.ModuleType(name)
        for attr in ('MaterialCatalogFolder', 'PublicMaterial', 'Subject', 'record_storage_event'):
            setattr(fake, attr, object)
        monkeypatch.setitem(sys.modules, name, fake)
    monkeypatch.delitem(sys.modules, 'services.catalog_tree', raising=False)
    return importlib.import_module('services.catalog_tree')


def test_rename_changes_only_the_folder_name(tree_module):
    t = tree_module
    assert t.renamed(['Lezioni', 'Vecchie', 'a.pdf'], ['Lezioni', 'Vecchie'], 'Nuove') == ['Lezioni', 'Nuove', 'a.pdf']
    assert t.renamed(['Lezioni'], ['Lezioni'], 'Teoria') == ['Teoria']


def test_move_keeps_the_folder_name(tree_module):
    t = tree_module
    assert t.moved(['A', 'B', 'x'], ['A', 'B'], ['C']) == ['C', 'B', 'x']
    assert t.moved(['A', 'B'], ['A', 'B'], []) == ['B']


def test_under_and_clean(tree_module):
    t = tree_module
    assert t.under(['A', 'B'], ['A']) and not t.under(['AB'], ['A']) and t.under(['A'], [])
    assert t.clean_path([' Esami '], allow_empty=False) == ['Esami']
    for bad in (['a/b'], ['..'], [''], ['x' * 81], ['a'] * 9):
        with pytest.raises(ValueError):
            t.clean_path(bad)
    with pytest.raises(ValueError):
        t.clean_path([])
    assert t.clean_path([], allow_empty=True) == []
