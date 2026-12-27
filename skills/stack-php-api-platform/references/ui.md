# UI Hooks — PHP / API Platform

Where this stack keeps what a page shows. Planning reads it for the visual and demo blocks, the visual lock matches the
paths against a slice's diff. The grammar is defined once, in the header of `scripts/ui-paths-state.sh`.

<!-- craft:ui -->
- ui :: pwa/**/*.tsx
- ui :: pwa/**/*.jsx
- ui :: pwa/**/*.css
- ui :: pwa/**/*.scss
- ui :: pwa/**/*.html
- ui :: admin/**/*.tsx
- ui :: admin/**/*.jsx
- ui :: admin/**/*.css
- ui :: admin/**/*.scss
- ui :: admin/**/*.html
- ui :: pwa/public/**
- ui :: admin/public/**
- ui :: templates/**
- ui :: assets/**
- ui :: api/templates/**
- ui :: api/assets/**
- not :: templates/email/**
- not :: templates/emails/**
- not :: api/templates/email/**
- not :: api/templates/emails/**
- not :: **/*.test.*
- not :: **/*.spec.*
- not :: **/__tests__/**
- not :: **/test/**
- not :: **/tests/**
- assets :: none
- seed :: src/DataFixtures/
- layout-test :: @playwright/test :: in the client app: `page.setViewportSize(...)`, then `page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth)`

## Notes

- An API has no page of its own: its checks are API tests. The paths name the clients the installer can add beside it
  (`pwa/`, a Next.js app; `admin/`, a React-admin app) and Twig pages of the Symfony application.
- **Assets** — the client's own build script, in its directory (`pnpm build` in `pwa/`); its dev server needs none.
- **Seed** — with the `api/` layout `api/src/DataFixtures/`.
- **Layout tests** — a recommendation. Widths to test: 768, 1024, 1280 and 1920 px — the ones `scripts/visual-measure.sh` measures.

## Sources

> As of: 2026-12-27

- API Platform docs, Symfony — https://api-platform.com/docs/symfony/ (the installer's `api/`, `pwa/` and `admin/`)
- Playwright, Page — https://playwright.dev/docs/api/class-page (`setViewportSize`, `evaluate`)
