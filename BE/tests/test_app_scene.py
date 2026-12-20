"""Scena sullo sfondo: valori di partenza e valori salvati."""
from types import SimpleNamespace

from routes import app_scene


def test_defaults_when_columns_missing(monkeypatch):
    monkeypatch.setattr(app_scene, 'get_app_config', lambda db: SimpleNamespace())
    assert app_scene._read(None) == {'light': 15, 'dark': 3, 'max': 60}


def test_reads_saved_values(monkeypatch):
    cfg = SimpleNamespace(scene_opacity_light=20, scene_opacity_dark=0)
    monkeypatch.setattr(app_scene, 'get_app_config', lambda db: cfg)
    assert app_scene._read(None)['light'] == 20 and app_scene._read(None)['dark'] == 0
