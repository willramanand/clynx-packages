# Syn

Secrets for Clynx programs: one API over the OS credential stores (Windows Credential Manager, macOS
Keychain, Linux Secret Service) plus a read-only source for mounted secret directories (systemd
credentials, Docker / Kubernetes secrets). Design: [`docs/architecture/syn.md`](docs/architecture/syn.md).

Status: package skeleton (see [`ROADMAP.md`](ROADMAP.md)).

## Checks

```text
clynx test                                   # inline tests + tests/*.cx
python tools/check.py --clynx PATH/clynx     # all 6 target profiles + tests/reject compile-fail + clynx test
```
