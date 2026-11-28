"""Gateway contracts tested with a fake worker: no MEGA/Drive credentials required."""
import asyncio
import importlib.util
import os
from pathlib import Path
import unittest
from unittest.mock import patch
import httpx
from fastapi import HTTPException

spec = importlib.util.spec_from_file_location('mega_gateway_under_test',
    Path(__file__).resolve().parents[1] / 'services/mega_storage.py')
gateway = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gateway)

class MegaGatewayTests(unittest.TestCase):
    def test_configuration_requires_https_and_secret(self):
        for url in ('http://example.com', 'https://user:pass@example.com', 'https://example.com?secret=x'):
            with patch.dict(os.environ, {'STUDENTLAB_MEGA_WORKER_URL': url,
                    'STUDENTLAB_MEGA_WORKER_TOKEN': 's' * 48}):
                with self.assertRaises(HTTPException): gateway.worker_config()
        with patch.dict(os.environ, {'STUDENTLAB_MEGA_WORKER_URL': 'https://worker.example.com',
                'STUDENTLAB_MEGA_WORKER_TOKEN': 's' * 48}):
            self.assertEqual(gateway.worker_config()[0], 'https://worker.example.com')

    def test_private_worker_auth_and_http_error_mapping(self):
        real_client = httpx.AsyncClient
        captured = []
        def handler(request):
            captured.append(request)
            return httpx.Response(409, json={'detail': 'File omonimo già presente.'})
        def client(**kwargs):
            return real_client(transport=httpx.MockTransport(handler), **kwargs)
        with patch.dict(os.environ, {'STUDENTLAB_MEGA_WORKER_URL': 'https://worker.example.com',
                'STUDENTLAB_MEGA_WORKER_TOKEN': 's' * 48}), patch.object(gateway.httpx, 'AsyncClient', client):
            with self.assertRaises(HTTPException) as error:
                asyncio.run(gateway.worker('/jobs', method='POST', data={'actor_id': 7}))
        self.assertEqual(error.exception.status_code, 409)
        self.assertEqual(captured[0].headers['authorization'], 'Bearer ' + 's' * 48)
        self.assertIn(b'"actor_id":7', captured[0].content)

    def test_preview_size_limit(self):
        real_client = httpx.AsyncClient
        def client(**kwargs):
            return real_client(transport=httpx.MockTransport(lambda r: httpx.Response(
                200, content=b'x' * (20 * 1024 * 1024 + 1))), **kwargs)
        with patch.dict(os.environ, {'STUDENTLAB_MEGA_WORKER_URL': 'https://worker.example.com',
                'STUDENTLAB_MEGA_WORKER_TOKEN': 's' * 48}), patch.object(gateway.httpx, 'AsyncClient', client):
            with self.assertRaises(HTTPException) as error:
                asyncio.run(gateway.preview_bytes('file'))
        self.assertEqual(error.exception.status_code, 413)

if __name__ == '__main__': unittest.main()
