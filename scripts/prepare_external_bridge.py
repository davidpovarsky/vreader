"""Stage one SDK for Xcode, preserving the verified install and its pinned iPad UI."""
import json
from pathlib import Path
import subprocess
import tempfile

BASE = "ddb6f289cbc2e7a9f9d7daed5cba392326a19f67"
BRIDGE = "c1e953e679d2ddfccf1612c713bb90f27c55651a"
SOURCES = Path("Packages/HanlinExternalBridge/Sources/HanlinExternalBridge")
ORIGINAL_TREE = "b9aa9e1352a00bb2effc5ada13b63724aa0144d0"
BRIDGE_TREE = "7e68d561c774dee4e9ff7efc26ff30600c765ef9"


def git(repo, *args):
    return subprocess.check_output(["git", "-C", repo, *args])


MARKER = ".asufot-bridge"


def project(base: Path, target: Path, changes: dict[str, bytes], *, check=False) -> None:
    """Keep exactly one physical definition of every shared module, including nested packages."""
    base = base.resolve(strict=True)
    source, folder = base, target
    for child in (*SOURCES.parts, None):
        if not check:
            folder.mkdir()
        if folder.is_symlink() or not folder.is_dir():
            raise ValueError("Unexpected changes in the bridge projection")
        names = set()
        for original in source.iterdir():
            name = original.name
            if source == base and name not in {"Package.swift", "Packages", "AI_HLY", "Vendor"}:
                continue
            names.add(name)
            if name == child:
                continue
            path = folder / name
            if child is None and name in changes:
                if not check:
                    path.write_bytes(changes[name])
                if path.is_symlink() or path.read_bytes() != changes[name]:
                    raise ValueError("Unexpected changes to the pinned bridge")
            else:
                if not check:
                    path.symlink_to(original, target_is_directory=original.is_dir())
                if not path.is_symlink() or path.readlink() != original:
                    raise ValueError("Unexpected changes to shared Hanlin modules")
        if source == base and check:
            names.add(MARKER)
        if check and names != {entry.name for entry in folder.iterdir()}:
            raise ValueError("Unexpected changes in the bridge projection")
        if child is None:
            if not changes.keys() <= names:
                raise ValueError("Missing original bridge source")
        else:
            source, folder = source / child, folder / child


def stage(base, target, repo):
    if (git(repo, "rev-parse", f"{BRIDGE}:{SOURCES}").decode().strip() != BRIDGE_TREE
            or git(repo, "rev-parse", f"{BASE}:{SOURCES}").decode().strip() != ORIGINAL_TREE):
        raise ValueError("Unexpected bridge sources")
    changes = {}
    for name in git(repo, "ls-tree", "--name-only", BRIDGE_TREE).decode().splitlines():
        if not name.endswith(".swift") or Path(name).name != name:
            raise ValueError("Unexpected bridge input")
        original = git(repo, "show", f"{ORIGINAL_TREE}:{name}")
        if (base / SOURCES / name).read_bytes() != original:
            raise ValueError("Modified bridge input")
        updated = git(repo, "show", f"{BRIDGE_TREE}:{name}")
        if original != updated:
            changes[name] = updated
    project(base, target, changes)
    (target / MARKER).write_text(BRIDGE)
    project(base, target, changes, check=True)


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
        try:
            fresh.rename(target)
        except OSError:
            previous = Path(work) / "previous"
            if previous.exists():
                previous.rename(target)
            raise


if __name__ == "__main__":
    main()
