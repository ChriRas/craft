# UI Hooks — Shopware 6

Where this stack keeps what a page shows. Planning reads it for the visual and demo blocks, the visual lock matches the
paths against a slice's diff. The grammar is defined once, in the header of `scripts/ui-paths-state.sh`.

<!-- craft:ui -->
- ui :: **/Resources/views/**
- ui :: **/Resources/app/storefront/**
- ui :: **/Resources/app/administration/**
- ui :: **/Resources/theme.json
- not :: **/Resources/app/**/test/**
- not :: **/*.spec.*
- not :: **/*.test.*
- assets :: shopware-cli project storefront-build && shopware-cli project admin-build
- seed :: none
- layout-test :: @shopware-ag/acceptance-test-suite :: a Playwright test: `page.setViewportSize(...)`, then `page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth)`

## Notes

- **Assets** — run from the shop's root, only the half the slice touches. In a source checkout: `composer run
  build:js:storefront` / `build:js:admin`; a theme or SCSS change alone: `bin/console theme:compile`.
- **Seed** — `bin/console framework:demodata` fills a development shop with generic data; a business case of its own needs a file
  the plan names.
- **Layout tests** — a recommendation; existing Cypress specs stay. Widths to test: 768, 1024, 1280 and 1920 px — the ones `scripts/visual-measure.sh` measures.

## Sources

> As of: 2026-12-27

- Shopware docs, watchers and builds — https://github.com/shopware/docs/blob/main/guides/development/tooling/using-watchers.md
- Shopware docs, administration module — https://github.com/shopware/docs/blob/main/guides/plugins/plugins/administration/module-component-management/add-custom-module.md (`shopware-cli project admin-build`)
- Shopware docs, demo data — https://github.com/shopware/docs/blob/main/guides/installation/legacy-setups/devenv-setup.md (`framework:demodata`)
