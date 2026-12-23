import { test, expect } from '@playwright/test';

test('player home shows KPIs, offers and vehicles', async ({ page }) => {
  await page.goto('/?player');
  await expect(page.locator('.ns-device')).toBeVisible();
  await expect(page.getByRole('heading', { name: 'Neenbyss Vehicle Exchange' })).toBeVisible();
  await expect(page.locator('.vx-kpi')).toContainText('Mis vehículos');
  await expect(page.locator('.ns-sidebar')).toContainText('Negociaciones');
  const overflow = await page.evaluate(() => document.documentElement.scrollWidth > innerWidth);
  expect(overflow).toBe(false);
});

test('player opens a vehicle file, sees estimate, condition and history', async ({ page }) => {
  await page.goto('/?player');
  await page.locator('.ns-nav', { hasText: 'Mis vehículos' }).click();
  await page.locator('.ns-card').first().click();
  await expect(page.locator('.vx-hero-body h2')).toHaveText('Truffade Adder');
  await expect(page.locator('.vx-hero-body')).toContainText('Estimación');
  await expect(page.locator('.vx-timeline')).toContainText('Registro inicial');
  await expect(page.locator('.vx-timeline')).toContainText('Cambio de matrícula');
  await expect(page.getByRole('button', { name: 'Vender' })).toBeVisible();
});

test('player answers an offer with a counter-offer', async ({ page }) => {
  await page.goto('/?player');
  await page.locator('.ns-nav', { hasText: 'Negociaciones' }).click();
  await page.locator('.vx-row').first().click();
  await expect(page.locator('.vx-offers')).toContainText('Contraoferta');
  await page.locator('input[type="number"]').fill('118000');
  await page.getByRole('button', { name: 'Enviar contraoferta' }).click();
  await expect(page.locator('.vx-toast')).toContainText('Contraoferta enviada');
});

test('player signs a pending contract and sees the document', async ({ page }) => {
  await page.goto('/?player');
  await page.locator('.ns-nav', { hasText: 'Contratos' }).click();
  await page.locator('.vx-row').first().click();
  await expect(page.locator('.vx-document')).toContainText('VE-2026-000007');
  await expect(page.locator('.vx-document')).toContainText('Precio acordado');
  await page.getByRole('button', { name: 'Firmar contrato' }).click();
  await expect(page.locator('.vx-toast')).toContainText('Firma registrada');
  await expect(page.locator('.vx-banner')).toContainText('Falta la firma de la otra parte');
});

test('player browses dealerships and catalog', async ({ page }) => {
  await page.goto('/?player');
  await page.locator('.ns-nav', { hasText: 'Concesionarios' }).click();
  await expect(page.locator('.vx-dealer-card').first()).toContainText('Premium Motors');
  await page.getByRole('button', { name: 'Ver catálogo' }).first().click();
  await expect(page.locator('.ns-card').first()).toContainText('Bravado Buffalo S');
  await page.locator('.ns-card').first().click();
  await expect(page.locator('.vx-hero-body h2')).toHaveText('Bravado Buffalo S');
  await page.getByRole('button', { name: 'Comprar ahora' }).click();
  await expect(page.getByRole('button', { name: /Confirmar compra/ })).toBeVisible();
});

test('player sell flow offers to a nearby player', async ({ page }) => {
  await page.goto('/?player');
  await page.locator('.ns-nav', { hasText: 'Mis vehículos' }).click();
  await page.locator('.ns-card').first().click();
  await expect(page.locator('.vx-hero-body h2')).toHaveText('Truffade Adder');
  await page.locator('.vx-hero-body').getByRole('button', { name: 'Vender' }).click();
  await page.locator('.vx-chip', { hasText: 'Lucas Medina' }).click();
  await page.locator('input[type="number"]').fill('90000');
  await page.getByRole('button', { name: 'Enviar oferta' }).click();
  await expect(page.locator('.vx-toast')).toContainText('Oferta enviada');
});

test('dealer business panel: overview, inventory, employees, finance, stats', async ({ page }) => {
  await page.goto('/?dealer');
  await expect(page.locator('.ns-admin-header')).toContainText('Resumen del negocio');
  await expect(page.locator('.vx-kpi')).toContainText('Saldo autorizado');
  await page.locator('.ns-nav', { hasText: 'Inventario' }).click();
  await expect(page.locator('.ns-table')).toContainText('Bravado Buffalo S');
  await page.locator('.ns-table tbody tr').first().getByRole('button', { name: 'Detalles' }).click();
  await expect(page.locator('.vx-hero-body h2')).toHaveText('Bravado Buffalo S');
  await page.locator('.ns-nav', { hasText: 'Empleados' }).click();
  await expect(page.locator('.ns-table')).toContainText('Diego Sosa');
  await page.locator('.ns-nav', { hasText: 'Finanzas' }).click();
  await expect(page.locator('.vx-kpi')).toContainText('Comisiones pendientes');
  await page.locator('.ns-nav', { hasText: 'Estadísticas' }).click();
  await expect(page.locator('.vx-chart')).toBeVisible();
  await expect(page.locator('.ns-table')).toContainText('Diego Sosa');
});

test('dealer purchases from a nearby player', async ({ page }) => {
  await page.goto('/?dealer');
  await page.locator('.ns-nav', { hasText: 'Compras' }).click();
  await page.locator('.vx-chip', { hasText: 'Lucas Medina' }).click();
  await expect(page.locator('.vx-chip', { hasText: 'Bravado Buffalo S' })).toBeVisible();
  await page.locator('.vx-chip', { hasText: 'Bravado Buffalo S' }).click();
  await page.locator('input[type="number"]').fill('82000');
  await page.getByRole('button', { name: 'Enviar oferta de compra' }).click();
  await expect(page.locator('.vx-toast')).toContainText('Oferta enviada');
});

test('admin global search, vehicle record and creator', async ({ page }) => {
  await page.goto('/?admin');
  await expect(page.locator('.ns-admin-header')).toContainText('Administración');
  await page.locator('.ns-nav', { hasText: 'Búsqueda global' }).click();
  await page.locator('input[type="search"]').fill('AB12CD');
  await expect(page.locator('.ns-panel').first()).toContainText('Truffade Adder');
  await page.locator('.ns-nav', { hasText: 'Vehículos' }).click();
  await page.locator('.ns-table tbody tr').first().getByRole('button', { name: 'Detalles' }).click();
  await expect(page.locator('.vx-hero-body h2')).toHaveText('Truffade Adder');
  await expect(page.locator('.vx-timeline')).toContainText('Registro inicial');
  await page.getByRole('button', { name: 'Abrir creator' }).click();
  await expect(page.locator('.ns-admin-header')).toContainText('Creator de concesionarios');
  await page.getByRole('button', { name: 'Editar' }).first().click();
  await page.locator('.ns-nav', { hasText: 'Exhibición' }).click();
  await expect(page.locator('.ns-table input').first()).toHaveValue('S01');
  await page.locator('.ns-nav', { hasText: 'Comisiones' }).click();
  await expect(page.getByText('Regla de comisión')).toBeVisible();
});
