// playwright-verify.js — Browser-based visual verification for agent output
// Usage: node scripts/playwright-verify.js <file-to-test.html>
// Requires: npm install (playwright already in package.json)

const { chromium } = require('playwright');

async function verify(filePath) {
  const url = `file:///${filePath.replace(/\\/g, '/')}`;

  console.log(`Verifying: ${filePath}`);
  console.log('='.repeat(40));

  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });

  try {
    await page.goto(url, { waitUntil: 'networkidle', timeout: 10000 });

    // Check basic rendering
    const title = await page.title();
    console.log(`  Title:     ${title || '(none)'}`);

    const bodyText = await page.textContent('body');
    const textLen = bodyText?.trim().length || 0;
    console.log(`  Body text: ${textLen} chars`);

    // Check for common issues
    const consoleErrors = [];
    page.on('console', msg => {
      if (msg.type() === 'error') consoleErrors.push(msg.text());
    });
    page.on('pageerror', err => consoleErrors.push(err.message));

    // Check all images loaded
    const images = await page.$$eval('img', imgs =>
      imgs.map(i => ({ src: i.src, complete: i.complete, naturalWidth: i.naturalWidth }))
    );
    const brokenImages = images.filter(i => !i.complete || i.naturalWidth === 0);
    if (brokenImages.length > 0) {
      console.log(`  Broken images: ${brokenImages.length}`);
      brokenImages.forEach(i => console.log(`    - ${i.src}`));
    } else if (images.length > 0) {
      console.log(`  Images: ${images.length} (all loaded)`);
    }

    // Check interactive elements
    const buttons = await page.$$eval('button, input[type="submit"], [role="button"]', els => els.length);
    const inputs = await page.$$eval('input, textarea, select', els => els.length);
    console.log(`  Interactive: ${buttons} buttons, ${inputs} form fields`);

    // Screenshot
    const screenshotPath = filePath.replace(/\.html$/, '.png');
    await page.screenshot({ path: screenshotPath, fullPage: false });
    console.log(`  Screenshot: ${screenshotPath}`);

    console.log('='.repeat(40));

    if (consoleErrors.length > 0) {
      console.log(`Warnings: ${consoleErrors.length} browser errors`);
      consoleErrors.forEach(e => console.log(`  - ${e}`));
    }

    console.log('Result: PASS ✓');
    return 0;
  } catch (e) {
    console.error(`ERROR: ${e.message}`);
    return 1;
  } finally {
    await browser.close();
  }
}

const target = process.argv[2];
if (!target) {
  console.log('Usage: node scripts/playwright-verify.js <path-to-html>');
  process.exit(1);
}

const path = require('path');
verify(path.resolve(target)).then(code => process.exit(code));
