# UI Hooks — PHP (without a framework)

Where this stack keeps what a page shows. Planning reads it for the visual and demo blocks, the visual lock matches the
paths against a slice's diff. The grammar is defined once, in the header of `scripts/ui-paths-state.sh`.

<!-- craft:ui -->
- ui :: templates/**
- ui :: views/**
- ui :: **/*.phtml
- ui :: **/*.twig
- ui :: **/*.html
- ui :: **/*.css
- ui :: public/**/*.js
- not :: **/tests/**
- not :: docs/**
- assets :: none
- seed :: none
- layout-test :: symfony/panther :: PHPUnit test with `--window-size=<w>,<h>`, asserting `document.documentElement.scrollWidth <= window.innerWidth`

## Notes

- Plain PHP has no fixed place for pages: these paths are the usual ones, wide on purpose — in doubt a slice has a UI (D44).
- **Assets** — a `package.json` with a `build` script: its command (`npm run build`) goes before the browser check.
- **Seed** — no convention; the plan names the file.
- **Layout tests** — a recommendation; a project that already tests in a browser keeps its tool. Widths to test: 768, 1024, 1280 and 1920 px — the ones `scripts/visual-measure.sh` measures.

## Sources

> As of: 2026-12-27

- Symfony docs, end-to-end testing with Panther — https://symfony.com/doc/current/testing/end_to_end.html (window size, `PantherTestCase`)
