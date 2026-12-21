# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `sync/gcp-preserve-20261221/vr-asufa-test-target-0eed-20261218` |
| Parent commit | `3fe6937c5c126a26e2f4e478166d61420d99fcc2` |
| Files offloaded | 16 (373,249 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/vreader/sync__gcp-preserve-20261221__vr-asufa-test-target-0eed-20261218/deduplicated-in-repo-blob-index-and-git-parent` |
| Archive SHA256 | `-` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/vreader/sync__gcp-preserve-20261221__vr-asufa-test-target-0eed-20261218/MANIFEST.tsv` |

Restore any offloaded file: `git checkout 3fe6937c5c126a26e2f4e478166d61420d99fcc2 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/vreader/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
