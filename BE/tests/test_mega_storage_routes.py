"""HTTP contracts with substituted auth/DB dependencies, without production connections."""
import importlib.util
from pathlib import Path
import sys
from types import ModuleType, SimpleNamespace
import unittest
from unittest.mock import patch
from fastapi import FastAPI, Header, HTTPException
from fastapi.testclient import TestClient
from pydantic import BaseModel

class MegaRouteTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.calls = []
        class User(BaseModel): id: int
        def auth(authorization: str | None = Header(default=None)):
            if authorization not in {'Bearer admin', 'Bearer creator'}:
                raise HTTPException(403, 'Serve un account admin.')
            return User(id=7)
        def get_db(): return None
        async def worker(path, **kwargs):
            cls.calls.append((path, kwargs))
            if path == '/jobs': return {'id': 'job-1'}
            return {'configured': False}
        def module(**attrs):
            m = ModuleType('stub'); m.__dict__.update(attrs); return m
        modules = {
            'core.config': module(settings=SimpleNamespace(drive_folder_id='correct-root')),
            'core.database': module(get_db=get_db),
            'core.security': module(get_admin_user=auth),
            'models.user': module(User=User),
            'models.public_material': module(PublicMaterial=type('PublicMaterial', (), {})),
            'services.mega_storage': module(worker=worker),
            'services.material_catalog_draft': module(_validate=lambda *a, **k: None, stage_drive_import=None),
        }
        for name in ('core','models','services'):
            modules[name] = module(); modules[name].__path__ = []
        modules['services'].mega_storage = modules['services.mega_storage']
        cls.context = patch.dict(sys.modules, modules); cls.context.start()
        spec = importlib.util.spec_from_file_location('mega_routes_under_test',
            Path(__file__).resolve().parents[1] / 'routes/mega_storage.py')
        route = importlib.util.module_from_spec(spec); spec.loader.exec_module(route)
        app=FastAPI(); app.include_router(route.router); cls.client=TestClient(app)
    @classmethod
    def tearDownClass(cls): cls.client.close(); cls.context.stop()
    def test_all_operations_require_admin(self):
        for method, path in [('get','/mega/status'),('get','/mega/tree'),('post','/mega/connect'),
                ('post','/mega/copy-drive'),('post','/catalog/mega-import'),('get','/mega/jobs'),
                ('post','/mega/jobs/id/stage')]:
            r=getattr(self.client,method)('/admin/material-storage'+path)
            self.assertEqual(r.status_code,403,(method,path,r.text))
    def test_copy_uses_authenticated_actor_and_configured_root(self):
        r=self.client.post('/admin/material-storage/mega/copy-drive',headers={'Authorization':'Bearer admin'},
            json={'file_id':'node','path_segments':['Folder'],'actor_id':999,'expected_drive_root':'wrong'})
        self.assertEqual(r.status_code,202,r.text)
        data=self.calls[-1][1]['data']
        self.assertEqual(data['actor_id'],7); self.assertEqual(data['expected_drive_root'],'correct-root')
    def test_import_returns_queue_and_preserves_catalog_choice(self):
        r=self.client.post('/admin/material-storage/catalog/mega-import',headers={'Authorization':'Bearer creator'},
            json={'file_id':'node','subject_id':12,'audience_type':'course','path_segments':['Topic']})
        self.assertEqual(r.status_code,202,r.text); self.assertTrue(r.json()['queued'])
        self.assertEqual(self.calls[-1][1]['data']['import_options']['subject_id'],12)
        self.assertEqual(self.calls[-1][1]['data']['import_options']['path_segments'],['Topic'])
    def test_job_list_is_scoped_to_authenticated_actor(self):
        self.client.get('/admin/material-storage/mega/jobs?actor_id=999',headers={'Authorization':'Bearer admin'})
        self.assertEqual(self.calls[-1][1]['params']['actor_id'],7)

if __name__ == '__main__': unittest.main()
