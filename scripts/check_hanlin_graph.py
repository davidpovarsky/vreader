"""Check the locked Hanlin graph on Linux without materializing binary artifacts."""
import re
import subprocess
from pathlib import Path

SUPPORT = Path("Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptCoreSupport")
CORE = Path("Packages/HanlinExternalBridge/Sources/HanlinExternalBridge")
LOCAL = re.compile(r'\.package\(\s*(?:name:\s*"[^"]+",\s*)?path:\s*"([^"]+)"')
# Root and local manifests declare targets/products at the outer array depth.
DEFINITION = re.compile(r'^        \.(library|target|binaryTarget|systemLibrary|testTarget|executableTarget|macro)\(\s*name:\s*"([^"]+)"', re.M)
MODULE = re.compile(r'^(?:explicit\s+)?(?:framework\s+)?module\s+(\w+)', re.M)


def fixture(repo, revision, root):
    """Use the actual SDK manifests, module maps, bridge and native source witnesses."""
    def git(*args):
        return subprocess.check_output(["git", "-C", repo, *args])

    def copy(path):
        dst = root / path
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_bytes(git("show", f"{revision}:{path}"))
        return dst

    paths = git("ls-tree", "-r", "--name-only", revision).decode().splitlines()
    for name in paths:
        path = Path(name)
        if path.suffix == ".modulemap" or path.parent == CORE or path == SUPPORT / "HanlinNativeScriptCompatibility.m":
            copy(path)
    todo = [root]
    while todo:
        package = todo.pop()
        if not (package / "Package.swift").exists():
            manifest = copy(package.relative_to(root) / "Package.swift")
            todo.extend((package / dep).resolve() for dep in LOCAL.findall(manifest.read_text()))


def check(*roots):
    seen, visited, duplicates = {}, set(), set()

    def add(kind, name):
        if (kind, name) in seen:
            duplicates.add(f"{kind} {name}")
        seen[kind, name] = True

    def visit(path):
        path = path.resolve(strict=True)
        if path in visited:
            return
        visited.add(path)
        source = path.read_text()
        if path.suffix == ".modulemap":
            for name in MODULE.findall(source):
                add("module", name)
        else:
            for kind, name in DEFINITION.findall(source):
                add("product" if kind == "library" else "target", name)
            for dep in LOCAL.findall(source):
                visit(path.parent / dep / "Package.swift")

    for root in roots:
        visit(root / "Package.swift")
        for path in root.rglob("*.modulemap"):
            visit(path)
    if duplicates:
        raise ValueError("Duplicate Hanlin definitions: " + ", ".join(sorted(duplicates)))
    for item in [("product", "HanlinExternalBridge"), ("target", "HanlinExternalBridge"),
                 ("module", "HanlinNativeScriptCoreSupport")]:
        if item not in seen:
            raise ValueError("Incomplete Hanlin graph: " + str(item))
    return len(seen)
