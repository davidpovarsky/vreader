"""Linux-safe checks of the two immutable Hanlin inputs and the project wiring."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))
import prepare_external_bridge as bridge


class ExternalAgentTests(unittest.TestCase):
    def test_bridge_projection_does_not_edit_the_sdk_checkout(self):
        repo = ROOT.parent / "hanlin-ai"
        with tempfile.TemporaryDirectory() as work:
            base = Path(work) / "original"
            (base / bridge.SOURCES).mkdir(parents=True)
            (base / "Package.swift").write_text("pinned")
            old = base / bridge.SOURCES / "HanlinBridgeWire.swift"
            old.write_text("original")
            target = Path(work) / "staged"
            bridge.stage(base, target, repo)
            self.assertEqual(old.read_text(), "original")
            self.assertEqual((target / "Package.swift").read_text(), "pinned")
            files = target / bridge.SOURCES
            self.assertIn("HanlinAccountBridgeCredentials", (files / "HanlinBridgeHTTPTransport.swift").read_text())
            self.assertNotIn("calls.count < 64", (files / "HanlinExternalHostBridge.swift").read_text())
            self.assertFalse((files.parent / "HanlinExternalBridgeUI").exists())
            before = subprocess.check_output(["git", "-C", repo, "rev-parse", f"{bridge.BASE}:{bridge.SOURCES}"], text=True)
            self.assertEqual(before.strip(), bridge.ORIGINAL_TREE)

    def test_project_and_lock_agree(self):
        lock = json.loads((ROOT / "HanlinSDK.lock.json").read_text())
        self.assertEqual(lock["revision"], bridge.BASE)
        for product in ("HanlinAgentCore", "HanlinExternalBridge", "HanlinHostContracts", "HanlinApplication"):
            self.assertIn(product, lock["products"])
            self.assertIn("product: " + product, (ROOT / "project.yml").read_text())
            self.assertIn("productName = " + product + ";", (ROOT / "vreader.xcodeproj/project.pbxproj").read_text())
        for path in ("project.yml", "vreader.xcodeproj/project.pbxproj"):
            self.assertIn("Vendor/Agents/HanlinSDK", (ROOT / path).read_text())
            self.assertIn("iTorahAccountKit", (ROOT / path).read_text())


if __name__ == "__main__":
    unittest.main()
