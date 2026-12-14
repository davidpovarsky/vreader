# V6 native build recovery

The recovered product source is `7d1a898e721e0c4e9dc63a24f0e3158de38acbdb`.
This lane preserves the VReader engines and original Readr/Nook interface.

## Upstream dependency correction

MLX Swift 0.31.6 attaches CudaBuild to Apple builds before the plugin can return
its no-op result. Upstream PR 447 moves the CUDA-only package dependencies,
targets and Cmlx plugin attachment behind an `os(Linux)` condition:
https://github.com/ml-explore/mlx-swift/pull/447

The existing mlx-swift-lm 3.31.4 requires MLX Swift below 0.32. The compatible
released pair chosen here is mlx-swift-lm 3.32.3
(`3b339ad6e3b3f44c8121ecff5131c7fd55e075e6`) and MLX Swift 0.32.3
(`19601207e9a0de51e03ee6ec0c3c5f3784275075`).
MLX 0.32.3 includes the upstream Apple manifest correction and the fix for the
older-OS launch regression documented in the 0.32.2 release notes:
https://github.com/ml-explore/mlx-swift/releases/tag/0.32.3
https://github.com/ml-explore/mlx-swift-lm/releases/tag/3.32.3

Only those two package pins change in the initial source update. Normal Xcode
resolution must validate the graph and refresh its origin hash before a
locked native build. The app's native embedding factory and original adapters
remain linked. MLXHuggingFaceMacros still requires normal Xcode trust.

## Test-runner correction

The original test wrapper no longer passes package-plugin or macro-validation
bypasses. A timeout cleans up its owned test process and children only; a
process census cannot authorize stopping the host's shared SWBBuildService.
Normal completion also reaps the watchdog's own timer child.

The existing options and timeout contract tests first failed against the old
wrapper, then passed with the correction. The changed timeout oracle enforces
the owner's stronger shared-host isolation requirement. No product-test
assertion, deadline, threshold or selector changed.

## Acceptance status

At this source checkpoint the wrapper tests pass. Native full-app compilation,
original PDF lifetime tests, viewport UI, actual reader gestures, memory
acceptance and release acceptance remain OPEN. Earlier component passes and
the historical 1357/1360 full-product result retain their original scope.
