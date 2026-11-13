import json
import os
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


class MenuTests(unittest.TestCase):
    def setUp(self):
        with open(os.path.join(ROOT, "menu.json"), encoding="utf-8") as f:
            self.items = json.load(f)["items"]

    def test_ids_are_unique(self):
        ids = [i["id"] for i in self.items]
        self.assertEqual(len(ids), len(set(ids)))

    def test_every_item_has_id_and_name(self):
        for item in self.items:
            self.assertTrue(item.get("id"))
            self.assertTrue(item.get("name"))

    def test_build_produces_a_page(self):
        with tempfile.TemporaryDirectory() as out:
            subprocess.run([sys.executable, os.path.join(ROOT, "build.py"), out], check=True, capture_output=True)
            with open(os.path.join(out, "index.html"), encoding="utf-8") as f:
                page = f.read()
            for item in self.items:
                self.assertIn(item["name"], page)


if __name__ == "__main__":
    unittest.main()
