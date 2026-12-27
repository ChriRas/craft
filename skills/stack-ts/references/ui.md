# UI Hooks — TypeScript

Where this stack keeps what a page shows. Planning reads it for the visual and demo blocks, the visual lock matches the
paths against a slice's diff. The grammar is defined once, in the header of `scripts/ui-paths-state.sh`.

<!-- craft:ui -->
- ui :: **/*.html
- ui :: **/*.css
- ui :: **/*.scss
- ui :: **/*.tsx
- ui :: **/*.jsx
- ui :: **/*.vue
- ui :: **/*.svelte
- ui :: public/**
- not :: **/*.test.*
- not :: **/*.spec.*
- not :: **/__tests__/**
- not :: **/test/**
- not :: **/tests/**
- not :: **/fixtures/**
- not :: docs/**
- not :: dist/**
- assets :: npm run build
- seed :: none
- layout-test :: @playwright/test :: `page.setViewportSize(...)` before `goto`, then `page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth)`

## Notes

- This pack covers TypeScript without a UI framework; the component suffixes are listed because a page that appears anyway
  must not land unseen. A library or a service never matches.
- **Assets** — with another package manager the same script (`pnpm build`, `yarn build`); no `build` script in
  `package.json`: none.
- **Seed** — no convention; the plan names the file.
- **Layout tests** — a recommendation; a project that already tests in a browser keeps its tool. Widths to test: 768, 1024, 1280 and 1920 px — the ones `scripts/visual-measure.sh` measures.

## Sources

> As of: 2026-12-27

- Playwright, Page — https://playwright.dev/docs/api/class-page (`setViewportSize` before navigating, `evaluate`)
