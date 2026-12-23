import { chromium } from '@playwright/test';
import { mkdir } from 'node:fs/promises';

const base = 'http://127.0.0.1:31832';
const shots = [
  { name: 'uso-player-home', url: '/?player', width: 1600, height: 900, wait: '.vx-todo' },
  { name: 'uso-vehicle', url: '/?player', width: 1600, height: 900, steps: async (page) => { await page.locator('.ns-nav', { hasText: 'Mis vehículos' }).click(); await page.locator('.vx-card-open').first().click(); await page.waitForSelector('.vx-timeline'); } },
  { name: 'uso-contract', url: '/?player', width: 1600, height: 900, steps: async (page) => { await page.locator('.ns-nav', { hasText: 'Contratos' }).click(); await page.locator('.vx-row').first().click(); await page.waitForSelector('.vx-document'); } },
  { name: 'uso-dealer', url: '/?dealer', width: 1600, height: 900, wait: '.vx-kpi' },
  { name: 'uso-dealer-inventory', url: '/?dealer', width: 1600, height: 900, steps: async (page) => { await page.locator('.ns-nav', { hasText: 'Inventario' }).click(); await page.waitForSelector('.ns-table'); } },
  { name: 'uso-dealer-stats', url: '/?dealer', width: 1600, height: 900, steps: async (page) => { await page.locator('.ns-nav', { hasText: 'Estadísticas' }).click(); await page.waitForSelector('.vx-chart'); } },
  { name: 'uso-admin', url: '/?admin', width: 1600, height: 900, wait: '.vx-kpi' },
  { name: 'uso-creator', url: '/?creator', width: 1600, height: 900, steps: async (page) => { await page.getByRole('button', { name: 'Editar' }).first().click(); await page.waitForSelector('.ns-nav'); } },
];

const browser = await chromium.launch({ executablePath: process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE || undefined });
await mkdir('docs/assets', { recursive: true });
for (const shot of shots) {
  const page = await browser.newPage({ viewport: { width: shot.width, height: shot.height } });
  await page.goto(base + shot.url);
  await page.waitForSelector('.ns-device');
  if (shot.wait) await page.waitForSelector(shot.wait);
  if (shot.steps) await shot.steps(page);
  await page.waitForTimeout(400);
  await page.evaluate(() => document.querySelector('.preview-switch')?.remove());
  await page.screenshot({ path: `docs/assets/${shot.name}.png` });
  await page.close();
  console.log('captured', shot.name);
}
await browser.close();
