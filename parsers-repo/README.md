# NoboruPlus Curated Parsers (`basitalitech/NoboruPlus-parsers`)

Curated, API-first Lua parsers for [NoboruPlus](https://github.com/basitalitech/NoboruPlus) on PlayStation Vita.

## Publishing as a Separate Repository (Recommended)

This folder is structured to be published directly as `https://github.com/basitalitech/NoboruPlus-parsers` (default `Settings → Catalogs → Parser repository / manifest URL` in NoboruPlus):

```bash
# Option 1: Push this directory to a new repo
cd parsers-repo
git init -b main
git add .
git commit -m "feat: initial curated NoboruPlus parsers (MangaDex v5)"
git remote add origin https://github.com/basitalitech/NoboruPlus-parsers.git
git push -u origin main
```

Once published, NoboruPlus users can sync parsers via:
- **GitHub Contents API (default)**: `https://api.github.com/repos/basitalitech/NoboruPlus-parsers/contents/parsers`
- **Direct Manifest JSON**: `https://raw.githubusercontent.com/basitalitech/NoboruPlus-parsers/main/manifest.json`

## Included Parsers

| File | Source | Protocol | Notes |
| --- | --- | --- | --- |
| `parsers/mangadex.lua` | MangaDex | REST JSON API v5 | Requires `iTLS-enso` on stock `eboot.bin` until Phase 6 TLS upgrade; prefers non-WebP JPEG/PNG pages. |
| `parsers/_template.lua` | Template | — | Ignored by NoboruPlus sync (`_*.lua`); copy to start authoring a new parser. |

## Local User Parser Preservation

NoboruPlus syncs parsers incrementally using `sha`/`version` tracked in `ux0:data/noboruplus/parsers_manifest.ini`:
- Existing local parsers not listed in the remote manifest are **never deleted**.
- Any parser named `local_*.lua` is **always skipped** by remote sync so personal customizations are never overwritten.
- Submitting a blank value in `Settings → Catalogs → Parser repository / manifest URL` resets the URL back to the default repository.
