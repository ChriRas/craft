# UI Hooks — Python

Where this stack keeps what a page shows. Planning reads it for the visual and demo blocks, the visual lock matches the
paths against a slice's diff. The grammar is defined once, in the header of `scripts/ui-paths-state.sh`.

<!-- craft:ui -->
- ui :: **/templates/**
- ui :: **/static/**
- ui :: **/*.html
- ui :: **/*.css
- not :: **/tests/**
- not :: docs/**
- assets :: none
- seed :: none
- layout-test :: pytest-playwright :: `page.set_viewport_size(...)`, then `page.evaluate("document.documentElement.scrollWidth <= window.innerWidth")`

## Notes

- This pack covers no web framework; `templates/` and `static/` are where the common ones look by default. A library or a
  command-line tool simply never matches.
- **Assets** — a `package.json` with a `build` script: its command goes before the browser check.
- **Seed** — no convention; the plan names the file.
- **Layout tests** — a recommendation; a project that already tests in a browser keeps its tool. Widths to test: 768, 1024, 1280 and 1920 px — the ones `scripts/visual-measure.sh` measures.

## Sources

> As of: 2026-12-27

- Playwright for Python, emulation — https://playwright.dev/python/docs/emulation (`set_viewport_size`)
