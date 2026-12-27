# UI Hooks — PHP / Laravel

Where this stack keeps what a page shows. Planning reads it for the visual and demo blocks, the visual lock matches the
paths against a slice's diff. The grammar is defined once, in the header of `scripts/ui-paths-state.sh`.

<!-- craft:ui -->
- ui :: resources/views/**
- ui :: resources/css/**
- ui :: resources/sass/**
- ui :: resources/js/**
- ui :: app/View/**
- ui :: app/Livewire/**
- ui :: app/Filament/**
- ui :: public/css/**
- ui :: public/js/**
- not :: resources/views/mail/**
- not :: resources/views/emails/**
- not :: resources/views/vendor/mail/**
- not :: **/*.test.*
- not :: **/*.spec.*
- not :: **/__tests__/**
- assets :: npm run build
- seed :: database/seeders/
- layout-test :: pestphp/pest-plugin-browser :: `visit('/…')->resize(768, 1024)`, then `assertScript('document.documentElement.scrollWidth <= window.innerWidth')`

## Notes

- **Assets** — Vite writes to `public/build`; without a build (and no `npm run dev` running) a page shows the old CSS or fails
  on the missing manifest. A project on Laravel Mix: the script its `package.json` names.
- **Seed** — seeder classes in `database/seeders/`, run by `php artisan db:seed`; build the records with the model factories.
- **Layout tests** — needs Pest 4: `composer require pestphp/pest-plugin-browser --dev`, `npm install playwright@latest`,
  `npx playwright install` — the human's decision, never a side effect of a slice. A project on Laravel Dusk keeps it. Widths to test: 768, 1024, 1280 and 1920 px — the ones `scripts/visual-measure.sh` measures.

## Sources

> As of: 2026-12-27

- Laravel 12 docs, Vite — https://github.com/laravel/docs/blob/12.x/vite.md (`npm run build`, `resources/css`, `resources/js`)
- Laravel 12 docs, Blade and seeding — https://github.com/laravel/docs/blob/12.x/blade.md, https://github.com/laravel/docs/blob/12.x/seeding.md
- Pest 4 docs, browser testing — https://github.com/pestphp/docs/blob/4.x/browser-testing.md (install, `resize`, `assertScript`)
