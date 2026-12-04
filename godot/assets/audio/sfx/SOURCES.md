# W46 battle sound sources

All eight OGG files are Kenney sound effects released under Creative Commons CC0 1.0. The [Sci-fi Sounds](https://kenney.nl/assets/sci-fi-sounds) and [Impact Sounds](https://kenney.nl/assets/impact-sounds) pack pages state the license. The original pack download returned HTTP 403 in this worktree, so the byte files below came from the corresponding [Sci-fi Sounds mirror](https://cc0-sounds.exi.software/collection/sci-fi-sounds/) and [Impact Sounds mirror](https://cc0-sounds.exi.software/collection/kenney_impactsounds/). Each mirror lists the original `Audio/` member name. These are the exact eight requested names, with no edits or transcoding.

| Committed file | Kenney pack | Bytes | SHA-256 |
| --- | --- | ---: | --- |
| `laserLarge_000.ogg` | Sci-fi Sounds 1.0 | 25,566 | `a56d95794cd732d6c2d66ce488c14cf557fe526c282897c9a77675c2bd9b77e6` |
| `laserLarge_001.ogg` | Sci-fi Sounds 1.0 | 26,220 | `e678aca631495b7dfef4ac625f0349875ccac81a60f538d530e072241af3e4bd` |
| `laserSmall_000.ogg` | Sci-fi Sounds 1.0 | 7,286 | `72b589eadd41781257ac859e4f4d030222e623390e4a1a83f6d05329a6e026f1` |
| `impactMetal_000.ogg` | Sci-fi Sounds 1.0 | 15,491 | `956c6612a256aa1a67a2327fffe2454f6b1d82e4c1c2be28fd66916335d5b1d6` |
| `impactSoft_heavy_000.ogg` | Impact Sounds 1.0 | 6,570 | `49e7ca88743fca974bb8676ea138b751cfd8f9033b5e7af8736c2a215d6edbc1` |
| `impactPunch_heavy_000.ogg` | Impact Sounds 1.0 | 11,617 | `b33a8f14068aec24ec69ba85e5e87fdc41228975f6a1a3e44a6e7d6fc3d9f8d8` |
| `explosionCrunch_000.ogg` | Sci-fi Sounds 1.0 | 28,274 | `4b597d658d0ae101f0a030fbeea5fc3a4292ab85f017470a8254a8e7959cbd69` |
| `computerNoise_000.ogg` | Sci-fi Sounds 1.0 | 119,024 | `1527944e16eb14b48ee03fe3e7ce6aae94262833a4e1f83928d451a7414fe4e1` |

Total: 240,048 bytes. License: [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).

| Cue | Selected file(s) |
| --- | --- |
| `shot` | `laserLarge_000.ogg`, `laserLarge_001.ogg` (alternating) |
| `whiz` | `laserSmall_000.ogg` |
| `hit` | `impactMetal_000.ogg`, `impactSoft_heavy_000.ogg` (alternating) |
| `crit` | `impactPunch_heavy_000.ogg` |
| `kill` | `explosionCrunch_000.ogg` |
| `alert`, `reaction`, `turn` | First 280 ms of `computerNoise_000.ogg`, with distinct pitch |
