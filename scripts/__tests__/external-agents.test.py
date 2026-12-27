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
    def test_single_sdk_definition(self):
        from check_hanlin_graph import fixture, check, CORE, SUPPORT
        repo = ROOT.parent / "hanlin-ai"
        with tempfile.TemporaryDirectory() as work:
            root = Path(work).resolve()
            base, target = root / "original", root / "overlay"
            fixture(repo, bridge.BASE, base)
            bridge.stage(base, target, repo)
            check(base, target)
            # An app may discover headers through either spelling of the original package.
            for path in (*base.rglob("*.modulemap"), base / SUPPORT / "HanlinNativeScriptCompatibility.m",
                         base / CORE / "HanlinBridgeOAuthClient.swift", base / "Package.swift"):
                self.assertTrue(path.samefile(target / path.relative_to(base)), path)
            changed = {p.name for p in (target / CORE).glob("*.swift") if not p.is_symlink()}
            self.assertEqual(changed, {"HanlinBridgeHTTPTransport.swift", "HanlinBridgeWire.swift",
                                       "HanlinExternalBridgeClient.swift", "HanlinExternalHostBridge.swift"})
            # Each bridge filename occurs exactly once in the only active source directory.
            self.assertEqual({p.name for p in (target / CORE).iterdir()}, {p.name for p in (base / CORE).iterdir()})
            duplicate = target / "duplicate.modulemap"
            duplicate.write_text("module NativeScriptEmbedder {}")
            with self.assertRaisesRegex(ValueError, "module NativeScriptEmbedder"):
                check(base, target)
            duplicate.unlink()
            extra = root / "extra"
            extra.mkdir()
            (extra / "Package.swift").write_text('        .target(name: "HanlinExternalBridge", dependencies: [])')
            with self.assertRaisesRegex(ValueError, "target HanlinExternalBridge"):
                check(base, target, extra)

    def test_bridge_projection_does_not_edit_the_sdk_checkout(self):
        repo = ROOT.parent / "hanlin-ai"
        with tempfile.TemporaryDirectory() as work:
            base = Path(work) / "original"
            from check_hanlin_graph import fixture
            fixture(repo, bridge.BASE, base)
            (base / "Package.swift").write_text("pinned")
            old = base / bridge.SOURCES / "HanlinBridgeWire.swift"
            original = old.read_bytes()
            target = Path(work) / "staged"
            bridge.stage(base, target, repo)
            self.assertEqual(old.read_bytes(), original)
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
            text = (ROOT / path).read_text()
            self.assertIn("Vendor/Agents/HanlinSDK", text)
            self.assertNotIn("relativePath = Vendor/HanlinSDK;", text)
            self.assertNotIn("path: Vendor/HanlinSDK", text)
            self.assertIn("iTorahAccountKit", (ROOT / path).read_text())


if __name__ == "__main__":
    unittest.main()
