# AGENTS.md

Repository guidance for `hatena-blog-atom-ruby` (Hatena Blog AtomPub API scripts in Ruby).
For CLI option tables, usage examples, and setup walkthroughs, see [README.md](README.md).

## Commands & Environment

- Prefix all Ruby/Bundler commands with `mise exec --` (`mise exec -- bundle exec rspec`, `mise exec -- bundle exec rubocop`).
- Run scripts via `mise exec -- ruby <script>` (only `hatena_blog_fetcher.rb` has a shebang and `+x`).
- `mise.toml` defines placeholder `[env]` values (`HATENA_ID`, `HATENA_BLOG_ID`, `HATENA_API_KEY`) that override shell `export`s under `mise`. Put real credentials in `mise.local.toml` (gitignored).
- All three classes validate those three env vars in `initialize` and raise `ArgumentError` if any is missing or empty (no lazy or dry-run mode).

## Contracts & Non-Obvious Behavior

### Fetcher (`hatena_blog_fetcher.rb`)
- Supported URLs: date-based (`/entry/YYYY/MM/DD/HHMMSS`), entry ID (`/entry/YYYYMMDD/1234567890`), and admin edit URL (`https://blog.hatena.ne.jp/{user}/{blog}/edit?entry={entry_id}`).
- Default full output prints header labels `タイトル:`, `投稿日時:`, `URL:`, `エントリID:`, `カテゴリ:`, `状態:`, `予約投稿:`, `更新日時:` before the Markdown body. External wrapper scripts grep these labels — treat them as a stable interface.
  - `投稿日時:` (also printed by `-d`): `<published>` creation time (derived from the URL for date-based URLs).
  - `予約投稿:`: `yes` when `app:control/hatenablog:scheduled` is `yes`, else `no`.
  - `更新日時:`: raw ISO 8601 `<updated>` (set by the updater's `--updated`, and the publish time for scheduled drafts; empty when missing).

### Updater (`hatena_blog_updater.rb`)
- Omitting `-p` saves the entry as a **draft**, even if it was previously published.
- Without `--preserve`, omitting `-c` clears existing categories and omitting `--updated` overwrites `<updated>` with the current time. With `--preserve`, explicit `-c` / `--updated` still take precedence over fetched values.
- `--scheduled` (`scheduled: true`) requires `draft: true` and a resolved `updated` (via `--updated` or `--preserve`), raising `ArgumentError` before any HTTP request so a draft is not scheduled for the current time.
- Hatena AtomPub PUT behavior for `app:control/hatenablog:scheduled`: `yes` schedules or reschedules a draft for `<updated>`, omitting the element keeps the current schedule state, and only an explicit `no` unschedules (Hatena's official docs only cover POST). The updater intentionally has no unschedule option.

## Architecture Invariants

- **Date-based URL matching** (`hatena_blog_fetcher.rb` and `hatena_blog_updater.rb`):
  - Paginates via `link rel="next"` up to 100 pages.
  - `calculate_entry_match_score` returns `{ score: Integer, url_exact: Boolean }` (or `nil`). Keep `:url_exact` separate from the integer score so a coincidental `published` timestamp match never short-circuits URL-exact search.
  - Only `:url_exact => true` (`link rel="alternate"` containing `/entry/{YYYY/MM/DD/HHMMSS}`) returns immediately. Otherwise, falls back to the lowest score within ±7 days and ±1 hour and warns on stderr (`警告: URL完全一致なし`).
- **SSL/TLS (`create_cert_store`)**: All three scripts build a fresh `OpenSSL::X509::Store` with `set_default_paths` and `VERIFY_PEER` without enabling CRL checks, avoiding `"unable to get certificate CRL"` errors. Keep this helper intact.

## Code & Test Conventions

- Add YARD tags (`@param`, `@return`, `@raise`) to public methods you add or modify.
- Keep RSpec tests (with WebMock) scoped to public interfaces only, covering normal, edge, and error cases.
