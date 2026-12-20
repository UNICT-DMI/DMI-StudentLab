"""Ruoli e permessi: il creator può tutto, l'admin solo le aree concesse, gli indirizzi non mappati restano
del creator. L'ultimo test controlla che ogni rotta protetta da get_admin_user abbia un'area: se aggiungi una
rotta admin, mettila in services/admin_permissions.PATH_AREAS (o in CREATOR_ONLY qui sotto)."""
import ast
import glob
import os
import re
from types import SimpleNamespace

from services import admin_permissions as perms

CREATOR_ONLY = {'/admin/permissions', '/admin/permissions/{user_id}', '/admin/permissions/{user_id}/revoke'}


def user(role, areas=''):
    return SimpleNamespace(role=role, admin_permissions=areas, is_active=True)


def test_creator_can_everything():
    assert perms.staff_can(user('creator'), 'utenti')
    assert perms.check_request(user('creator'), '/admin/qualunque/cosa') is None


def test_admin_only_granted_areas():
    admin = user('admin', 'utenti,moderazione')
    assert perms.staff_can(admin, 'utenti') and perms.staff_can(admin, 'moderazione')
    assert not perms.staff_can(admin, 'materiale')
    assert perms.check_request(admin, '/admin/users/{user_id}/active_status') is None
    assert perms.check_request(admin, '/admin/user-reports/{report_id}') is None
    assert 'Materiale' in perms.check_request(admin, '/admin/material-storage/files')


def test_admin_without_areas_only_enters_panel():
    admin = user('admin', '')
    assert perms.check_request(admin, '/admin/access') is None
    assert perms.check_request(admin, '/admin/permissions/me') is None
    assert perms.check_request(admin, '/admin/users') is not None


def test_unmapped_paths_are_creator_only():
    assert perms.check_request(user('admin', ','.join(perms.AREAS)), '/admin/permissions') == \
        'Questa sezione è riservata al creator.'
    assert perms.check_request(user('admin', ','.join(perms.AREAS)), '/admin/nuova-sezione') is not None


def test_prefix_must_match_whole_segment():
    assert perms.area_for_path('/admin/users') == 'utenti'
    assert perms.area_for_path('/admin/usersx') is not perms.area_for_path('/admin/users')


def test_others_never():
    assert not perms.staff_can(user('teacher', 'utenti'), 'utenti')
    assert not perms.staff_can(user('student'), 'utenti')
    assert not perms.staff_can(None, 'utenti')
    inactive = user('admin', 'utenti')
    inactive.is_active = False
    assert not perms.staff_can(inactive, 'utenti')


def test_unknown_areas_are_ignored():
    assert perms.areas_of(user('admin', 'utenti, nonesiste ,app')) == {'utenti', 'app'}
    assert perms.encode(['app', 'utenti', 'boh', 'app']) == 'app,utenti'


def _admin_paths():
    base = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    found = []
    for f in glob.glob(os.path.join(base, 'routes', '*.py')) + [os.path.join(base, 'main.py')]:
        src = open(f, encoding='utf-8').read()
        if 'get_admin_user' not in src:
            continue
        m = re.search(r"APIRouter\(([^)]*)\)", src)
        prefix = ''
        if m:
            mm = re.search(r"prefix\s*=\s*['\"]([^'\"]*)", m.group(1))
            prefix = mm.group(1) if mm else ''
        for node in ast.walk(ast.parse(src)):
            if not isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
                continue
            if not any(isinstance(n, ast.Name) and n.id == 'get_admin_user' for n in ast.walk(node.args)):
                continue
            for d in node.decorator_list:
                if (isinstance(d, ast.Call) and isinstance(d.func, ast.Attribute)
                        and d.func.attr in ('get', 'post', 'put', 'patch', 'delete')
                        and d.args and isinstance(d.args[0], ast.Constant)):
                    found.append(prefix + d.args[0].value)
    return found


def test_every_admin_route_has_an_area():
    paths = _admin_paths()
    assert paths, 'nessuna rotta admin trovata'
    missing = sorted({p for p in paths if p not in CREATOR_ONLY
                      and perms.area_for_path(p) is perms.area_for_path('/zz-non-mappato')})
    assert not missing, 'Rotte admin senza area: ' + ', '.join(missing)
