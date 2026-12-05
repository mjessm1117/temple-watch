# W52 Lane 1 focused gate — FAILED

Run date: 2026-12-05  
Integration commit: `608b6d1a7038cb5ed54bf707d41d3bf2afae1ab6`  
Base: `ea0fa0e4`

Godot import exited 0. No suite logged `SCRIPT ERROR`.

| Suite | Checks | Failures | Exit |
| --- | ---: | ---: | ---: |
| w52_commands_test | 3,810 | 0 | 0 |
| w52_commands_aim_test | 756 | 0 | 0 |
| w52_commands_backup_test | 180 | 0 | 0 |
| w52_commands_details_test | 390 | 0 | 0 |
| w52_commands_overlays_test | 82 | 0 | 0 |
| w52_commands_roster_test | 19,284 | 0 | 0 |
| story14_test | 188 | 0 | 0 |
| story29_test | 126 | 0 | 0 |
| storydelivery22_test | 69 | **1** | **1** |

The failing assertion is `compact two-choice turn prompt` at `godot/tests/storydelivery22_test.gd:196`. The lane's recorded before/after logs show this changed from 0 to 1 failure (`docs/w52/commands/logs/after-storydelivery22_test.log`). This violates the required story regression gate.

Run logs: `/tmp/w52_gate_*.log`. Web export, `last-good` tag, main push, and play-site push were not performed.
