# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Offload date | 2026-12-15 |
| Branch | `chatgpt/vreader-omer-v6-20261215` |
| Last commit that still contained the offloaded files | `17ddb7cdc927ca1a3852da0c7538248715c2607b` |
| Files offloaded | 304 (3,186,843 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261215/vreader/chatgpt__vreader-omer-v6-20261215/evidence.tar.zst` |
| Archive SHA256 | `f7938e9ba76ee861672a16d93c0b0456b576283d0fc91015ba9ea58eaebbeb8f` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261215/vreader/chatgpt__vreader-omer-v6-20261215/MANIFEST.tsv` |

Restore a file: `git checkout 17ddb7cdc927ca1a3852da0c7538248715c2607b -- <path>` (history is unchanged), or extract the archive.

Files that are referenced by code, scripts, CI workflows, Xcode/SPM manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project were kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/<repo>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` enforce this.

`CODE_ATLAS.md` maps describe their recorded reference versions; offloaded evidence paths listed there
are available at the commit above.

## Additional offload (2026-12-21)

| | |
|---|---|
| Offload date | 2026-12-21 |
| Branch | `sync/gcp-preserve-20261221/asufot-yuedu-settings-20261221` |
| Parent commit before offload | `33c596aeb8384019e84447d075d9bbd4834f5807` |
| Files offloaded | 1 (3,379 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/vreader/sync__gcp-preserve-20261221__asufot-yuedu-settings-20261221/deduplicated-in-repo-blob-index-and-git-parent` |
| Archive SHA256 | `deduplicated-in-repo-blob-index` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/vreader/sync__gcp-preserve-20261221__asufot-yuedu-settings-20261221/MANIFEST.tsv` |

Restore: `git checkout 33c596aeb8384019e84447d075d9bbd4834f5807 -- <path>` or extract the archive above.
