# SeaHash 4.1.0 source attribution

The streaming-round algorithm in `src/platform/clipboard_items/hash.c3` adapts
SeaHash 4.1.0. This is C3 source adaptation, not a new runtime Rust dependency.
An independent development-only Rust oracle verifies the exact pinned GPUI
`ClipboardString::text_hash` string framing and block/tail boundaries.

Verified published package:

- Archive: https://static.crates.io/crates/seahash/seahash-4.1.0.crate
- SHA256: `1c107b6f4780854c8b126e228ea8869f4d7b71260f962fefb57b996b8959ba6b`
- `Cargo.toml` declares `license = "MIT"`.
- Declared authors: `ticki <ticki@users.noreply.github.com>` and
  `Tom Almeida <tom@tommoa.me>`.
- Repository: https://gitlab.redox-os.org/redox-os/seahash
- Packaged `.cargo_vcs_info.json` commit:
  `94b632aeac099031c373599313d5b5f0acbbaec0`.

The checksum-verified published archive contains no `LICENSE` or `LICENSE-MIT`
file and supplies no separate copyright notice. The text below is the canonical
SPDX MIT text corresponding to its verified MIT declaration, not a purported
verbatim SeaHash license file. Its copyright placeholders are intentionally
unfilled; no upstream copyright year or holder assertion is invented here.

Canonical transcription source: https://spdx.org/licenses/MIT.html and
https://raw.githubusercontent.com/spdx/license-list-data/main/text/MIT.txt
(retrieved 2026-11-12; SHA256
`b05785f9f18e6716bab63424b11454513b9943a222595b70411009202fc592b5`).

```text
MIT License

Copyright (c) <year> <copyright holders>

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and
associated documentation files (the "Software"), to deal in the Software without restriction, including
without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the
following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial
portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT
LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO
EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE
USE OR OTHER DEALINGS IN THE SOFTWARE.

```
