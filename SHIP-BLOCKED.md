# W43 ship blocked

Gate status: **FAILED on observed suites; full sweep still running**. The requested gate requires every suite to report `0 failures` in a `checks, failures` summary. No main merge, tag update, source push, or play-site deployment was performed.

- Integration: `w43/integrate` at `332e0c2` when the gate started.
- Main baseline: clean detached `origin/main` at `54265f3`.
- Full gate: 177 suites, sequential, under a 100-minute timeout. Progress and final result: `/tmp/w43fix-logs/gate.log`; individual logs: `/tmp/w43fix-logs/<suite>.log`.
- Shutdown warning confirmation: both `w38bar_test` (75 checks, 0 failures) and `w40_hud_test` (1,221 checks, 0 failures) emitted `ERROR: 2 resources still in use at exit` on main, after their summaries. This warning is pre-existing and non-blocking under the revised rule.

Failing suites observed before this report was written:

| Suite | Integration result | Main baseline |
| --- | --- | --- |
| `art20_test` | `ART20 RESULT failures=0`, but no `checks, failures` summary; gate marks missing summary | Test file identical to main; legacy summary format |
| `battle13_test` | 86 checks, 4 failures | 86 checks, 4 failures |
| `battle14_test` | 214 checks, 4 failures | 214 checks, 4 failures |
| `cam16_test` | 24 checks, 5 failures | 24 checks, 5 failures |
| `cine15_test` | 19 checks, 5 failures | 19 checks, 5 failures |

The four assertion-failing suites have the same failure counts on main, so these are not W43 regressions. They still fail the user's explicit zero-failure full-gate rule. Check the gate log for any additional failures after this report.

The web export succeeded separately: `build/web/index.pck` exists and is 44,733,980 bytes. It was not deployed because the gate failed.
