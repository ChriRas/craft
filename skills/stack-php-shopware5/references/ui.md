# UI Hooks — Shopware 5

Where this stack keeps what a page shows. Planning reads it for the visual and demo blocks, the visual lock matches the
paths against a slice's diff. The grammar is defined once, in the header of `scripts/ui-paths-state.sh`.

<!-- craft:ui -->
- ui :: **/Resources/views/**
- ui :: **/Resources/frontend/**
- ui :: **/Views/**
- ui :: **/themes/Frontend/**
- ui :: **/Themes/Frontend/**
- assets :: php bin/console sw:theme:cache:generate
- seed :: none
- layout-test :: none

## Notes

- **Assets** — run from the shop's root; it compiles LESS and JS for every shop (`--shopId=<id>` for one) and clears the HTTP
  cache. A plugin's `Resources/frontend/` files are picked up by it since 5.2.13. `grunt` in `themes/` is for development only.
- **Seed** — no convention; the plan names the file or the shop's demo data.
- **Layout tests** — the platform carries no browser suite (`test-patterns.md`); the visual check is the layout check here.

## Sources

> As of: 2026-12-27

- Shopware 5.7 source — https://github.com/shopware5/shopware/blob/5.7/engine/Shopware/Commands/ThemeCacheGenerateCommand.php (the command, `--shopId`)
- Shopware 5 devdocs — https://github.com/shopware5/devdocs/blob/main/source/developers-guide/plugin-quick-start/index.md (`Resources/frontend`, `Resources/views`), https://github.com/shopware5/devdocs/blob/main/source/designers-guide/best-practice-theme-development/index.md (grunt)
