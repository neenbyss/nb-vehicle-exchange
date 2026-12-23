import { test, expect } from '@playwright/test';

// Fakes the CEF environment (GetParentResourceName + fetch) and checks that server operations always travel
// through the single `rpc` NUI callback, never to their own URL, while the handshake keeps its own callback.
const INIT_SCRIPT = `
  window.__nuiCalls = [];
  window.GetParentResourceName = function () { return 'nb-vehicle-exchange'; };
  window.fetch = function (input, init) {
    var url = String(input);
    var body = init && init.body ? JSON.parse(String(init.body)) : {};
    window.__nuiCalls.push({ url: url, body: body });
    var name = url.split('/').pop();
    var data;
    if (name === 'initialized') {
      data = {
        locale: 'es',
        messages: { 'errors.unknown': 'x', 'errors.test_stop': 'y' },
        config: {
          brand: { name: 'Neenbyss Vehicle Exchange', accentName: '', icon: 'CarFront', logo: '', colors: {} },
          help: { enabled: false, url: '' }, admin: false, currency: '$', playerDistance: 3
        }
      };
      return Promise.resolve(new Response(JSON.stringify({ success: true, data: data }), { status: 200 }));
    }
    return Promise.resolve(new Response(JSON.stringify({ success: false, error: 'test_stop' }), { status: 200 }));
  };
`;

test('in-game transport sends operations through the rpc callback', async ({ page }) => {
  await page.addInitScript({ content: INIT_SCRIPT });
  await page.goto('/?player');
  await page.waitForFunction(() => (window.__nuiCalls || []).some((call) => String(call.url).endsWith('/initialized')));
  await page.evaluate(() => window.postMessage({ action: 'open', data: { view: 'player', context: null } }, '*'));
  await page.waitForFunction(() => (window.__nuiCalls || []).some((call) => String(call.url).endsWith('/rpc')));
  const calls = await page.evaluate(() => window.__nuiCalls);
  expect(calls.some((call) => call.url === 'https://nb-vehicle-exchange/initialized')).toBe(true);
  const rpc = calls.filter((call) => call.url === 'https://nb-vehicle-exchange/rpc');
  expect(rpc.length).toBeGreaterThan(0);
  const snapshot = rpc.find((call) => call.body && call.body.operation === 'playerSnapshot');
  expect(snapshot).toBeTruthy();
  expect(snapshot.body).toEqual({ operation: 'playerSnapshot', payload: {} });
  for (const call of calls) {
    expect(['https://nb-vehicle-exchange/initialized', 'https://nb-vehicle-exchange/rpc', 'https://nb-vehicle-exchange/close']).toContain(call.url);
  }
});
