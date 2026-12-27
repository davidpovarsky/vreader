"""Stage one SDK for Xcode, preserving the verified install and its pinned iPad UI."""
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

BASE = "ddb6f289cbc2e7a9f9d7daed5cba392326a19f67"
BRIDGE = "c1e953e679d2ddfccf1612c713bb90f27c55651a"
SOURCES = Path("Packages/HanlinExternalBridge/Sources/HanlinExternalBridge")
ORIGINAL_TREE = "b9aa9e1352a00bb2effc5ada13b63724aa0144d0"
BRIDGE_TREE = "7e68d561c774dee4e9ff7efc26ff30600c765ef9"


def git(repo, *args):
    return subprocess.check_output(["git", "-C", repo, *args])


def stage(base, target, repo):
    if git(repo, "rev-parse", f"{BRIDGE}:{SOURCES}").decode().strip() != BRIDGE_TREE:
        raise ValueError("Unexpected bridge sources")
    # Use APFS copy-on-write where available. No linking to writable managed sources.
    target.mkdir()
    for entry in base.iterdir():
        if entry.name in (".git", ".build", ".swiftpm"):
            continue
        if sys.platform == "darwin":
            subprocess.run(["cp", "-cR", entry, target], check=True)
        elif entry.is_dir():
            shutil.copytree(entry, target / entry.name, symlinks=True)
        else:
            shutil.copy2(entry, target)
    folder = target / SOURCES
    if folder.resolve() != target.resolve() / SOURCES or not folder.is_dir():
        raise ValueError("Missing installed bridge")
    shutil.rmtree(folder)
    folder.mkdir()
    files = git(repo, "ls-tree", "--name-only", BRIDGE_TREE).decode().splitlines()
    for name in files:
        if not name.endswith(".swift") or Path(name).name != name:
            raise ValueError("Unexpected bridge input")
        (folder / name).write_bytes(git(repo, "show", f"{BRIDGE}:{SOURCES}/{name}"))
    (target / ".asufot-bridge").write_text(BRIDGE)


def main():
    root = Path(__file__).resolve().parents[1]
    base = root / "Vendor/HanlinSDK"
    repo = root.parent / "hanlin-ai"
    if (json.loads((root / "HanlinSDK.lock.json").read_text())["revision"] != BASE
            or git(base, "rev-parse", "HEAD").decode().strip() != BASE
            or git(base, "rev-parse", f"HEAD:{SOURCES}").decode().strip() != ORIGINAL_TREE
            or git(base, "status", "--porcelain", "--", SOURCES)):
        raise ValueError("Install the locked SDK first")
    target = root / "Vendor/Agents/HanlinSDK"
    target.parent.mkdir(exist_ok=True)
    if target.parent.resolve() != target.parent:
        raise ValueError("Expected a local staging directory")
    if target.exists() and (target.is_symlink() or not (target / ".asufot-bridge").is_file()):
        raise ValueError("Refusing to replace an unmanaged SDK directory")
    with tempfile.TemporaryDirectory(dir=target.parent) as work:
        fresh = Path(work) / "sdk"
        stage(base, fresh, repo)
        if target.exists():
            target.rename(Path(work) / "previous")
        fresh.rename(target)


if __name__ == "__main__":
    main()
