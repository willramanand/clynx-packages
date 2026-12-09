# Syn

Secrets for Clynx programs: one API over the OS credential stores (Windows Credential Manager, macOS
Keychain, Linux Secret Service) plus a read-only source for mounted secret directories (systemd
credentials, Docker / Kubernetes secrets). Design: [`docs/architecture/syn.md`](docs/architecture/syn.md).

Status: M0 core (see [`ROADMAP.md`](ROADMAP.md)). Landed: `SecretBytes`, `Error` / `ErrorKind`, name
validation, the in-process `Provider.memory` store, the Windows Credential Manager backend. Linux /
macOS native backends come in M2 / M3; until then `syn::open` (native) there returns
`ErrorKind.unavailable`.

```crux
import syn;
import syn::Provider;
import syn::StoreOptions;

fn demo(): i32 fails syn::Error {
    let store = try syn::open_with("com.vortex.launcher", &StoreOptions { provider: Provider.memory, .. });
    try store.put("primary/refresh-token", "token".bytes());
    if let saved = try store.get("primary/refresh-token") {
        discard saved.expose();             // Slice<u8>; `$"{saved}"` prints SecretBytes(redacted)
    }
    discard try store.remove("primary/refresh-token");
    return ok(0);
}
```

## Rules

- Names: namespace = lowercase reverse-DNS (`com.vortex.launcher`, 3..=128 bytes); key = lowercase
  segments `[a-z0-9._@+:-]+` joined by `/` (1..=256 bytes). Anything else is `invalid_name`.
- Values: any bytes, 0..=2560 (`syn::MAX_VALUE_LEN`) on every OS; larger is `too_large` before any native call.
- `SecretBytes` is move-only, prints redacted, wipes its buffer on drop / `wipe()` with
  `std::memory::secure_zero`. Copies you make from `expose()` are yours to wipe.

## Checks

```text
clynx test                                   # inline tests + tests/*.cx
python tools/check.py --clynx PATH/clynx     # all 6 target profiles + tests/reject compile-fail + clynx test
```
