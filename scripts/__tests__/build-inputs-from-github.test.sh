#!/usr/bin/env bash
# Check the checked-in app and NookKit inputs before installing any packages.
set -euo pipefail
cd "$(dirname "$0")/../.."
python3 - <<'PY'
import ipaddress, json, re, signal, socket, sys
from functools import lru_cache
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import urlsplit
from urllib.request import urlopen


def fail(message):
    sys.exit("FAIL: " + message)


def timeout(*_):
    fail("network timeout while verifying package hosts and GitHub sources")


signal.signal(signal.SIGALRM, timeout)
signal.alarm(60)


def fetch(url):
    try:
        with urlopen(url, timeout=10) as response:
            return response.read().decode("utf-8")
    except HTTPError as error:
        fail(f"GitHub returned HTTP {error.code} for {url}")
    except (URLError, OSError) as error:
        fail(f"network error reaching GitHub for {url}: {error}")


@lru_cache(None)
def public_host(host):
    if "." not in host or "development-server" in host.split("."):
        fail(f"non-public package host {host}")
    try:
        addresses = socket.getaddrinfo(host, 443, type=socket.SOCK_STREAM)
    except OSError as error:
        fail(f"network error resolving {host}: {error}")
    for address in addresses:
        ip = ipaddress.ip_address(address[4][0])
        if not ip.is_global or ip.is_multicast:
            fail(f"non-public package host {host} ({ip})")


def remote(value, origin):
    url = urlsplit(value)
    if (url.scheme != "https" or not url.hostname or url.username is not None
            or url.query or url.fragment or not url.path.strip("/") or "\\" in value):
        fail(f"{origin}: expected an HTTPS package on a public host, got {value}")
    public_host(url.hostname)
    # SwiftPM accepts the same repository with or without a trailing .git.
    return re.sub(r"\.git$", "", value.rstrip("/"))


def add(table, key, value, origin):
    if key in table:
        fail(f"{origin}: duplicate package or key {key}")
    table[key] = value


def local(path):
    if not re.fullmatch(r"Vendor/(Agents/HanlinSDK|NookKit|Readium)", path):
        fail(f"unexpected local package {path}")
    return path


# Accept the block-style XcodeGen declarations used here. Reject new syntax
# explicitly so a change in formatting cannot silently hide a package.
spec, projects = {}, {}
section = Path("project.yml").read_text(encoding="utf-8").split("\npackages:\n", 1)[1]
for line in section.splitlines():
    line = line.split("#", 1)[0].rstrip()
    if not line:
        continue
    if not line.startswith(" "):
        break
    header = re.fullmatch(r"  ([\w.-]+):", line)
    if header:
        fields = {}
        add(spec, header[1], fields, "project.yml")
        continue
    field = re.fullmatch(r"    (url|path|revision|exactVersion): +(\S+)", line)
    if not field or not spec:
        fail(f"unrecognized project.yml package field: {line}")
    add(fields, field[1], field[2].strip("\"'"), "project.yml")

for name, fields in spec.items():
    if set(fields) == {"path"}:
        add(projects, local(fields["path"]), None, name)
    elif set(fields) in ({"url", "revision"}, {"url", "exactVersion"}):
        kind = "revision" if "revision" in fields else "exactVersion"
        add(projects, remote(fields["url"], name), (kind, fields[kind]), name)
    else:
        fail(f"incomplete package declaration for {name}")

pbx = Path("vreader.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
generated = {}
for path in re.findall(r'relativePath\s*=\s*"?([^";]+)"?;', pbx):
    add(generated, local(path), None, "project.pbxproj")
refs = re.findall(r'isa = XCRemoteSwiftPackageReference;\s*repositoryURL = "?([^";]+)"?;'
                  r'\s*requirement = \{([^{}]+)\};', pbx)
if not refs or len(refs) != len(re.findall(r'\brepositoryURL\s*=', pbx)):
    fail("unrecognized project.pbxproj package reference")
for url, requirement in refs:
    key = remote(url, "project.pbxproj")
    fields = dict(re.findall(r'(\w+) = "?([^";]+)"?;', requirement))
    kind = fields.get("kind")
    add(generated, key, (kind, fields.get("revision" if kind == "revision" else "version")),
        "project.pbxproj")
if projects != generated:
    fail(f"project.yml and project.pbxproj differ: {projects.items() ^ generated.items()}")


def pins(path):
    result = {}
    for pin in json.loads(Path(path).read_text(encoding="utf-8"))["pins"]:
        key = remote(pin["location"], path)
        if key.rsplit("/", 1)[1].lower() != pin["identity"]:
            fail(f"{path}: package identity disagrees with {key}")
        add(result, pin["identity"], (key, pin["state"]), path)
    if not result:
        fail(f"{path}: missing pins")
    return result


app = pins("vreader.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved")
nook = pins("Vendor/NookKit/Package.resolved")
for identity in app.keys() & nook.keys():
    url, state = app[identity]
    other_url, other = nook[identity]
    # Independent dependency graphs can legitimately select different versions.
    if url != other_url or (state.get("version") == other.get("version")
                            and state["revision"] != other["revision"]):
        fail(f"app and NookKit locks disagree for {identity}")

for url, requirement in projects.items():
    if requirement is None:
        continue
    identity = url.rsplit("/", 1)[1].lower()
    if identity not in app or app[identity][0] != url:
        fail(f"app Package.resolved has no matching address for {url}")
    state = app[identity][1]
    kind, expected = requirement
    if kind == "revision":
        actual = state["revision"]
    elif "version" in state:
        actual = state["version"]
    else:
        # Hanlin pins MCP by commit while the app requests an exact release.
        repo = urlsplit(url).path
        tag = json.loads(fetch(f"https://api.github.com/repos{repo}/git/ref/tags/{expected}"))
        expected, actual = tag["object"]["sha"], state["revision"]
    if actual != expected:
        fail(f"{identity}: expected {expected}, app Package.resolved has {actual}")

lock = json.loads(Path("HanlinSDK.lock.json").read_text(encoding="utf-8"))
revision = lock["revision"]
if not isinstance(revision, str) or not re.fullmatch(r"[0-9a-fA-F]{40}", revision):
    fail("HanlinSDK.lock.json must specify a full 40-character commit SHA")
used = set(re.findall(r"- package: HanlinSDK\n\s+product: (\w+)", Path("project.yml").read_text(encoding="utf-8")))
if not used or not used <= set(lock.get("products", [])):
    fail(f"HanlinSDK.lock.json lacks products the app links: {used - set(lock.get('products', []))}")
# Each line is one part an earlier pin lacked: the app then did not compile,
# crashed in every reader, or could not install the SDK from GitHub.
for path, pattern, what in (
    ("AI_HLY/Downstream/ChatCore/HanlinAppHostIntegration.swift",
     r"(?m)^\s*public protocol HanlinApplicationReadDeliveryAuthority\b", "HanlinApplicationReadDeliveryAuthority"),
    ("AI_HLY/Downstream/SDK/HanlinApplicationLifecycle.swift",
     r"\bfunc observeModelSaves\b", "the main-queue save observer"),
    ("Scripts/SDK/tests/test_published_documentation_inputs.py",
     r"SDK_ARCHIVE_MEMBER_IDENTITY\.md", "the published document check"),
):
    source = fetch(f"https://raw.githubusercontent.com/davidpovarsky/hanlin-ai/{revision}/{path}")
    if not re.search(pattern, source):
        fail(f"Hanlin {revision} lacks {what}")
print(f"PASS: {len(app)} app and {len(nook)} NookKit pins, Hanlin read delivery at {revision}")
PY
