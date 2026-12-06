# hatena-blog-atom-ruby

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

Ruby scripts for fetching, posting, and updating blog entries on Hatena Blog using the AtomPub API.

## Features

### Fetcher (`hatena_blog_fetcher.rb`)
- Fetch blog posts by URL (date-based, entry ID, or edit URL format)
- Extract metadata: title, content, categories, draft/scheduled status, updated datetime, entry ID
- Multiple output formats (full, raw markdown, title, datetime, URL)
- Date-based URL search prefers URL-exact match; falls back to ±1 hour time tolerance with a stderr warning

### Poster (`hatena_blog_poster.rb`)
- Post new blog entries from Markdown files
- Draft/publish mode support

### Updater (`hatena_blog_updater.rb`)
- Update existing blog entries by ID or URL (date-based, entry ID, or edit URL)
- Preserve or modify categories and publication datetime
- Draft, publish, and scheduled draft (`--scheduled`) support

## Prerequisites

- [mise](https://mise.jdx.dev/) (recommended Ruby version manager — installs the version pinned in `mise.toml`)
- Ruby (see `mise.toml`)
- Bundler (ships with the mise-managed Ruby)
- Hatena Blog API credentials

## Installation

```bash
git clone https://github.com/shifumin/hatena-blog-atom-ruby.git
cd hatena-blog-atom-ruby
mise install         # installs the Ruby version from mise.toml
mise exec -- bundle install
```

> If you don't use mise, plain `bundle install` works too — just make sure your active Ruby matches the version in `mise.toml`.

## Configuration

| Variable | Description | Example |
|----------|-------------|---------|
| `HATENA_ID` | Your Hatena ID | `your-hatena-id` |
| `HATENA_BLOG_ID` | Your blog domain | `your-subdomain.hatenablog.com` |
| `HATENA_API_KEY` | API key from blog settings | (see below) |

### With mise (recommended)

`mise.toml` defines placeholder `[env]` values that override shell `export`s when running through `mise`. Put your real credentials in `mise.local.toml` (gitignored):

```toml
[env]
HATENA_ID = "your-hatena-id"
HATENA_BLOG_ID = "your-subdomain.hatenablog.com"
HATENA_API_KEY = "your-api-key"
```

### Without mise

Export the environment variables in your shell:

```bash
export HATENA_ID='your-hatena-id'
export HATENA_BLOG_ID='your-subdomain.hatenablog.com'
export HATENA_API_KEY='your-api-key'
```

### Obtaining Your API Key

1. Log in to Hatena Blog
2. Go to: `https://blog.hatena.ne.jp/{HATENA_ID}/{BLOG_ID}/config/detail`
3. Scroll to the "AtomPub" section
4. Click "APIキーを表示" (Show API Key)

## Usage

> If you use `mise` without shell activation, prefix `ruby` commands below with `mise exec --`.

### Fetcher

Fetch a blog entry by URL:

```bash
ruby hatena_blog_fetcher.rb [OPTIONS] URL
```

#### Options

| Option | Description |
|--------|-------------|
| `-r, --raw` | Output raw Markdown content only |
| `-t, --title` | Output title only |
| `-d, --date` | Output publication datetime only |
| `-u, --url` | Output URL only |
| `-h, --help` | Display help message |

#### Supported URL Formats

- Date-based: `https://example.hatenablog.com/entry/2024/01/01/123456`
- Entry ID: `https://example.hatenablog.com/entry/20240101/1234567890`
- Edit URL: `https://blog.hatena.ne.jp/{user}/{blog}/edit?entry={entry_id}` (admin URL — entry ID is read from the `entry` query parameter)

#### Examples

```bash
# Full entry information
ruby hatena_blog_fetcher.rb https://example.hatenablog.com/entry/2024/01/01/123456

# Raw Markdown only
ruby hatena_blog_fetcher.rb -r https://example.hatenablog.com/entry/2024/01/01/123456

# Title only
ruby hatena_blog_fetcher.rb -t https://example.hatenablog.com/entry/2024/01/01/123456
```

#### Output Example

```
============================================================
タイトル: サンプル記事タイトル
投稿日時: 2024-01-01 12:34:56
URL: https://example.hatenablog.com/entry/2024/01/01/123456
エントリID: 13574176438046791234
カテゴリ: Ruby, API
状態: 公開済み
予約投稿: no
更新日時: 2024-01-01T12:34:56+09:00
============================================================
本文（Markdown）:
------------------------------------------------------------
# 見出し

本文のMarkdownコンテンツ
============================================================
```

Header fields:

- `投稿日時`: the Atom `<published>` value (for date-based URLs, the datetime derived from the URL). This is what `-d` prints.
- `状態`: `下書き` (draft) or `公開済み` (published).
- `予約投稿`: `yes` when the entry is a scheduled draft (`app:control/hatenablog:scheduled` is `yes`), otherwise `no`.
- `更新日時`: the raw Atom `<updated>` value (ISO 8601). This is the datetime set by the updater's `--updated`, and the scheduled publish time for scheduled drafts. Empty when the element is missing.

### Poster

Post a new blog entry from a Markdown file:

```bash
ruby hatena_blog_poster.rb [OPTIONS]
```

#### Options

| Option | Description |
|--------|-------------|
| `-t, --title TITLE` | Article title (required) |
| `-f, --file FILE` | Markdown file path (required) |
| `-p, --publish` | Publish immediately (default: draft) |
| `-h, --help` | Display help message |

#### Examples

```bash
# Post as draft
ruby hatena_blog_poster.rb -t "My Article" -f article.md

# Publish immediately
ruby hatena_blog_poster.rb -t "My Article" -f article.md -p
```

### Updater

Update an existing blog entry:

```bash
ruby hatena_blog_updater.rb [OPTIONS]
```

#### Options

| Option | Description |
|--------|-------------|
| `-u, --url URL` | Entry URL (mutually exclusive with `-i`) |
| `-i, --id ID` | Entry ID (mutually exclusive with `-u`) |
| `-t, --title TITLE` | Article title (required) |
| `-f, --file FILE` | Markdown file path (required) |
| `-p, --publish` | Publish the entry. Without `-p`, the entry is saved as a draft even if it was previously published |
| `-c, --categories CATEGORIES` | Categories (comma-separated). Replaces existing categories; takes precedence over `--preserve` |
| `--updated DATETIME` | Publication datetime (ISO 8601 format). Overrides existing datetime; takes precedence over `--preserve` |
| `--preserve` | Reuse existing categories and/or datetime when not explicitly passed. Without `--preserve`, omitted categories are cleared and omitted datetime is overwritten with the current time |
| `--scheduled` | Schedule or reschedule a draft (`hatenablog:scheduled=yes`) for the datetime from `--updated` or `--preserve`. Cannot be combined with `-p`. Without it, an existing schedule state is kept as is |
| `-h, --help` | Display help message |

#### Examples

```bash
# Update by entry ID
ruby hatena_blog_updater.rb -i 13574176438046791234 -t "Updated Title" -f content.md

# Update by URL
ruby hatena_blog_updater.rb -u https://example.hatenablog.com/entry/2024/01/01/123456 \
  -t "Updated Title" -f content.md

# Update and publish with categories
ruby hatena_blog_updater.rb -i 13574176438046791234 -t "Updated Title" -f content.md \
  -p -c "Ruby,API"

# Set publication datetime explicitly
ruby hatena_blog_updater.rb -i 13574176438046791234 -t "Updated Title" -f content.md \
  --updated "2024-01-01T12:34:56+09:00"

# Update while preserving existing categories and datetime
ruby hatena_blog_updater.rb -i 13574176438046791234 -t "Updated Title" -f content.md \
  --preserve

# Schedule a draft (or reschedule it)
ruby hatena_blog_updater.rb -i 13574176438046791234 -t "Updated Title" -f content.md \
  --updated "2024-01-01T20:00:00+09:00" --scheduled
```

## API Reference

[Hatena Blog AtomPub API](https://developer.hatena.ne.jp/ja/documents/blog/apis/atom)

## License

[MIT License](LICENSE)
