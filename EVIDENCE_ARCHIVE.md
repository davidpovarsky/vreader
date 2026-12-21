# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Offload date | 2026-12-15 |
| Branch | `chatgpt/vreader-omer-v5-20261214` |
| Last commit that still contained the offloaded files | `f90bcf8cce9b05a0e55290376c355f480ed84ed5` |
| Files offloaded | 299 (3,183,137 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261215/vreader/chatgpt__vreader-omer-v5-20261214/evidence.tar.zst` |
| Archive SHA256 | `5904bfe8f47e70016eb7bf07a79ba680b02f9e9e33d9d388f097790307d16aed` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261215/vreader/chatgpt__vreader-omer-v5-20261214/MANIFEST.tsv` |

Restore a file: `git checkout f90bcf8cce9b05a0e55290376c355f480ed84ed5 -- <path>` (history is unchanged), or extract the archive.

Files that are referenced by code, scripts, CI workflows, Xcode/SPM manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project were kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/<repo>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` enforce this.

`CODE_ATLAS.md` maps describe their recorded reference versions; offloaded evidence paths listed there
are available at the commit above.

<!-- hygiene-guard-v2-20261221 -->
Guard upgraded on `2026-12-21`: `.github/workflows/evidence-hygiene-guard.yml` now enforces cleanliness on both `pull_request` and `push` (blocking new evidence/logs, `* (2).*` duplicates, and new top-level case collisions).
