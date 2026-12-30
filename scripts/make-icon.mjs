// Turns Resources/icon.svg into Resources/AppIcon.icns. Only needed after changing the icon.
// Requires Playwright with Chromium: node scripts/make-icon.mjs
import { createRequire } from "node:module";
import { readFileSync, writeFileSync } from "node:fs";

const { chromium } = createRequire(import.meta.url)("playwright");
const root = new URL("../Resources/", import.meta.url);
const svg = readFileSync(new URL("icon.svg", root), "utf8");

// Type codes of the icns container for PNG images of each size.
const types = { 16: ["icp4"], 32: ["icp5", "ic11"], 64: ["ic12"], 128: ["ic07"], 256: ["ic08", "ic13"], 512: ["ic09", "ic14"], 1024: ["ic10"] };

const browser = await chromium.launch();
const chunks = [];
for (const [size, codes] of Object.entries(types)) {
  const side = Number(size);
  const page = await browser.newPage({ viewport: { width: side, height: side } });
  await page.setContent(`<style>*{margin:0}svg{display:block;width:${side}px;height:${side}px}</style>${svg}`);
  const png = await page.screenshot({ omitBackground: true });
  if (side === 256) writeFileSync(new URL("icon.png", root), png);
  for (const code of codes) {
    const header = Buffer.alloc(8);
    header.write(code, 0, "ascii");
    header.writeUInt32BE(png.length + 8, 4);
    chunks.push(header, png);
  }
  await page.close();
}
await browser.close();

const body = Buffer.concat(chunks);
const header = Buffer.alloc(8);
header.write("icns", 0, "ascii");
header.writeUInt32BE(body.length + 8, 4);
writeFileSync(new URL("AppIcon.icns", root), Buffer.concat([header, body]));
