---
name: playwright-fetch
description: "Fetch JS-rendered page content via headless Chromium. Use for dynamic sites where web_fetch only gets static HTML."
---

# Playwright Fetch

Use when `web_fetch` returns incomplete data from JS-rendered pages (weather, news, dynamic tables).

## Workflow

1. Launch headless Chromium, navigate to target URL
2. Wait for content load (default: networkidle)
3. Extract `.innerText` of target selector, or full `document.body.innerText`
4. Return plain text

## Usage

```bash
node .skills/playwright-fetch/scripts/fetch.mjs "<URL>" [<selector>] [<wait-ms>]
```

- Selector optional; defaults to full page text
- Wait-ms optional; defaults to networkidle

## Rules

- Only use for pages where `web_fetch` failed or returned obviously incomplete data
- Never pass credentials/sessions through the script
- Close browser after every fetch
