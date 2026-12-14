#!/usr/bin/env python3
"""Prepare a finite, isolated Foundation component replay; does not run it."""
import argparse
import hashlib
import json
import pathlib
import subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("output", type=pathlib.Path)
parser.add_argument("--baseline", action="store_true")
args = parser.parse_args()
here = pathlib.Path(__file__).resolve().parent
repo = here.parents[2]
output = args.output.resolve()
output.mkdir(parents=True, exist_ok=False)

base = "64ccbea1c8c4886c14ee0a72cdba6b55683363d6"
old = "b7811c15aa5e4d451c86c74bb23247639a65500a"
tokenizer = "vreader/Services/Search/SearchTokenizer.swift"
normalizer = "vreader/Services/Search/SearchTextNormalizer.swift"
tests = "vreaderTests/Services/Search"
def git_text(ref, name):
    return subprocess.check_output(["git", "show", ref + ":" + name],
                                   cwd=repo, text=True)
def renamed(source, prefix):
    return source.replace("SearchTokenizer", prefix + "SearchTokenizer").replace(
        "IndexedToken", prefix + "IndexedToken")
def write(name, value):
    path = output / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(value)

prior = git_text(base, tokenizer)
old_source = git_text(old, tokenizer)
dispatch = "        if let tokens = tokenizeASCIIAndHebrew(text) { return tokens }\n"
assert prior.count(dispatch) == 1
source = prior if args.baseline else (repo / tokenizer).read_text()
normalize = (repo / normalizer).read_text()
assert hashlib.sha256(normalize.encode()).hexdigest() == (
    "3a7dfe9e6e5550245fcad004fdc17cb341b5a73c508dcfec981c4691b33f846c"
), "Normalizer changed: assess compatibility before reusing this oracle"
write("SearchTokenizer.swift", source)
write("SearchTextNormalizer.swift", normalize)
write("PriorSearchTokenizer.swift", renamed(prior, "Prior"))
write("BaselineSearchTokenizer.swift", renamed(old_source, "Baseline"))
write("MappedSearchTokenizer.swift", renamed(prior.replace(dispatch, ""), "Mapped"))
for source_name, destination in [
    ("parity.swift", "main.swift"), ("fallback.swift", "fallback/main.swift"),
    ("run_foundation.py", "run_foundation.py"),
    ("run_unit_fallback.py", "run_unit_fallback.py"), ("Package.swift", "suite/Package.swift")
]:
    write(destination, (here / source_name).read_text())
write("suite/Sources/vreader/SearchTokenizer.swift", source)
write("suite/Sources/vreader/SearchTextNormalizer.swift", normalize)
for name in ["SearchTokenizerCompatibilityTests.swift", "SearchTextNormalizerTests.swift"]:
    write("suite/Tests/vreaderTests/" + name, (repo / tests / name).read_text())
manifest = {
    str(path.relative_to(output)): hashlib.sha256(path.read_bytes()).hexdigest()
    for path in output.rglob("*") if path.is_file()
}
write("source-manifest.json", json.dumps(manifest, indent=2) + "\n")
print(json.dumps({"output": str(output), "baseline": args.baseline, "files": len(manifest)}))
