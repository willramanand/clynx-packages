# Clynx Packages

Monorepo of first-party Crux libraries and frameworks that live outside the Crux standard library
([cairn](https://github.com/cairn-lang)).

## Packages

| Package | Path | Description |
|---|---|---|
| **Rhift** | [`packages/rhift`](packages/rhift) | Thin, zero-overhead GPU hardware abstraction layer (Direct3D 12, Vulkan 1.3, headless Null) with a C11 ABI and C++ RAII wrapper. |
| **Veyl** | [`packages/veyl`](packages/veyl) | Native desktop UI engine and language-agnostic UI framework, rendering on Rhift. |
| **Syn** | [`packages/syn`](packages/syn) | Secrets for Clynx programs: one API over the OS credential stores (Windows Credential Manager, macOS Keychain, Linux Secret Service) plus a read-only source for mounted secret directories, with wiped `SecretBytes`. |

Packages reference each other through sibling path dependencies in `crux.toml`
(e.g. Veyl depends on `../rhift`), so the `packages/` layout must be kept intact.

## History

Each package was imported with its full commit history, rewritten into its `packages/<name>/` subdirectory.

## License

MIT — see [LICENSE](LICENSE). Third-party attributions are listed per package
(e.g. [`packages/veyl/THIRD_PARTY_NOTICES.md`](packages/veyl/THIRD_PARTY_NOTICES.md)).
