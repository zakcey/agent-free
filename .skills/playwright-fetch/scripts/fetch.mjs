import { chromium } from 'playwright';

const url = process.argv[2];
if (!url) {
  console.error('Usage: node fetch.mjs <URL> [selector] [wait-ms]');
  process.exit(1);
}

const selector = process.argv[3] || null;
const waitMs = parseInt(process.argv[4]) || 0;

const browser = await chromium.launch({ headless: true });
const page = await browser.newPage();

try {
  await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 30000 });

  if (waitMs > 0) {
    await page.waitForTimeout(waitMs);
  } else {
    await page.waitForLoadState('networkidle', { timeout: 15000 }).catch(() => {});
  }

  let text;
  if (selector) {
    const el = await page.$(selector);
    text = el ? await el.innerText() : `(selector "${selector}" not found)`;
  } else {
    text = await page.evaluate(() => document.body.innerText);
  }

  console.log(text.trim().replace(/\n{3,}/g, '\n\n'));
} catch (e) {
  console.error(`Error: ${e.message}`);
} finally {
  await browser.close();
}
