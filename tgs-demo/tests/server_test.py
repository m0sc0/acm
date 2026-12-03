"""HTTP integration against an isolated server with environment identity."""
import json
import os
from pathlib import Path
import subprocess
import sys
import time
import unittest
import urllib.request
import urllib.error
ROOT=Path(__file__).resolve().parents[1]
class ServerTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.base='http://127.0.0.1:18081'
        cls.process=subprocess.Popen([sys.executable,str(ROOT/'server.py')],env={**os.environ,'PORT':'18081','POD_NAME':'tgs-test-pod','APP_VERSION':'v2-demo'},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        for _ in range(50):
            try:
                urllib.request.urlopen(cls.base+'/readyz',timeout=1).close()
                break
            except (OSError,urllib.error.URLError): time.sleep(.05)
        else:
            cls.process.terminate()
            raise RuntimeError('Server failed to start')
    @classmethod
    def tearDownClass(cls):
        cls.process.terminate()
        cls.process.wait(timeout=5)
    def test_real_identity_and_no_cache(self):
        with urllib.request.urlopen(self.base+'/api/status?t=1') as r:
            data=json.load(r)
            self.assertEqual(data['pod'],'tgs-test-pod')
            self.assertEqual(data['version'],'v2-demo')
            self.assertEqual(data['environment'],'openshift')
            self.assertEqual(r.headers['Cache-Control'],'no-store')
    def test_assets_and_health(self):
        for path in ['/','/game.js','/app.js','/style.css','/assets/tgs-logo.png','/healthz','/readyz']:
            with self.subTest(path=path),urllib.request.urlopen(self.base+path) as r:
                self.assertEqual(r.status,200)
                self.assertGreater(len(r.read()),0)
        with urllib.request.urlopen(self.base+'/assets/tgs-logo.png') as r:
            self.assertEqual(r.headers.get_content_type(),'image/png')
            self.assertEqual(r.read(),(ROOT/'web/assets/tgs-logo.png').read_bytes())
    def test_server_source_not_exposed(self):
        for path in ['/server.py','/../server.py','/assets/','/anything']:
            with self.subTest(path=path),self.assertRaises(urllib.error.HTTPError) as error:
                urllib.request.urlopen(self.base+path)
            self.assertEqual(error.exception.code,404)
if __name__=='__main__': unittest.main()
