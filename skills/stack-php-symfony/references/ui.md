# UI Hooks — PHP / Symfony

Where this stack keeps what a page shows. Planning reads it for the visual and demo blocks, the visual lock matches the
paths against a slice's diff. The grammar is defined once, in the header of `scripts/ui-paths-state.sh`.

<!-- craft:ui -->
- ui :: templates/**
- ui :: assets/**
- ui :: src/Twig/**
- ui :: src/Form/**
- ui :: public/css/**
- ui :: public/js/**
- not :: templates/email/**
- not :: templates/emails/**
- not :: **/*.test.*
- not :: **/*.spec.*
- assets :: none
- seed :: src/DataFixtures/
- layout-test :: symfony/panther :: `PantherTestCase`, a client with `--window-size=<w>,<h>`, asserting `document.documentElement.scrollWidth <= window.innerWidth`

## Notes

- **Assets** — AssetMapper serves `assets/` in dev without a build; `asset-map:compile` is a deploy step. A project on Webpack
  Encore: its `package.json` build script (`npm run build`); with a Sass or Tailwind bundle, that bundle's build command.
- **Seed** — `doctrine/doctrine-fixtures-bundle` classes, loaded by `doctrine:fixtures:load` — never against a shared database.
- **Layout tests** — a recommendation; a project on Playwright or Cypress keeps it. Widths to test: 768, 1024, 1280 and 1920 px — the ones `scripts/visual-measure.sh` measures.

## Sources

> As of: 2026-12-27

- Symfony docs, AssetMapper — https://github.com/symfony/symfony-docs/blob/8.3/frontend/asset_mapper.rst (`asset-map:compile` for production)
- Symfony docs, end-to-end testing — https://github.com/symfony/symfony-docs/blob/8.3/testing/end_to_end.rst (Panther, window size)
