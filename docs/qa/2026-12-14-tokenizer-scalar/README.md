# Search tokenizer scalar fast path — 14 December 2026

## Result and scope

The ASCII/Hebrew tokenizer regression on `64ccbea1c8c4886c14ee0a72cdba6b55683363d6` is reproduced and corrected. The production change is confined to `tokenizeASCIIAndHebrew`; the general Unicode origin map, search normalizer, `compatibility-spans-2` index version, query grouping, database and reader UI remain byte-for-byte unchanged.

ASCII case folding and Hebrew letter/mark handling now use a single scalar pass. Attached Hebrew marks remain inside the original UTF-16 source range while disappearing from the search key. Leading marks and marks after delimiters have no token. Any unsupported scalar returns to the unchanged general path. Five added test methods cover case/control boundaries, all Hebrew nonspacing marks, Hebrew punctuation, Yiddish letters, and unsupported scalars after eligible prefixes.

## Evidence

All results below are actual Foundation component checks on the new Apple M4 host `host_ad3ff7114858ff16`, macOS 27.2.1, Swift 6.4. Each performance sample averages three runs; the reported median uses seven alternating old/new pairs. Returned token keys/ranges are consumed, not optimized away.

| Workload | Original b781 median in baseline phase | 64cc median | Original b781 median in candidate phase | Candidate median |
| --- | ---: | ---: | ---: | ---: |
| ASCII, 94,000 UTF-16 units | 14.965 ms | 19.913 ms | 15.237 ms | 0.864 ms |
| Pointed Hebrew, 63,000 units | 13.124 ms | 16.264 ms | 12.915 ms | 0.491 ms |
| Plain Hebrew, 60,000 units | 14.502 ms | 18.477 ms | 14.356 ms | 0.607 ms |

The pre-change regression was 23.9–33.1% slower than the b781 word tokenizer in this experiment. The candidate's elapsed times are 94.3–96.2% lower than the paired b781 measurements. These are tokenizer microbenchmarks, not whole-app or indexing latency claims.

Both baseline and candidate pass **12,848 exact parity cases plus 16 explicit expectations (25,712 assertions)**. Keys are compared as UTF-8 bytes, and both original UTF-16 endpoints must agree with the frozen 64cc implementation and a copy of its full mapped path with only the fast-path dispatch removed. The corpus includes every eligible scalar in ten contexts, Hebrew mark pairs, 4,096 deterministic eligible strings, unsupported Unicode cases, and 1,024 deterministic mixed strings. The original b781 tokenizer is a performance comparator only: it predates the compatibility offset fix and is not the correctness oracle. Its tokenizer uses the current normalizer whose normalization function is unchanged; the index-version constant is not consulted by tokenization.

The exact production files and actual Swift Testing files pass **45/45 tests in two suites**, including all 14 compatibility methods and 31 existing normalizer methods. They were compiled in an isolated Foundation-only Swift package, not substituted with handwritten assertions.

Four additional unsupported-Unicode workloads compare the candidate directly with 64cc:

| Workload | 64cc median | Candidate median | Ratio |
| --- | ---: | ---: | ---: |
| Emoji before eligible text | 20.566 ms | 20.610 ms | 1.002 |
| Emoji after eligible text | 20.384 ms | 20.602 ms | 1.011 |
| Compatibility symbols after eligible text | 20.387 ms | 20.640 ms | 1.012 |
| Mixed multilingual text | 17.178 ms | 17.152 ms | 0.998 |

All four also compare exact token bytes and bounds. The largest measured fallback increase is 1.24%, about 0.253 ms, in this finite sample. No wall-clock threshold is added to unit tests.

## Reproducibility and raw records

- `baseline01/receipt.json`: original 64cc source, actual job `job_db9ac308648a`, 16:39:24–16:39:53 UTC.
- `candidate01/receipt.json`: candidate source SHA-256 `c69e587cbbe27858ad61de9d9bca7bc950b6b37c92378c01238ea103623b28b9`, actual job `job_143fddc498a9`, 16:46:43–16:46:48 UTC.
- `unit-fallback01/receipt.json`: actual job `job_1c7c61161342`, 16:51:01–16:51:19 UTC; complete unit output and time/RSS records are included.
- `process-closure.json`: no process referencing this owned component root remained at 16:53:02 UTC.
- Independent implementation review: Ariel in the same V5 conversation read the full candidate and tests and returned CLEAR before candidate acceptance.

To prepare an isolated replay from this repository on an Apple SDK host:

```sh
python3 docs/qa/2026-12-14-tokenizer-scalar/prepare.py /absolute/unused/component-directory
python3 /absolute/unused/component-directory/run_foundation.py candidate-replay
python3 /absolute/unused/component-directory/run_unit_fallback.py
```

The preparation tool reads pinned historical objects and the checked-out source/tests, creates a new directory only, and does not modify the repository. The script does not route or reserve a Mac: verify current resources, ownership and toolchain before running. Add `--baseline` when preparing a separate directory to benchmark the original 64cc source. Keep the raw receipts, which record every compiled input hash.

The actual phases declared 2 GiB combined RAM and 512 MiB additional disk, with finite 180/300-second deadlines. The first cold compiler's maximum RSS was 1,327,841,280 bytes; the later unit command's maximum was 334,823,424 bytes. The owned packet including caches occupied 121,816 KiB after all phases. Existing unrelated jobs and their sources were preserved.

## Acceptance boundary

This evidence establishes the pure tokenizer/normalizer component and measured regression correction. It does not establish full VReader build, iOS/PDFKit behavior, the three historical PDFView memory failures, full SQLite/index integration, UI gestures, long soaks, signing, or release acceptance. Those original gates remain open. No task is marked fully accepted by this component result.

Relevant existing tasks: [PDF search and results](https://app.asana.com/0/0/1221012000378221/f), [QL-10 performance](https://app.asana.com/0/0/1221095796301370/f), and [VReader shared handoff](https://app.asana.com/0/0/1221440469405000/f).
